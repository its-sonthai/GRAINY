import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Sheet for loading a new 12/24/36-exposure Film Roll or managing the currently loaded canister.
struct FilmRollLoadSheet: View {
    @Bindable var viewModel: FilmRollViewModel
    let activeRoll: FilmRoll?
    let hapticsEnabled: Bool
    let onRollLoaded: (FilmRoll) -> Void
    let onUnloadActiveRoll: () -> Void
    let onOpenRollDetail: (FilmRoll) -> Void
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    EditorialSectionHeader(
                        kicker: "ANALOG FILM CANISTER",
                        title: "Virtual Film Roll",
                        trailingLabel: activeRoll != nil ? "LOADED" : "FREESTYLE",
                        isDark: true
                    )

                    if let status = viewModel.statusMessage {
                        Text(status)
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.meterAmber)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(GrainyColors.charcoalElevated)
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }

                    if let activeRoll {
                        activeRollCard(activeRoll)
                    }

                    loadNewRollForm
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
            .task {
                await viewModel.refresh()
            }
        }
        .preferredColorScheme(.dark)
    }

    private func activeRollCard(_ roll: FilmRoll) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("CURRENTLY LOADED ROLL")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.meterAmber)
                Spacer()
                FilmCounterBadge(
                    captured: roll.capturedCount,
                    capacity: roll.capacity.rawValue,
                    isBlindMode: roll.isBlindMode
                )
            }

            Text(roll.title)
                .font(GrainyTypography.editorialHeadline)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text("\(roll.cameraDisplayName) · \(roll.remainingExposures) exposures remaining\(roll.isBlindMode ? " · Darkroom Lock Active" : "")")
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)

            HStack(spacing: 10) {
                Button {
                    dismiss()
                    onOpenRollDetail(roll)
                } label: {
                    Text("INSPECT ROLL")
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.9)
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(GrainyColors.ivoryPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }
                .buttonStyle(.plain)

                Button {
                    onUnloadActiveRoll()
                    dismiss()
                } label: {
                    Text("SHOOT FREESTYLE")
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.9)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(GrainySpacing.md)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.meterAmber.opacity(0.45), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private var loadNewRollForm: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.md) {
            Text("LOAD NEW ROLL")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            TextField("Roll title (e.g., Weekend in Kyoto)", text: $viewModel.newRollTitle)
                .font(GrainyTypography.uiBody)
                .padding(12)
                .background(GrainyColors.charcoalElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

            // 12 / 24 / 36 Exposure selector
            VStack(alignment: .leading, spacing: 8) {
                Text("EXPOSURES")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.etchedSilver)

                HStack(spacing: 8) {
                    ForEach(FilmRollCapacity.allCases) { capacity in
                        let isSelected = (viewModel.selectedCapacity == capacity)
                        let isUnlocked = viewModel.canSelectCapacity(capacity)
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            if isUnlocked {
                                viewModel.selectedCapacity = capacity
                            } else {
                                onOpenPaywall(.advancedFilmRoll)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(capacity.displayLabel)
                                    .font(GrainyTypography.instrumentReadout)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                if !isUnlocked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 9))
                                }
                            }
                            .foregroundStyle(isSelected ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                    .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: 0.75)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Camera stock selector
            VStack(alignment: .leading, spacing: 8) {
                Text("CAMERA STOCK")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.etchedSilver)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.availableCameras) { camera in
                            let isSelected = (viewModel.selectedCamera.id == camera.id)
                            Button {
                                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                                viewModel.selectedCamera = camera
                                viewModel.selectedRecipe = nil
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(GrainyColors.fromHex(camera.experience.accentHex))
                                        .frame(width: 6, height: 6)
                                    Text(camera.displayName)
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.etchedSilver)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(GrainyColors.charcoalElevated)
                                .overlay(
                                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                        .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: isSelected ? 1.25 : 0.75)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Optional Film Stock selector when camera accepts interchangeable rolls
            if viewModel.selectedCamera.experience.supportsFilmRollSelection, !viewModel.availableFilmStocks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("FILM STOCK EMULSION")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.etchedSilver)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            recipeChip(title: "CAMERA NATIVE", isSelected: viewModel.selectedFilmStock == nil) {
                                viewModel.selectedFilmStock = nil
                            }
                            ForEach(viewModel.availableFilmStocks) { stock in
                                let isSelected = viewModel.selectedFilmStock?.id == stock.id
                                let isLocked = !viewModel.subscriptionState.canAccessFilmStock(stock)
                                Button {
                                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                    if isLocked {
                                        onOpenPaywall(.lockedFilmStock(stockName: stock.name))
                                    } else {
                                        viewModel.selectedFilmStock = stock
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(GrainyColors.fromHex(stock.accentHex))
                                            .frame(width: 6, height: 6)
                                        Text(stock.name.uppercased())
                                            .font(GrainyTypography.instrumentSmall)
                                            .foregroundStyle(isSelected ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                                        if isLocked {
                                            Image(systemName: "lock.fill")
                                                .font(.system(size: 8))
                                                .foregroundStyle(GrainyColors.meterAmber)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalElevated)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                            .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: 0.75)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            // Optional custom recipe selector matching chosen camera
            let matchingRecipes = viewModel.savedRecipes.filter { $0.baseCameraID == viewModel.selectedCamera.id }
            if !matchingRecipes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("OPTIONAL LAB RECIPE")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.etchedSilver)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            recipeChip(title: "STOCK BASELINE", isSelected: viewModel.selectedRecipe == nil) {
                                viewModel.selectedRecipe = nil
                            }
                            ForEach(matchingRecipes) { recipe in
                                recipeChip(title: recipe.name.uppercased(), isSelected: viewModel.selectedRecipe?.id == recipe.id) {
                                    viewModel.selectedRecipe = recipe
                                }
                            }
                        }
                    }
                }
            }

            // Optional Darkroom Lock (Blind Roll) mode
            Toggle(isOn: $viewModel.isBlindModeEnabled) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Darkroom Lock (Blind Roll)")
                            .font(GrainyTypography.uiBody)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                        if !viewModel.canEnableBlindMode {
                            Text("PRO")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(GrainyColors.meterAmber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 2)
                                        .strokeBorder(GrainyColors.meterAmber, lineWidth: 0.75)
                                )
                        }
                    }
                    Text("Conceals every captured frame inside the canister until all exposures are taken and you develop the roll.")
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
            }
            .tint(GrainyColors.safelightCrimson)
            .padding(12)
            .background(GrainyColors.charcoalElevated)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

            if !viewModel.canEnableBlindMode {
                Button {
                    onOpenPaywall(.advancedFilmRoll)
                } label: {
                    HStack {
                        Text("UNLOCK 24 / 36 EXP ROLLS & DARKROOM LOCK")
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(0.6)
                            .foregroundStyle(GrainyColors.meterAmber)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(GrainyColors.meterAmber)
                    }
                    .padding(12)
                    .background(GrainyColors.charcoalElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                            .strokeBorder(GrainyColors.meterAmber.opacity(0.45), lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }
                .buttonStyle(.plain)
            }

            Button {
                if let loaded = viewModel.createAndLoadRoll() {
                    GrainyHaptics.shutterRelease(style: .slrMechanical, enabled: hapticsEnabled)
                    onRollLoaded(loaded)
                    dismiss()
                }
            } label: {
                Text("LOAD \(viewModel.selectedCapacity.displayLabel) INTO CAMERA")
                    .font(GrainyTypography.cameraPlate)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(GrainyColors.ivoryPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
            .buttonStyle(.plain)
        }
    }

    private func recipeChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(isSelected ? GrainyColors.charcoalPrimary : GrainyColors.etchedSilver)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalElevated)
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        }
        .buttonStyle(.plain)
    }
}

