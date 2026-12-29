import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Side-by-side GPU calibration sheet displaying the untouched reference scene alongside
/// all five launch cameras across Daylight Portrait, Golden Hour, Direct Flash, and Night Neon.
struct CameraCalibrationMatrixView: View {
    @Bindable var viewModel: CalibrationViewModel
    let activeCameraID: String
    let onSelectCamera: (CameraProfile) -> Void
    @Environment(\.dismiss) private var dismiss

    private let gridColumns = [
        GridItem(.flexible(), spacing: GrainySpacing.sm),
        GridItem(.flexible(), spacing: GrainySpacing.sm)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    EditorialSectionHeader(
                        kicker: "SENSITOMETRIC MATRIX · \(viewModel.launchCameras.count) CAMERAS",
                        title: "Camera Calibration Lookbook",
                        trailingLabel: viewModel.selectedScene.shortLabel,
                        isDark: true
                    )

                    scenePickerStrip

                    Text(viewModel.selectedScene.descriptionText)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .fixedSize(horizontal: false, vertical: true)

                    LazyVGrid(columns: gridColumns, spacing: GrainySpacing.md) {
                        calibrationTile(
                            title: "ORIGINAL",
                            code: "REF P3",
                            subtitle: "Untouched sensor baseline",
                            accentHex: "#A39B8F",
                            imageData: viewModel.originalImageData,
                            isSelected: false,
                            action: nil
                        )

                        ForEach(viewModel.launchCameras) { profile in
                            calibrationTile(
                                title: profile.displayName,
                                code: profile.experience.filmStockCode,
                                subtitle: "\(Int(profile.colorScience.whiteBalanceKelvin))K · Roll-off \(Int(profile.toneResponse.highlightRolloff * 100))%",
                                accentHex: profile.experience.accentHex,
                                imageData: viewModel.simulatedImagesByCameraID[profile.id],
                                isSelected: profile.id == activeCameraID,
                                action: {
                                    onSelectCamera(profile)
                                    dismiss()
                                }
                            )
                        }
                    }
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
            .task {
                await viewModel.loadCurrentScene()
            }
        }
        .preferredColorScheme(.dark)
    }

    private var scenePickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CalibrationSceneKind.allCases) { scene in
                    let isSelected = viewModel.selectedScene == scene
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            viewModel.selectScene(scene)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isSelected {
                                Circle()
                                    .fill(GrainyColors.meterAmber)
                                    .frame(width: 5, height: 5)
                            }
                            Text(scene.displayName)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .default))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.80))
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(
                            Capsule()
                                .fill(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(isSelected ? Color.clear : Color.white.opacity(0.08), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func calibrationTile(
        title: String,
        code: String,
        subtitle: String,
        accentHex: String,
        imageData: Data?,
        isSelected: Bool,
        action: (() -> Void)?
    ) -> some View {
        let content = VStack(alignment: .leading, spacing: 8) {
            ZStack {
                GrainyColors.anodizedMetal
                #if canImport(UIKit)
                if let imageData, let uiImage = UIImage(data: imageData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    ProgressView()
                        .tint(GrainyColors.etchedSilver)
                }
                #endif
            }
            .frame(height: 112)
            .frame(maxWidth: .infinity)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))

            HStack {
                RoundedRectangle(cornerRadius: 1)
                    .fill(GrainyColors.fromHex(accentHex))
                    .frame(width: 14, height: 3)
                Spacer()
                Text(code)
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(isSelected ? GrainyColors.meterAmber : GrainyColors.etchedSilver)
            }

            Text(title)
                .font(GrainyTypography.cameraPlate)
                .tracking(0.8)
                .foregroundStyle(GrainyColors.ivoryPrimary)
                .lineLimit(1)

            Text(subtitle)
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.etchedSilver)
                .lineLimit(1)
        }
        .padding(10)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(
                    isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark,
                    lineWidth: isSelected ? 1.5 : 0.75
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

        return Group {
            if let action {
                Button(action: action) { content }
                    .buttonStyle(.plain)
            } else {
                content
            }
        }
    }
}
