import Foundation

public enum ClaudeUsageParseError: LocalizedError, Equatable {
    case invalidResponse(String)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse(let detail):
            return "Invalid Claude usage response: \(detail)"
        }
    }
}

public enum ClaudeUsageParser {
    public static func parse(_ json: [String: Any]) -> Result<UsageData.ClaudeUsage, ClaudeUsageParseError> {
        guard let fiveHourData = extractWindow(json, key: "five_hour") else {
            return .failure(.invalidResponse("missing or invalid five_hour"))
        }
        guard let sevenDayData = extractWindow(json, key: "seven_day") else {
            return .failure(.invalidResponse("missing or invalid seven_day"))
        }

        let fiveHourUtil = fiveHourData.utilization / 100.0
        let sevenDayUtil = sevenDayData.utilization / 100.0
        let status = UsageData.UsageStatus.from(
            utilization: max(fiveHourUtil, sevenDayUtil)
        )

        return .success(
            UsageData.ClaudeUsage(
                fiveHourUtilization: fiveHourUtil,
                fiveHourResetAt: fiveHourData.resetAt,
                sevenDayUtilization: sevenDayUtil,
                sevenDayResetAt: sevenDayData.resetAt,
                status: status
            )
        )
    }

    private struct ExtractedWindow {
        let utilization: Double
        let resetAt: Date
    }

    private static func extractWindow(_ json: [String: Any], key: String) -> ExtractedWindow? {
        guard let window = json[key] as? [String: Any],
              let utilization = extractDouble(from: window, key: "utilization"),
              let dateStr = window["resets_at"] as? String,
              let resetAt = parseISO8601(dateStr) else {
            return nil
        }

        return ExtractedWindow(utilization: utilization, resetAt: resetAt)
    }

    private static func extractDouble(from dict: [String: Any], key: String) -> Double? {
        if let d = dict[key] as? Double {
            return d
        }
        if let i = dict[key] as? Int {
            return Double(i)
        }
        if let s = dict[key] as? String, let d = Double(s) {
            return d
        }
        return nil
    }

    private static func parseISO8601(_ str: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: str) {
            return date
        }

        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: str) {
            return date
        }

        let cleaned = str
            .replacingOccurrences(of: "\\.\\d+", with: "", options: .regularExpression)
            .replacingOccurrences(of: "+00:00", with: "Z")
            .replacingOccurrences(of: "-00:00", with: "Z")
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: cleaned) {
            return date
        }

        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSSZZZZZ"
        if let date = df.date(from: str) {
            return date
        }
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZZZZZ"
        if let date = df.date(from: str) {
            return date
        }
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZZZZZ"
        if let date = df.date(from: str) {
            return date
        }

        return nil
    }
}