/// Full Film Roll review, Darkroom Develop reveal, numbered 35mm frame strip, Contact Sheet viewer,
/// and complete roll batch export screen.
struct FilmRollDetailScreen: View {
    @Bindable var viewModel: FilmRollViewModel
    let initialRoll: FilmRoll
    let photoVault: any PhotoVaultServicing
    let hapticsEnabled: Bool
    let onReturnToCamera: () -> Void
    let onOpenPhoto: ([CapturedPhoto], UUID) -> Void

    @State private var isContactSheetPresented: Bool = false

    private var roll: FilmRoll {
        viewModel.rolls.first { $0.id == initialRoll.id } ?? initialRoll
    }

    private var rollPhotos: [CapturedPhoto] {
        viewModel.photos(for: roll)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                EditorialSectionHeader(
                    kicker: "35MM FILM ROLL · \(roll.cameraDisplayName)",
                    title: roll.title,
                    trailingLabel: "\(roll.capturedCount) / \(roll.capacity.rawValue) EXP",
                    isDark: true
                )

                if let message = viewModel.statusMessage {
                    Text(message)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.meterAmber)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(GrainyColors.charcoalElevated)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }

                if roll.state == .readyToDevelop {
                    developRollStage
                } else if !roll.canPreviewPhotos {
                    sealedCanisterStage
                } else {
                    developedRollActions
                    numberedFrameStripGrid
                }
            }
            .padding(GrainySpacing.lg)
        }
        .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.refresh()
        }
        .sheet(isPresented: $isContactSheetPresented) {
            ContactSheetPreviewSheet(
                roll: roll,
                sheetData: viewModel.contactSheetDataByRollID[roll.id],
                shareURL: viewModel.contactSheetShareURLByRollID[roll.id],
                isGenerating: viewModel.isGeneratingContactSheet,
                onSaveToPhotos: {
                    Task { await viewModel.exportContactSheetToPhotos(for: roll) }
                }
            )
        }
    }

    private var sealedCanisterStage: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.md) {
            HStack(spacing: 8) {
                Circle()
                    .fill(GrainyColors.safelightCrimson)
                    .frame(width: 8, height: 8)
                Text("DARKROOM LOCK · CANISTER SEALED")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.safelightCrimson)
            }

            Text("Complete All \(roll.capacity.rawValue) Exposures to Develop")
                .font(GrainyTypography.editorialTitle)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text("This Blind Roll has \(roll.remainingExposures) exposures remaining. Every frame is safely stored in your darkroom vault and will reveal together once the roll finishes.")
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.etchedSilver)

            Button(action: onReturnToCamera) {
                Text("CONTINUE SHOOTING ROLL")
                    .font(GrainyTypography.cameraPlate)
                    .tracking(1.0)
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(GrainyColors.ivoryPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
            .buttonStyle(.plain)
        }
        .padding(GrainySpacing.lg)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.safelightCrimson.opacity(0.4), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private var developRollStage: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.md) {
            Text("ROLL COMPLETE · READY FOR DARKROOM")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.meterAmber)

            Text("Develop \(roll.capturedCount) Exposures")
                .font(GrainyTypography.editorialTitle)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text("Unseal your finished roll to review every frame, generate an archival 35mm contact sheet, and export the complete roll to Apple Photos.")
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.etchedSilver)

            Button {
                GrainyHaptics.shutterRelease(style: .slrMechanical, enabled: hapticsEnabled)
                _ = viewModel.developRoll(roll)
            } label: {
                Text("DEVELOP FILM ROLL")
                    .font(GrainyTypography.cameraPlate)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(GrainyColors.meterAmber)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
            .buttonStyle(.plain)
        }
        .padding(GrainySpacing.lg)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.meterAmber.opacity(0.6), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private var developedRollActions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    isContactSheetPresented = true
                    Task { _ = await viewModel.generateContactSheet(for: roll) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "film")
                        Text("35MM CONTACT SHEET")
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(0.8)
                    }
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(GrainyColors.ivoryPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }
                .buttonStyle(.plain)
                .disabled(rollPhotos.isEmpty)

                Button {
                    Task { await viewModel.exportCompleteRollToPhotos(roll, includeContactSheet: true) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down.on.square")
                        Text(viewModel.isExportingRoll ? "\(viewModel.batchExportCompleted)/\(viewModel.batchExportTotal)" : "EXPORT ROLL")
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(0.8)
                            .monospacedDigit()
                    }
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(GrainyColors.charcoalElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                            .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }
                .buttonStyle(.plain)
                .disabled(rollPhotos.isEmpty || viewModel.isExportingRoll)
            }
        }
    }

    private var numberedFrameStripGrid: some View {
        let columns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8)
        ]

        return Group {
            if rollPhotos.isEmpty {
                Text("No exposures captured on this roll yet. Return to Camera to expose Frame 01A.")
                    .font(GrainyTypography.uiBody)
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .padding(.top, 8)
            } else {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Array(rollPhotos.enumerated()), id: \.element.id) { idx, photo in
                        let frameCode = String(format: "%02dA", photo.frameNumber ?? (idx + 1))
                        Button {
                            onOpenPhoto(rollPhotos, photo.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                VaultThumbnailView(
                                    relativePath: photo.thumbnailRelativePath,
                                    fallbackLabel: frameCode,
                                    photoVault: photoVault
                                )
                                .aspectRatio(CGFloat(photo.aspectRatio.portraitRatio), contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))

                                Text(frameCode)
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(GrainyColors.meterAmber)
                            }
                            .padding(6)
                            .background(GrainyColors.charcoalElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.5)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct ContactSheetPreviewSheet: View {
    let roll: FilmRoll
    let sheetData: Data?
    let shareURL: URL?
    let isGenerating: Bool
    let onSaveToPhotos: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: GrainySpacing.md) {
                ScrollView([.horizontal, .vertical]) {
                    #if canImport(UIKit)
                    if let sheetData, let uiImage = UIImage(data: sheetData) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .padding(GrainySpacing.md)
                    } else if isGenerating {
                        VStack(spacing: 12) {
                            ProgressView().tint(GrainyColors.meterAmber)
                            Text("COMPOSING 35MM CONTACT SHEET...")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.etchedSilver)
                        }
                        .frame(maxWidth: .infinity, minHeight: 320)
                    }
                    #endif
                }

                HStack(spacing: 10) {
                    Button(action: onSaveToPhotos) {
                        Text("SAVE SHEET TO PHOTOS")
                            .font(GrainyTypography.cameraPlate)
                            .tracking(0.9)
                            .foregroundStyle(GrainyColors.charcoalPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(GrainyColors.ivoryPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                    .buttonStyle(.plain)
                    .disabled(sheetData == nil)

                    if let shareURL {
                        ShareLink(item: shareURL) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(GrainyColors.ivoryPrimary)
                                .frame(width: 48, height: 44)
                                .background(GrainyColors.charcoalElevated)
                                .overlay(
                                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                        }
                    }
                }
                .padding(.horizontal, GrainySpacing.md)
                .padding(.bottom, GrainySpacing.md)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationTitle("35mm Contact Sheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
