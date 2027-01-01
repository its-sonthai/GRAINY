import Foundation
import ImageIO
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Interactive photograph viewer supporting press-and-hold Original peek,
/// aspect-aligned split-curtain Before/After comparison, and smooth pinch / double-tap zoom.
public struct BeforeAfterSplitView: View {
    private let processedImageData: Data?
    private let originalImageData: Data?
    private let isSplitModeActive: Bool
    private let hapticsEnabled: Bool
    private let onSingleTap: @MainActor () -> Void

    @State private var splitFraction: CGFloat = 0.5
    @State private var passedCenterDetent: Bool = true
    @State private var isPeekingOriginal: Bool = false
    @State private var zoomScale: CGFloat = 1.0
    @State private var baseZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var basePanOffset: CGSize = .zero
    #if canImport(UIKit)
    @State private var decodedProcessed: UIImage? = nil
    @State private var decodedOriginal: UIImage? = nil
    @State private var alignedOriginal: UIImage? = nil
    #endif

    public init(
        processedImageData: Data?,
        originalImageData: Data?,
        isSplitModeActive: Bool,
        hapticsEnabled: Bool = true,
        onSingleTap: @escaping @MainActor () -> Void = {}
    ) {
        self.processedImageData = processedImageData
        self.originalImageData = originalImageData
        self.isSplitModeActive = isSplitModeActive
        self.hapticsEnabled = hapticsEnabled
        self.onSingleTap = onSingleTap
    }

    public var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let hasOriginal = originalImageData != nil

