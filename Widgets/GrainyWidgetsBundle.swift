import SwiftUI
import WidgetKit

private struct GrainyWidgetCamera: Identifiable, Sendable {
    let id: String
    let label: String
    let code: String
    let symbolName: String
    let accent: Color
    let deepLinkURL: URL
}

private let grainyWidgetCameras: [GrainyWidgetCamera] = [
    GrainyWidgetCamera(
        id: "grainy.digital.x100_vintage",
        label: "X100",
        code: "SIM",
        symbolName: "camera.aperture",
        accent: Color(red: 0.84, green: 0.63, blue: 0.39),
        deepLinkURL: URL(string: "grainy://camera?id=grainy.digital.x100_vintage")!
    ),
    GrainyWidgetCamera(
        id: "grainy.film.milk_and_cream",
        label: "MILK 200",
        code: "35MM",
        symbolName: "camera.macro",
        accent: Color(red: 0.85, green: 0.81, blue: 0.75),
        deepLinkURL: URL(string: "grainy://camera?id=grainy.film.milk_and_cream")!
    ),
    GrainyWidgetCamera(
        id: "grainy.film.golden_summer",
        label: "GOLD 400",
        code: "FILM",
        symbolName: "sun.max",
        accent: Color(red: 0.76, green: 0.48, blue: 0.20),
        deepLinkURL: URL(string: "grainy://camera?id=grainy.film.golden_summer")!
    ),
    GrainyWidgetCamera(
        id: "grainy.ccd.ccd_flash",
        label: "CCD 04",
        code: "CCD",
        symbolName: "bolt.fill",
        accent: Color(red: 0.44, green: 0.64, blue: 0.76),
        deepLinkURL: URL(string: "grainy://camera?id=grainy.ccd.ccd_flash")!
    ),
    GrainyWidgetCamera(
        id: "grainy.analog.instant_600",
        label: "INSTANT",
        code: "600",
        symbolName: "photo.artframe",
        accent: Color(red: 0.90, green: 0.88, blue: 0.84),
        deepLinkURL: URL(string: "grainy://camera?id=grainy.analog.instant_600")!
    ),
    GrainyWidgetCamera(
        id: "normal",
        label: "NORMAL",
        code: "0 EV",
        symbolName: "circle.dotted.circle",
        accent: Color(red: 0.62, green: 0.61, blue: 0.59),
        deepLinkURL: URL(string: "grainy://normal")!
    )
]

private struct GrainyWidgetEntry: TimelineEntry, Sendable {
    let date: Date
}

private struct GrainyWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> GrainyWidgetEntry {
        GrainyWidgetEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (GrainyWidgetEntry) -> Void) {
        completion(GrainyWidgetEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GrainyWidgetEntry>) -> Void) {
        completion(Timeline(entries: [GrainyWidgetEntry(date: .now)], policy: .never))
    }
}

private let widgetBackground = Color(red: 0.031, green: 0.031, blue: 0.031)
private let widgetSurface = Color(red: 0.11, green: 0.11, blue: 0.11)
private let widgetIvory = Color(red: 0.96, green: 0.95, blue: 0.92)
private let widgetSilver = Color(red: 0.59, green: 0.57, blue: 0.55)
private let widgetAmber = Color(red: 0.84, green: 0.63, blue: 0.39)

private struct GrainyWidgetTile: View {
    let camera: GrainyWidgetCamera

    var body: some View {
        Link(destination: camera.deepLinkURL) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(widgetSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(camera.accent.opacity(0.35), lineWidth: 0.8)
                        )

                    VStack(spacing: 4) {
                        Image(systemName: camera.symbolName)
                            .font(.system(size: 16, weight: .light))
                            .foregroundStyle(camera.accent)
                        Text(camera.code)
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(widgetSilver)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Text(camera.label)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(widgetIvory)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }
}

private struct GrainySmallWidgetView: View {
    let entry: GrainyWidgetEntry
    private let featured = grainyWidgetCameras[0]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("GRAINY")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(widgetAmber)
                Spacer()
                Circle()
                    .fill(widgetAmber)
                    .frame(width: 6, height: 6)
            }

            Spacer()

            Image(systemName: featured.symbolName)
                .font(.system(size: 28, weight: .ultraLight))
                .foregroundStyle(widgetIvory)

            VStack(alignment: .leading, spacing: 2) {
                Text("X100 VINTAGE")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(widgetIvory)
                Text("Quick Launch")
                    .font(.system(size: 10.5))
                    .foregroundStyle(widgetSilver)
            }
        }
        .padding(4)
        .widgetURL(featured.deepLinkURL)
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }
}

private struct GrainyMediumWidgetView: View {
    let entry: GrainyWidgetEntry
    private let cameras = Array(grainyWidgetCameras.prefix(4))

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("GRAINY · QUICK CAMERAS")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(widgetAmber)
                Spacer()
                Text("TAP TO SHOOT")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(widgetSilver)
            }

            HStack(spacing: 8) {
                ForEach(cameras) { cam in
                    GrainyWidgetTile(camera: cam)
                }
            }
        }
        .padding(4)
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }
}

private struct GrainyLargeWidgetView: View {
    let entry: GrainyWidgetEntry
    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("GRAINY CAMERA BAG")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(widgetAmber)
                Spacer()
                Link(destination: URL(string: "grainy://gallery")!) {
                    Text("GALLERY →")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(widgetIvory)
                }
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(grainyWidgetCameras) { cam in
                    GrainyWidgetTile(camera: cam)
                        .frame(height: 118)
                }
            }
        }
        .padding(4)
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }
}

struct GrainyQuickLaunchWidget: Widget {
    let kind = "GrainyQuickLaunchWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GrainyWidgetProvider()) { entry in
            GrainySmallWidgetView(entry: entry)
        }
        .configurationDisplayName("GRAINY Quick Camera")
        .description("Launch directly into X100 Vintage from your Home Screen.")
        .supportedFamilies([.systemSmall])
    }
}

struct GrainyCameraShelfWidget: Widget {
    let kind = "GrainyCameraShelfWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GrainyWidgetProvider()) { entry in
            GrainyMediumWidgetView(entry: entry)
        }
        .configurationDisplayName("GRAINY Camera Shelf")
        .description("Open four favorite film & digital cameras in one tap.")
        .supportedFamilies([.systemMedium])
    }
}

struct GrainyCameraBagWidget: Widget {
    let kind = "GrainyCameraBagWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GrainyWidgetProvider()) { entry in
            GrainyLargeWidgetView(entry: entry)
        }
        .configurationDisplayName("GRAINY Camera Bag")
        .description("Six-camera quick launcher including Instant 600 and Normal mode.")
        .supportedFamilies([.systemLarge])
    }
}

@main
struct GrainyWidgetsBundle: WidgetBundle {
    var body: some Widget {
        GrainyQuickLaunchWidget()
        GrainyCameraShelfWidget()
        GrainyCameraBagWidget()
    }
}
