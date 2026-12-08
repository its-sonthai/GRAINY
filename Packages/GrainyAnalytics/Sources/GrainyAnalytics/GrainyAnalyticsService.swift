import Foundation
import GrainyCore
import OSLog

#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif

public struct AnalyticsEventRecord: Equatable, Sendable {
    public let name: String
    public let parameters: [String: String]
    public let timestamp: Date
}

/// Privacy-first analytics service supporting Firebase Analytics when configured,
/// strictly honoring the user's opt-out setting immediately with zero leaked events.
public actor GrainyAnalyticsService: AnalyticsServicing {
    private var isEnabled: Bool
    private var eventRingBuffer: [AnalyticsEventRecord] = []
    private let maxBufferedEvents: Int

    public init(isEnabled: Bool = true, maxBufferedEvents: Int = 100) {
        self.isEnabled = isEnabled
        self.maxBufferedEvents = max(10, maxBufferedEvents)
        #if canImport(FirebaseAnalytics)
        Analytics.setAnalyticsCollectionEnabled(isEnabled)
        #endif
    }

    public func track(event: String, parameters: [String: String] = [:]) async {
        guard isEnabled else { return }

        let sanitizedEvent = Self.sanitizeIdentifier(event, maxLength: 40)
        var sanitizedParams: [String: String] = [:]
        for (key, value) in parameters {
            let cleanKey = Self.sanitizeIdentifier(key, maxLength: 40)
            sanitizedParams[cleanKey] = String(value.prefix(100))
        }

        let record = AnalyticsEventRecord(
            name: sanitizedEvent,
            parameters: sanitizedParams,
            timestamp: Date()
        )
        eventRingBuffer.append(record)
        if eventRingBuffer.count > maxBufferedEvents {
            eventRingBuffer.removeFirst(eventRingBuffer.count - maxBufferedEvents)
        }

        #if canImport(FirebaseAnalytics)
        Analytics.logEvent(sanitizedEvent, parameters: sanitizedParams)
        #endif

        AppLogger.app.debug("Analytics[\(sanitizedEvent, privacy: .public)] params=\(sanitizedParams.description, privacy: .public)")
    }

    public func setCollectionEnabled(_ enabled: Bool) async {
        self.isEnabled = enabled
        if !enabled {
            eventRingBuffer.removeAll()
        }
        #if canImport(FirebaseAnalytics)
        Analytics.setAnalyticsCollectionEnabled(enabled)
        #endif
        AppLogger.app.info("Analytics collection enabled=\(enabled)")
    }

    public func isCollectionEnabled() -> Bool {
        isEnabled
    }

    public func recentEvents() -> [AnalyticsEventRecord] {
        eventRingBuffer
    }

    private static func sanitizeIdentifier(_ raw: String, maxLength: Int) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))
        let mapped = raw.lowercased().unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let cleaned = String(mapped).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return String((cleaned.isEmpty ? "event" : cleaned).prefix(maxLength))
    }
}
