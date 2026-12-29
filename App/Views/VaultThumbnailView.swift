import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit

@MainActor
private enum VaultThumbnailMemoryCache {
    static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 240
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()
}
#endif

/// Loads, decodes off the main thread, and caches persisted thumbnails from PhotoVaultServicing.
/// Uses file modification timestamp in the cache key so non-destructive Recipe Studio re-renders refresh cleanly.
struct VaultThumbnailView: View {
    let relativePath: String
    let fallbackLabel: String
    let photoVault: any PhotoVaultServicing

    #if canImport(UIKit)
    @State private var decodedImage: UIImage? = nil
    #endif

    var body: some View {
        ZStack {
            GrainyColors.darkGraphite

            #if canImport(UIKit)
            if let decodedImage {
                Image(uiImage: decodedImage)
                    .resizable()
                    .scaledToFill()
            } else if !fallbackLabel.isEmpty {
                Text(fallbackLabel)
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.mutedSilver)
                    .multilineTextAlignment(.center)
                    .padding(6)
            }
            #else
            Text(fallbackLabel)
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.mutedSilver)
            #endif
        }
        .clipped()
        .task(id: relativePath) {
            #if canImport(UIKit)
            let url = photoVault.fileURL(for: relativePath)
            let modStamp: TimeInterval = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let cacheKey = "\(relativePath)#\(Int(modStamp))" as NSString
            if let cached = VaultThumbnailMemoryCache.cache.object(forKey: cacheKey) {
                decodedImage = cached
                return
            }
            if let data = await photoVault.loadData(for: relativePath) {
                let image = await Task.detached(priority: .userInitiated) {
                    UIImage(data: data)
                }.value
                if let image {
                    VaultThumbnailMemoryCache.cache.setObject(image, forKey: cacheKey, cost: data.count)
                    decodedImage = image
                } else {
                    decodedImage = nil
                }
            } else {
                decodedImage = nil
            }
            #endif
        }
    }
}
