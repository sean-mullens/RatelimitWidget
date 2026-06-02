import WidgetKit
import SwiftUI
import OSLog
import Shared

private let log = Logger(subsystem: "com.seanmullens.ratelimitwidget", category: "Widget")

@main
struct RateLimitWidget: Widget {
    let kind = RateLimitWidgetConstants.kind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            RateLimitWidgetView(entry: entry)
        }
        .configurationDisplayName("Rate Limits")
        .description("Claude Code & Codex CLI usage at a glance")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> RateLimitEntry {
        log.notice("Widget: placeholder() called")
        return RateLimitEntry.placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (RateLimitEntry) -> Void) {
        log.notice("Widget: getSnapshot() called — context=\(context.isPreview ? "preview" : "widget")")
        let entry = loadData()
        log.notice("Widget: getSnapshot() returning entry: isPlaceholder=\(entry.isPlaceholder) hasUsage=\(entry.usage != nil)")
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RateLimitEntry>) -> Void) {
        log.notice("Widget: getTimeline() called")
        let entry = loadData()
        let now = Date()
        let timelineEntry = RateLimitEntry(date: now, usage: entry.usage, isPlaceholder: false)
        let refreshDate = now.addingTimeInterval(RateLimitWidgetConstants.refreshInterval)
        let timeline = Timeline<RateLimitEntry>(entries: [timelineEntry], policy: .after(refreshDate))
        log.notice("Widget: returning timeline with 1 entry, policy=.after(\(refreshDate))")
        completion(timeline)
    }

    private func loadData() -> RateLimitEntry {
        log.notice("Widget: loadData() — AppGroup.identifier=\(AppGroup.identifier)")

        guard let usage = AppGroup.loadUsageData() else {
            log.warning("Widget: AppGroup.loadUsageData() returned nil — no data file")
            return .noData()
        }

        log.notice("Widget: SUCCESS — claude=\(usage.claude != nil) codex=\(usage.codex != nil, privacy: .public) lastUpdated=\(usage.lastUpdated?.description ?? "nil", privacy: .public) errorCount=\(usage.errorCount) lastError=\(usage.lastError ?? "nil", privacy: .public)")
        return RateLimitEntry(date: Date(), usage: usage, isPlaceholder: false)
    }
}