            ZStack {
                GrainyColors.warmBlack

                if isSplitModeActive, hasOriginal {
                    // Base: Simulated photograph
                    photoLayer(isOriginal: false, useAlignedOriginal: true)
                        .frame(width: size.width, height: size.height)

                    // Left clipped curtain: Aspect-aligned Untouched Original photograph
                    photoLayer(isOriginal: true, useAlignedOriginal: true)
                        .frame(width: size.width, height: size.height)
                        .clipShape(HorizontalSplitClipShape(fraction: splitFraction))

                    // Vertical divider hairline & tactile drag handle
                    splitDividerOverlay(width: size.width, height: size.height)

                    // Top micro-labels
                    VStack {
                        HStack {
                            compareBadge("ORIGINAL")
                            Spacer()
                            compareBadge("SIMULATED")
                        }
                        .padding(.horizontal, GrainySpacing.md)
                        .padding(.top, 12)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                } else {
                    photoLayer(isOriginal: isPeekingOriginal && hasOriginal, useAlignedOriginal: true)
                        .frame(width: size.width, height: size.height)
                        .scaleEffect(zoomScale)
                        .offset(panOffset)
                        .gesture(
                            MagnifyGesture()
                                .onChanged { value in
                                    let target = baseZoomScale * value.magnification
                                    zoomScale = min(max(target, 1.0), 4.0)
                                    if zoomScale <= 1.01 {
                                        panOffset = .zero
                                        basePanOffset = .zero
                                    }
                                }
                                .onEnded { _ in
                                    baseZoomScale = zoomScale
                                    if zoomScale <= 1.01 {
                                        withAnimation(.easeOut(duration: 0.16)) {
                                            zoomScale = 1.0
                                            baseZoomScale = 1.0
                                            panOffset = .zero
                                            basePanOffset = .zero
                                        }
                                    }
                                }
                        )
                        .gesture(
                            DragGesture(minimumDistance: 8)
                                .onChanged { value in
                                    let maxX = size.width * (zoomScale - 1.0) * 0.5
                                    let maxY = size.height * (zoomScale - 1.0) * 0.5
                                    let nextX = min(max(basePanOffset.width + value.translation.width, -maxX), maxX)
                                    let nextY = min(max(basePanOffset.height + value.translation.height, -maxY), maxY)
                                    panOffset = CGSize(width: nextX, height: nextY)
                                }
                                .onEnded { _ in
                                    basePanOffset = panOffset
                                },
                            // CRITICAL: Use .subviews when unzoomed (zoomScale <= 1.05) to disable ONLY this pan DragGesture
                            // while preserving MagnifyGesture, taps, AND native TabView(.page) horizontal photo swiping!
                            including: zoomScale > 1.05 ? .all : .subviews
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                                if zoomScale > 1.1 {
                                    zoomScale = 1.0
                                    baseZoomScale = 1.0
                                    panOffset = .zero
                                    basePanOffset = .zero
                                } else {
                                    zoomScale = 2.2
                                    baseZoomScale = 2.2
                                }
                            }
                        }
                        .onTapGesture(count: 1) {
                            onSingleTap()
                        }
                        .onLongPressGesture(
                            minimumDuration: 0.35,
                            maximumDistance: 8,
                            perform: {},
                            onPressingChanged: { pressing in
                                guard hasOriginal else { return }
                                if pressing != isPeekingOriginal {
                                    if pressing {
                                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                    }
                                    isPeekingOriginal = pressing
                                }
                            }
                        )

                    if isPeekingOriginal && hasOriginal {
                        VStack {
                            compareBadge("ORIGINAL")
                                .padding(.top, 14)
                            Spacer()
                        }
                        .allowsHitTesting(false)
                    }
                }
            }
            .clipped()
        }
        .onChange(of: isSplitModeActive) { _, active in
            if active {
                zoomScale = 1.0
                baseZoomScale = 1.0
                panOffset = .zero
                basePanOffset = .zero
                splitFraction = 0.5
            }
        }
        .task(id: processedImageData) {
            #if canImport(UIKit)
            let data = processedImageData
            decodedProcessed = await Self.decodeDisplayImage(from: data, maxPixelSize: 2048)
            recomputeAlignedOriginal()
            #endif
        }
        .task(id: originalImageData) {
            #if canImport(UIKit)
            let data = originalImageData
            decodedOriginal = await Self.decodeDisplayImage(from: data, maxPixelSize: 2048)
            recomputeAlignedOriginal()
            #endif
        }
    }

    #if canImport(UIKit)
    private func recomputeAlignedOriginal() {
        guard let original = decodedOriginal else {
            alignedOriginal = nil
            return
        }
        guard let processed = decodedProcessed,
              processed.size.height > 0,
              original.size.height > 0 else {
            alignedOriginal = original
            return
        }

        let targetAspect = processed.size.width / processed.size.height
        let origAspect = original.size.width / original.size.height
        guard abs(targetAspect - origAspect) > 0.015, let cg = original.cgImage else {
            alignedOriginal = original
            return
        }

        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let cropRect: CGRect
        if origAspect > targetAspect {
            let newW = h * targetAspect
            cropRect = CGRect(x: (w - newW) * 0.5, y: 0, width: newW, height: h).integral
        } else {
            let newH = w / targetAspect
            cropRect = CGRect(x: 0, y: (h - newH) * 0.5, width: w, height: newH).integral
        }

        if let cropped = cg.cropping(to: cropRect) {
            alignedOriginal = UIImage(cgImage: cropped, scale: original.scale, orientation: .up)
        } else {
            alignedOriginal = original
        }
    }

    /// Downsamples 12MP-48MP captures off the main thread to a crisp 2048px GPU display texture
    /// so pinch-to-zoom and split-curtain drags stay locked at 60/120fps without altering export files.
    nonisolated private static func decodeDisplayImage(from data: Data?, maxPixelSize: Int) async -> UIImage? {
        guard let data else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
                return UIImage(data: data)
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
            ]
            if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                return UIImage(cgImage: cgImage)
            }
            return UIImage(data: data)
        }.value
    }
    #endif

    @ViewBuilder
    private func photoLayer(isOriginal: Bool, useAlignedOriginal: Bool) -> some View {
        #if canImport(UIKit)
        let image = isOriginal ? (useAlignedOriginal ? (alignedOriginal ?? decodedOriginal) : decodedOriginal) : decodedProcessed
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        } else {
            ProgressView()
                .tint(GrainyColors.etchedSilver)
        }
        #else
        ProgressView()
        #endif
    }

    private func splitDividerOverlay(width: CGFloat, height: CGFloat) -> some View {
        let dividerX = max(16, min(width - 16, width * splitFraction))

        return ZStack {
            Rectangle()
                .fill(GrainyColors.warmWhite.opacity(0.92))
                .frame(width: 1.5, height: height)
                .shadow(color: Color.black.opacity(0.7), radius: 3)

            Circle()
                .fill(GrainyColors.darkGraphite)
                .frame(width: 34, height: 34)
                .overlay(
                    Circle()
                        .strokeBorder(GrainyColors.meterAmber, lineWidth: 1.5)
                )
                .overlay(
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(GrainyColors.warmWhite)
                )
        }
        .position(x: dividerX, y: height * 0.5)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    guard width > 0 else { return }
                    let raw = gesture.location.x / width
                    let clamped = min(max(raw, 0.04), 0.96)
                    let nearCenter = abs(clamped - 0.5) < 0.025
                    if nearCenter && !passedCenterDetent {
                        passedCenterDetent = true
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    } else if !nearCenter {
                        passedCenterDetent = false
                    }
                    splitFraction = clamped
                }
        )
        .accessibilityLabel("Before and after comparison divider")
        .accessibilityValue("\(Int(splitFraction * 100)) percent original")
    }

    private func compareBadge(_ text: String) -> some View {
        Text(text)
            .font(GrainyTypography.instrumentSmall)
            .tracking(1.1)
            .foregroundStyle(GrainyColors.warmWhite)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.66))
            .clipShape(Capsule())
    }
}

private struct HorizontalSplitClipShape: Shape {
    var fraction: CGFloat

    var animatableData: CGFloat {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clamped = min(max(fraction, 0.0), 1.0)
        return Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width * clamped, height: rect.height))
    }
}
