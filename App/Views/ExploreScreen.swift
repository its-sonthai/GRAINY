import GrainyCore
import GrainyUI
import SwiftUI

/// Visually rich editorial discovery section powered by Supabase remote sync + offline cache:
/// featured photography styles, seasonal curated recipes, new camera releases, monographs, and collection roadmap.
struct ExploreScreen: View {
    @Bindable var viewModel: ExploreViewModel
    let calibrationViewModel: CalibrationViewModel
    let activeCameraID: String
    let onSelectCameraForShooting: (CameraProfile) -> Void
    let onSelectRecipeForShooting: (CameraRecipe) -> Void
    var language: AppLanguage = .english

    @State private var isLookbookPresented = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.xl) {
                    EditorialSectionHeader(
                        kicker: viewModel.isUsingRemoteFeed
                            ? L10n.t("GRAINY JOURNAL · LIVE EDITION", vi: "TẠP CHÍ GRAINY · TRỰC TUYẾN", language: language)
                            : L10n.t("GRAINY JOURNAL · ISSUE 01", vi: "TẠP CHÍ GRAINY · SỐ 01", language: language),
                        title: L10n.t("Every camera tells a different story.", vi: "Mỗi chiếc máy ảnh kể một câu chuyện riêng.", language: language),
                        trailingLabel: L10n.t("5 LAUNCH STOCKS", vi: "5 DÒNG PHIM GỐC", language: language),
                        isDark: false
                    )

                    styleFilterStrip

                    if let hero = viewModel.filteredStories.first {
                        heroStoryCard(hero)
                    }

                    if !viewModel.filteredCuratedRecipes.isEmpty {
                        curatedRecipesSection
                    }

                    if !viewModel.cameraReleases.isEmpty {
                        cameraReleasesSection
                    }

                    VStack(alignment: .leading, spacing: GrainySpacing.sm) {
                        HStack {
                            Text("LAUNCH CAMERA MONOGRAPHS")
                                .font(GrainyTypography.sectionKicker)
                                .tracking(1.3)
                                .foregroundStyle(GrainyColors.inkSecondary)

                            Spacer()

                            Button {
                                isLookbookPresented = true
                            } label: {
                                Text("COMPARE ALL 5 →")
                                    .font(GrainyTypography.instrumentSmall)
                                    .tracking(0.8)
                                    .foregroundStyle(GrainyColors.softBrown)
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(viewModel.filteredStories.dropFirst()) { story in
                            editorialStoryRow(story)
                        }
                    }

                    VStack(alignment: .leading, spacing: GrainySpacing.sm) {
                        EditorialSectionHeader(
                            kicker: "COLLECTION ARCHITECTURE",
                            title: "Five Virtual Camera Families",
                            trailingLabel: "ROADMAP",
                            isDark: false
                        )

                        ForEach(CameraCategory.allCases) { category in
                            categoryRoadmapRow(category)
                        }
                    }
                }
                .padding(GrainySpacing.lg)
            }
            .refreshable {
                await viewModel.refreshFromRemote()
            }
            .background(GrainyColors.paperPrimary.ignoresSafeArea())
            .task {
                await viewModel.loadFeed()
            }
            .sheet(item: $viewModel.selectedStory) { story in
                StoryDetailSheet(
                    story: story,
                    camera: viewModel.camera(for: story),
                    onShootWithCamera: { profile in
                        viewModel.selectedStory = nil
                        onSelectCameraForShooting(profile)
                    }
                )
            }
            .sheet(isPresented: $isLookbookPresented) {
                CameraCalibrationMatrixView(
                    viewModel: calibrationViewModel,
                    activeCameraID: activeCameraID,
                    onSelectCamera: { profile in
                        onSelectCameraForShooting(profile)
                    }
                )
            }
            .alert("Explore", isPresented: Binding(
                get: { viewModel.statusMessage != nil },
                set: { if !$0 { viewModel.statusMessage = nil } }
            )) {
                Button("OK", role: .cancel) { viewModel.statusMessage = nil }
            } message: {
                Text(viewModel.statusMessage ?? "")
            }
        }
    }

    private var styleFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                styleChip(title: "ALL STYLES", isSelected: viewModel.selectedStyleFilter == nil) {
                    viewModel.selectedStyleFilter = nil
                }
                ForEach(viewModel.availableStyleTags, id: \.self) { tag in
                    styleChip(title: tag.uppercased(), isSelected: viewModel.selectedStyleFilter == tag) {
                        viewModel.selectedStyleFilter = tag
                    }
                }
            }
        }
    }

    private func styleChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(GrainyTypography.instrumentSmall)
                .tracking(0.8)
                .foregroundStyle(isSelected ? GrainyColors.paperPrimary : GrainyColors.inkSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(isSelected ? GrainyColors.inkPrimary : GrainyColors.paperSecondary)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                        .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        }
        .buttonStyle(.plain)
    }

    private var curatedRecipesSection: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.sm) {
            Text("SEASONAL FILM RECIPES")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.3)
                .foregroundStyle(GrainyColors.inkSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GrainySpacing.sm) {
                    ForEach(viewModel.filteredCuratedRecipes) { spotlight in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(spotlight.seasonTag.uppercased())
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.desaturatedOlive)

                            Text(spotlight.title)
                                .font(GrainyTypography.editorialHeadline)
                                .foregroundStyle(GrainyColors.inkPrimary)
                                .lineLimit(1)

                            Text(spotlight.subtitle)
                                .font(GrainyTypography.uiCaption)
                                .foregroundStyle(GrainyColors.inkSecondary)
                                .lineLimit(2)

                            Text("\(Int(spotlight.recipe.temperature))K · Grain \(Int(spotlight.recipe.grain * 100))% · Halation \(Int(spotlight.recipe.halation * 100))%")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.softBrown)

                            Spacer(minLength: 4)

                            HStack(spacing: 8) {
                                Button("SHOOT") {
                                    onSelectRecipeForShooting(spotlight.recipe)
                                }
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.paperPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(GrainyColors.inkPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                                .buttonStyle(.plain)

                                Button("SAVE") {
                                    Task { await viewModel.saveCuratedRecipe(spotlight) }
                                }
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.inkPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .overlay(
                                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                        .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
                                )
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(GrainySpacing.md)
                        .frame(width: 248, height: 176, alignment: .topLeading)
                        .background(GrainyColors.paperSecondary)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                }
            }
        }
    }

    private var cameraReleasesSection: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.sm) {
            Text("NEW CAMERA RELEASES")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.3)
                .foregroundStyle(GrainyColors.inkSecondary)

            ForEach(viewModel.cameraReleases) { release in
                let camera = viewModel.camera(for: release)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(release.badgeLabel)
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(0.9)
                            .foregroundStyle(GrainyColors.tungstenAmber)
                        Spacer()
                        Text(release.category.shortLabel)
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.inkSecondary)
                    }

                    Text(release.title)
                        .font(GrainyTypography.uiTitle)
                        .foregroundStyle(GrainyColors.inkPrimary)

                    Text(release.releaseNotes)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.inkSecondary)

                    if let camera {
                        Button("TRY \(camera.displayName) →") {
                            onSelectCameraForShooting(camera)
                        }
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.softBrown)
                        .padding(.top, 2)
                        .buttonStyle(.plain)
                    }
                }
                .padding(GrainySpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GrainyColors.paperSecondary)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                        .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
        }
    }

    private func heroStoryCard(_ story: EditorialStory) -> some View {
        let camera = viewModel.camera(for: story)

        return VStack(alignment: .leading, spacing: GrainySpacing.md) {
            HStack {
                Text(story.kicker)
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.75))

                Spacer()

                Text("\(story.readMinutes) MIN READ")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.meterAmber)
            }

            RoundedRectangle(cornerRadius: 1.5)
                .fill(GrainyColors.fromHex(story.accentHex))
                .frame(width: 42, height: 4)

            Text(story.title)
                .font(GrainyTypography.editorialTitle)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text(story.bodySummary)
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.etchedSilver)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                if let camera {
                    Button {
                        onSelectCameraForShooting(camera)
                    } label: {
                        Text("LOAD \(camera.displayName)")
                            .font(GrainyTypography.cameraPlate)
                            .tracking(1.0)
                            .foregroundStyle(GrainyColors.charcoalPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(GrainyColors.ivoryPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    viewModel.selectedStory = story
                } label: {
                    Text("READ NOTES")
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(1.0)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
        .padding(GrainySpacing.lg)
        .background(GrainyColors.charcoalPrimary)
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private func editorialStoryRow(_ story: EditorialStory) -> some View {
        Button {
            viewModel.selectedStory = story
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(GrainyColors.fromHex(story.accentHex))
                        .frame(width: 18, height: 4)

                    Text(story.seasonTag.uppercased())
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.9)
                        .foregroundStyle(GrainyColors.desaturatedOlive)

                    Spacer()

                    Text("\(story.readMinutes) MIN")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.inkSecondary)
                }

                Text(story.title)
                    .font(GrainyTypography.editorialHeadline)
                    .foregroundStyle(GrainyColors.inkPrimary)
                    .multilineTextAlignment(.leading)

                Text(story.subtitle)
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.inkSecondary)
                    .multilineTextAlignment(.leading)
            }
            .padding(GrainySpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GrainyColors.paperSecondary)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
        }
        .buttonStyle(.plain)
    }

    private func categoryRoadmapRow(_ category: CameraCategory) -> some View {
        let launchCount = viewModel.launchCameras.filter { $0.category == category }.count

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(category.displayName.uppercased())
                    .font(GrainyTypography.cameraPlate)
                    .tracking(1.0)
                    .foregroundStyle(GrainyColors.inkPrimary)

                Spacer()

                Text(launchCount > 0 ? "\(launchCount) LAUNCH READY" : "POST-LAUNCH EXPANSION")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(launchCount > 0 ? GrainyColors.desaturatedOlive : GrainyColors.inkSecondary)
            }

            Text(category.editorialDescription)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.inkSecondary)

            Text(category.plannedCameraNames.joined(separator: " · "))
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.softBrown)
                .padding(.top, 2)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle().fill(GrainyColors.hairlineLight).frame(height: 0.75)
        }
    }
}

