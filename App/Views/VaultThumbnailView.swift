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

/// Loads, decodes once, and caches persisted thumbnails from PhotoVaultServicing for smooth 60/120fps gallery scrolling.
struct VaultThumbnailView: View {
    let relativePath: String
    let fallbackLabel: String
    let photoVault: any PhotoVaultServicing

    #if canImport(UIKit)
    @State private var decodedImage: UIImage? = nil
    #endif

    var body: some View {
        ZStack {
            GrainyColors.mutedBeige

            #if canImport(UIKit)
            if let decodedImage {
                Image(uiImage: decodedImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(fallbackLabel)
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(6)
            }
            #else
            Text(fallbackLabel)
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.inkSecondary)
            #endif
        }
        .clipped()
        .task(id: relativePath) {
            #if canImport(UIKit)
            let key = relativePath as NSString
            if let cached = VaultThumbnailMemoryCache.cache.object(forKey: key) {
                decodedImage = cached
                return
            }
            if let data = await photoVault.loadData(for: relativePath),
               let image = UIImage(data: data) {
                VaultThumbnailMemoryCache.cache.setObject(image, forKey: key, cost: data.count)
                decodedImage = image
            } else {
                decodedImage = nil
            }
            #endif
        }
    }
}
