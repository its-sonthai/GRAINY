import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Loads and displays a persisted thumbnail from PhotoVaultServicing asynchronously.
struct VaultThumbnailView: View {
    let relativePath: String
    let fallbackLabel: String
    let photoVault: any PhotoVaultServicing

    @State private var imageData: Data? = nil

    var body: some View {
        ZStack {
            GrainyColors.mutedBeige

            #if canImport(UIKit)
            if let imageData, let uiImage = UIImage(data: imageData) {
                Image(uiImage: uiImage)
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
            imageData = await photoVault.loadData(for: relativePath)
        }
    }
}
