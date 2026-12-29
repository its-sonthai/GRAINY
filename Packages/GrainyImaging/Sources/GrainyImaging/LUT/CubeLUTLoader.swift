import Foundation
import GrainyCore
import Metal
import simd
import os

/// Parsed Adobe `.cube` 3D LUT packed into a 2D Metal strip texture (`width = N * N`, `height = N`).
public struct CubeLUTData: Sendable, Equatable {
    public let title: String
    public let gridSize: Int
    public let domainMin: SIMD3<Float>
    public let domainMax: SIMD3<Float>
    public let rgbaBytes: [UInt8]

    public var textureWidth: Int { gridSize * gridSize }
    public var textureHeight: Int { gridSize }

    public init(
        title: String,
        gridSize: Int,
        domainMin: SIMD3<Float> = SIMD3<Float>(0, 0, 0),
        domainMax: SIMD3<Float> = SIMD3<Float>(1, 1, 1),
        rgbaBytes: [UInt8]
    ) {
        self.title = title
        self.gridSize = gridSize
        self.domainMin = domainMin
        self.domainMax = domainMax
        self.rgbaBytes = rgbaBytes
    }
}

/// Parses and validates standard Adobe `.cube` 3D LUT files (17³, 33³, 64³, etc.) into GPU-ready 2D textures.
public enum CubeLUTLoader {
    public static func load(from url: URL) throws -> CubeLUTData {
        let contents = try String(contentsOf: url, encoding: .utf8)
        let fallbackTitle = url.deletingPathExtension().lastPathComponent
        return try parse(contents: contents, defaultTitle: fallbackTitle)
    }

    public static func parse(contents: String, defaultTitle: String = "Custom LUT") throws -> CubeLUTData {
        var title = defaultTitle
        var gridSize = 0
        var domainMin = SIMD3<Float>(0, 0, 0)
        var domainMax = SIMD3<Float>(1, 1, 1)
        var rgbValues: [Float] = []

        for rawLine in contents.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if line.hasPrefix("TITLE") {
                let rawTitle = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                if !rawTitle.isEmpty { title = rawTitle }
                continue
            }
            if line.hasPrefix("LUT_3D_SIZE") {
                let parts = line.split(whereSeparator: \.isWhitespace)
                if let last = parts.last, let size = Int(last) {
                    gridSize = size
                    rgbValues.reserveCapacity(size * size * size * 3)
                }
                continue
            }
            if line.hasPrefix("DOMAIN_MIN") {
                let parts = line.split(whereSeparator: \.isWhitespace)
                if parts.count >= 4,
                   let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]) {
                    domainMin = SIMD3<Float>(r, g, b)
                }
                continue
            }
            if line.hasPrefix("DOMAIN_MAX") {
                let parts = line.split(whereSeparator: \.isWhitespace)
                if parts.count >= 4,
                   let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]) {
                    domainMax = SIMD3<Float>(r, g, b)
                }
                continue
            }
            if line.hasPrefix("LUT_1D_SIZE") {
                throw GrainyError.storageOperationFailed(reason: "1D LUT files are not supported; please import a 3D .cube LUT.")
            }

            let parts = line.split(whereSeparator: \.isWhitespace)
            if parts.count == 3,
               let r = Float(parts[0]), let g = Float(parts[1]), let b = Float(parts[2]),
               r.isFinite, g.isFinite, b.isFinite {
                rgbValues.append(r)
                rgbValues.append(g)
                rgbValues.append(b)
            }
        }

        guard (2...65).contains(gridSize) else {
            throw GrainyError.storageOperationFailed(reason: "Invalid or missing LUT_3D_SIZE in .cube file (supported range: 2–65).")
        }

        let expectedEntries = gridSize * gridSize * gridSize
        guard rgbValues.count == expectedEntries * 3 else {
            throw GrainyError.storageOperationFailed(
                reason: "LUT entry count mismatch: found \(rgbValues.count / 3), expected \(expectedEntries)."
            )
        }

        // Standard Adobe .cube ordering: R varies fastest, then G, then B.
        // Pack into 2D strip texture: width = N * N, height = N; pixel(x = b * N + r, y = g).
        let texW = gridSize * gridSize
        let texH = gridSize
        var rgba = [UInt8](repeating: 255, count: texW * texH * 4)

        var idx = 0
        for b in 0..<gridSize {
            for g in 0..<gridSize {
                for r in 0..<gridSize {
                    let outR = UInt8(min(max((rgbValues[idx] * 255.0).rounded(), 0), 255))
                    let outG = UInt8(min(max((rgbValues[idx + 1] * 255.0).rounded(), 0), 255))
                    let outB = UInt8(min(max((rgbValues[idx + 2] * 255.0).rounded(), 0), 255))
                    idx += 3

                    let x = b * gridSize + r
                    let y = g
                    let byteOffset = (y * texW + x) * 4
                    rgba[byteOffset] = outR
                    rgba[byteOffset + 1] = outG
                    rgba[byteOffset + 2] = outB
                    rgba[byteOffset + 3] = 255
                }
            }
        }

        return CubeLUTData(
            title: title,
            gridSize: gridSize,
            domainMin: domainMin,
            domainMax: domainMax,
            rgbaBytes: rgba
        )
    }

    /// Generates a deterministic `.cube` file text (identity or warm/cool tint) for tests and presets.
    public static func makeCubeString(
        title: String = "Identity",
        gridSize: Int = 17,
        transform: (Float, Float, Float) -> (Float, Float, Float) = { ($0, $1, $2) }
    ) -> String {
        var lines: [String] = [
            "TITLE \"\(title)\"",
            "LUT_3D_SIZE \(gridSize)",
            "DOMAIN_MIN 0.0 0.0 0.0",
            "DOMAIN_MAX 1.0 1.0 1.0"
        ]
        lines.reserveCapacity(gridSize * gridSize * gridSize + 4)
        let denom = Float(max(1, gridSize - 1))
        for b in 0..<gridSize {
            let bf = Float(b) / denom
            for g in 0..<gridSize {
                let gf = Float(g) / denom
                for r in 0..<gridSize {
                    let rf = Float(r) / denom
                    let (tr, tg, tb) = transform(rf, gf, bf)
                    lines.append(String(format: "%.6f %.6f %.6f", min(max(tr, 0), 1), min(max(tg, 0), 1), min(max(tb, 0), 1)))
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Uploads a parsed `CubeLUTData` to a Metal `.rgba8Unorm` 2D strip texture.
    public static func makeTexture(from lut: CubeLUTData, device: any MTLDevice) throws -> any MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: lut.textureWidth,
            height: lut.textureHeight,
            mipmapped: false
        )
        desc.usage = .shaderRead
        desc.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: desc) else {
            throw GrainyError.photoCaptureFailed(reason: "Failed to allocate Metal 3D LUT strip texture.")
        }
        lut.rgbaBytes.withUnsafeBytes { rawPtr in
            guard let baseAddress = rawPtr.baseAddress else { return }
            texture.replace(
                region: MTLRegionMake2D(0, 0, lut.textureWidth, lut.textureHeight),
                mipmapLevel: 0,
                withBytes: baseAddress,
                bytesPerRow: lut.textureWidth * 4
            )
        }
        return texture
    }
}

