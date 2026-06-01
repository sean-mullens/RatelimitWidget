import Foundation

public struct UsageData: Codable {
    public var claude: ClaudeUsage?
    public var codex: CodexUsage?
    public var lastUpdated: Date?
    public var lastError: String?
    public var errorCount: Int = 0
    public var claudeLastError: String?
    public var codexLastError: String?

    public struct ClaudeUsage: Codable {
        public var fiveHourUtilization: Double
        public var fiveHourResetAt: Date
        public var sevenDayUtilization: Double
        public var sevenDayResetAt: Date
        public var status: UsageStatus

        public init(fiveHourUtilization: Double, fiveHourResetAt: Date, sevenDayUtilization: Double, sevenDayResetAt: Date, status: UsageStatus) {
            self.fiveHourUtilization = fiveHourUtilization
            self.fiveHourResetAt = fiveHourResetAt
            self.sevenDayUtilization = sevenDayUtilization
            self.sevenDayResetAt = sevenDayResetAt
            self.status = status
        }

        public var timeUntilReset: TimeInterval {
            min(
                fiveHourResetAt.timeIntervalSince(Date()),
                sevenDayResetAt.timeIntervalSince(Date())
            ).clampedToZero
        }

        public var resetCountdownString: String {
            formatCountdown(timeUntilReset)
        }
    }

    public struct CodexUsage: Codable {
        public var requestsRemaining: Int?
        public var requestsLimit: Int?
        public var tokensRemaining: Int?
        public var tokensLimit: Int?
        public var resetDate: Date?
        public var fiveHourUtilization: Double?
        public var weeklyUtilization: Double?
        public var planType: String?
        public var isRateLimited: Bool?

        public init(requestsRemaining: Int? = nil, requestsLimit: Int? = nil, tokensRemaining: Int? = nil, tokensLimit: Int? = nil, resetDate: Date? = nil, fiveHourUtilization: Double? = nil, weeklyUtilization: Double? = nil, planType: String? = nil, isRateLimited: Bool? = nil) {
            self.requestsRemaining = requestsRemaining
            self.requestsLimit = requestsLimit
            self.tokensRemaining = tokensRemaining
            self.tokensLimit = tokensLimit
            self.resetDate = resetDate
            self.fiveHourUtilization = fiveHourUtilization
            self.weeklyUtilization = weeklyUtilization
            self.planType = planType
            self.isRateLimited = isRateLimited
        }

        public var timeUntilReset: TimeInterval? {
            guard let resetDate else { return nil }
            return resetDate.timeIntervalSince(Date()).clampedToZero
        }

        public var resetCountdownString: String? {
            guard let timeUntilReset else { return nil }
            return formatCountdown(timeUntilReset)
        }
    }

    public enum UsageStatus: String, Codable {
        case active
        case warning
        case rateLimited
        case unknown

        public static func from(utilization: Double) -> UsageStatus {
            if utilization >= 0.9 { return .rateLimited }
            if utilization >= 0.7 { return .warning }
            return .active
        }
    }

    public init(claude: ClaudeUsage? = nil, codex: CodexUsage? = nil, lastUpdated: Date? = nil, lastError: String? = nil, errorCount: Int = 0, claudeLastError: String? = nil, codexLastError: String? = nil) {
        self.claude = claude
        self.codex = codex
        self.lastUpdated = lastUpdated
        self.lastError = lastError
        self.errorCount = errorCount
        self.claudeLastError = claudeLastError
        self.codexLastError = codexLastError
    }

    public var hasAnyData: Bool {
        claude != nil || codex != nil
    }

    public var isStale: Bool {
        guard let lastUpdated else { return true }
        return Date().timeIntervalSince(lastUpdated) > 1800
    }

    public var minutesSinceUpdate: Int {
        guard let lastUpdated else { return 0 }
        return Int(Date().timeIntervalSince(lastUpdated) / 60)
    }
}

private extension TimeInterval {
    var clampedToZero: TimeInterval { max(self, 0) }
}

func formatCountdown(_ interval: TimeInterval) -> String {
    let totalSeconds = Int(interval)
    let hours = totalSeconds / 3600
    let minutes = (totalSeconds % 3600) / 60
    if hours > 0 {
        return "\(hours)h \(minutes)m"
    } else {
        return "\(minutes)m"
    }
}
