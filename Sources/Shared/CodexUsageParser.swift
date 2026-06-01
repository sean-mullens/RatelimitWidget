import Foundation

public enum CodexUsageParseError: LocalizedError, Equatable {
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid Codex usage response"
        }
    }
}

public enum CodexUsageParser {
    public static func parse(_ data: Data) -> Result<UsageData.CodexUsage, CodexUsageParseError> {
        do {
            let wham = try JSONDecoder().decode(WhamUsageResponse.self, from: data)
            let primaryUtil = Double(wham.rateLimit.primaryWindow.usedPercent) / 100.0
            let secondaryUtil = Double(wham.rateLimit.secondaryWindow.usedPercent) / 100.0
            let primaryReset = Date(timeIntervalSince1970: TimeInterval(wham.rateLimit.primaryWindow.resetAt))

            return .success(
                UsageData.CodexUsage(
                    resetDate: primaryReset,
                    fiveHourUtilization: primaryUtil,
                    weeklyUtilization: secondaryUtil,
                    planType: wham.planType,
                    isRateLimited: wham.rateLimit.limitReached
                )
            )
        } catch {
            return .failure(.invalidResponse)
        }
    }
}

private struct WhamUsageResponse: Decodable {
    let planType: String
    let rateLimit: RateLimit
    let credits: Credits

    struct RateLimit: Decodable {
        let allowed: Bool
        let limitReached: Bool
        let primaryWindow: Window
        let secondaryWindow: Window

        enum CodingKeys: String, CodingKey {
            case allowed
            case limitReached = "limit_reached"
            case primaryWindow = "primary_window"
            case secondaryWindow = "secondary_window"
        }
    }

    struct Window: Decodable {
        let usedPercent: Int
        let limitWindowSeconds: Int
        let resetAfterSeconds: Int
        let resetAt: Int

        enum CodingKeys: String, CodingKey {
            case usedPercent = "used_percent"
            case limitWindowSeconds = "limit_window_seconds"
            case resetAfterSeconds = "reset_after_seconds"
            case resetAt = "reset_at"
        }
    }

    struct Credits: Decodable {
        let hasCredits: Bool
        let unlimited: Bool
        let balance: String

        enum CodingKeys: String, CodingKey {
            case hasCredits = "has_credits"
            case unlimited
            case balance
        }
    }

    enum CodingKeys: String, CodingKey {
        case planType = "plan_type"
        case rateLimit = "rate_limit"
        case credits
    }
}