/// Thread-safe cache of compiled Metal 3D LUT textures keyed by device + file URL.
public final class CubeLUTTextureCache: @unchecked Sendable {
    public static let shared = CubeLUTTextureCache()

    public struct Entry: @unchecked Sendable {
        public let texture: any MTLTexture
        public let gridSize: Int
        public let domainMin: SIMD3<Float>
        public let domainMax: SIMD3<Float>
    }

    private struct CacheState: @unchecked Sendable {
        var entries: [String: Entry] = [:]
        var order: [String] = []
    }

    private let lock = OSAllocatedUnfairLock(initialState: CacheState())
    private let maxEntries = 12

    private init() {}

    public func entry(for url: URL, device: any MTLDevice) throws -> Entry {
        let key = "\(ObjectIdentifier(device))-\(url.path)"
        if let cached = lock.withLockUnchecked({ $0.entries[key] }) {
            return cached
        }
        let parsed = try CubeLUTLoader.load(from: url)
        let tex = try CubeLUTLoader.makeTexture(from: parsed, device: device)
        let entry = Entry(
            texture: tex,
            gridSize: parsed.gridSize,
            domainMin: parsed.domainMin,
            domainMax: parsed.domainMax
        )
        lock.withLockUnchecked { state in
            if state.entries[key] == nil {
                state.order.append(key)
                if state.order.count > maxEntries, let evicted = state.order.first {
                    state.order.removeFirst()
                    state.entries.removeValue(forKey: evicted)
                }
            }
            state.entries[key] = entry
        }
        return entry
    }

    public func clear() {
        lock.withLockUnchecked { state in
            state.entries.removeAll()
            state.order.removeAll()
        }
    }
}