private struct StoryDetailSheet: View {
    let story: EditorialStory
    let camera: CameraProfile?
    let onShootWithCamera: (CameraProfile) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    EditorialSectionHeader(
                        kicker: "\(story.kicker) · \(story.seasonTag)",
                        title: story.title,
                        trailingLabel: "\(story.readMinutes) MIN",
                        isDark: false
                    )

                    Text(story.subtitle)
                        .font(GrainyTypography.uiTitle)
                        .foregroundStyle(GrainyColors.inkSecondary)

                    Text(story.bodySummary)
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.inkPrimary)
                        .lineSpacing(5)

                    if let camera {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("FEATURED CAMERA STOCK")
                                .font(GrainyTypography.sectionKicker)
                                .tracking(1.1)
                                .foregroundStyle(GrainyColors.softBrown)

                            Text("\(camera.displayName) — \(camera.subtitle)")
                                .font(GrainyTypography.editorialHeadline)
                                .foregroundStyle(GrainyColors.inkPrimary)

                            Text("\(camera.experience.filmStockCode) · \(camera.experience.focalLengthHintMM)MM · \(camera.experience.isoLabel) · \(camera.framing.defaultAspectRatio.displayLabel)")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.inkSecondary)

                            Button {
                                onShootWithCamera(camera)
                            } label: {
                                Text("SHOOT WITH \(camera.displayName)")
                                    .font(GrainyTypography.cameraPlate)
                                    .tracking(1.0)
                                    .foregroundStyle(GrainyColors.paperPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(GrainyColors.inkPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 4)
                        }
                        .padding(GrainySpacing.md)
                        .background(GrainyColors.paperSecondary)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.paperPrimary.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(GrainyColors.softBrown)
                }
            }
        }
    }
}
