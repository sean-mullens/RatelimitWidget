import Foundation
import WidgetKit
import Shared

struct RateLimitEntry: TimelineEntry {
    let date: Date
    let usage: UsageData?
    let isPlaceholder: Bool

    static let placeholder = RateLimitEntry(
        date: Date(),
        usage: nil,
        isPlaceholder: true
    )

    static func noData() -> RateLimitEntry {
        RateLimitEntry(
            date: Date(),
            usage: nil,
            isPlaceholder: false
        )
    }
}
