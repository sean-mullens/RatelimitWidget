import Foundation
import OSLog
import Shared
import WidgetKit

private let log = Logger(subsystem: "com.seanmullens.ratelimitwidget", category: "Scheduler")

final class UsageRefreshScheduler {
    static let shared = UsageRefreshScheduler()

    private var loopTask: Task<Void, Never>?
    private var consecutiveFailures = 0
    private var currentInterval: TimeInterval = 15
    private var lastReloadTime: Date = .distantPast
    private let reloadThrottleInterval: TimeInterval = 10

    private init() {
        log.notice("UsageRefreshScheduler singleton INITIALIZED")
    }

    func start() {
        log.notice("=== SCHEDULER START ===")
        log.notice("Thread: \(Thread.current) isMain=\(Thread.isMainThread)")

        loopTask = Task { [weak self] in
            log.notice("Loop task started, performing initial fetch")
            await self?.performFetch()

            while !Task.isCancelled {
                let interval = self?.currentInterval ?? 300
                log.notice("Loop: sleeping for \(Int(interval))s")
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))

                guard !Task.isCancelled else { break }
                log.notice("Loop: waking up, performing fetch")
                await self?.performFetch()
                log.notice("Loop: fetch completed")
            }

            log.notice("Loop task cancelled, exiting")
        }

        log.notice("=== SCHEDULER START COMPLETE ===")
    }

    func stop() {
        log.notice("Scheduler stop() called — cancelling loop task")
        loopTask?.cancel()
        loopTask = nil
        log.notice("Usage refresh scheduler stopped")
    }

    private func performFetch() async {
        let now = Date()
        log.notice("=== FETCH CYCLE START at \(now) ===")

        let startTime = CFAbsoluteTimeGetCurrent()

        log.notice("Calling ClaudeUsageService.fetchUsage() and CodexUsageService.fetchUsage() in parallel...")
        async let claudeFetch = ClaudeUsageService.fetchUsage()
        async let codexFetch = CodexUsageService.fetchUsage()

        let (claudeResult, codexResult) = await (claudeFetch, codexFetch)

        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        log.notice("Fetch cycle network calls completed in \(elapsed)s")

        let claudeFailed: Bool
        let codexFailed: Bool

        var usage = UsageData()
        usage.lastUpdated = Date()
        log.notice("Created UsageData with lastUpdated=\(usage.lastUpdated!)")

        switch claudeResult {
        case .success(let claudeUsage):
            usage.claude = claudeUsage
            usage.claudeLastError = nil
            claudeFailed = false
            log.notice("Claude SUCCESS: 5h=\(claudeUsage.fiveHourUtilization) 7d=\(claudeUsage.sevenDayUtilization) status=\(claudeUsage.status.rawValue) reset5h=\(claudeUsage.fiveHourResetAt) reset7d=\(claudeUsage.sevenDayResetAt)")
        case .failure(let error):
            usage.claudeLastError = error.localizedDescription
            usage.errorCount += 1
            claudeFailed = true
            log.error("Claude FAILURE: \(error.localizedDescription) — type=\(type(of: error))")
        case .notAuthenticated:
            usage.claudeLastError = nil
            claudeFailed = false
            log.notice("Claude notAuthenticated — no token in Keychain, skipping")
        }

        switch codexResult {
        case .success(let codexUsage):
            usage.codex = codexUsage
            usage.codexLastError = nil
            codexFailed = false
            log.notice("Codex SUCCESS: remaining=\(String(describing: codexUsage.requestsRemaining)) limit=\(String(describing: codexUsage.requestsLimit)) tokens=\(String(describing: codexUsage.tokensRemaining))")
        case .failure(let error):
            usage.codexLastError = error.localizedDescription
            usage.errorCount += 1
            codexFailed = true
            log.error("Codex FAILURE: \(error.localizedDescription) — type=\(type(of: error))")
        case .notConfigured:
            usage.codexLastError = nil
            codexFailed = false
            log.notice("Codex notConfigured — no auth file found, skipping")
        }

        usage.lastError = [usage.claudeLastError, usage.codexLastError]
            .compactMap { $0 }
            .joined(separator: "; ")

        log.notice("Final usage data: claude=\(usage.claude != nil) codex=\(usage.codex != nil) errorCount=\(usage.errorCount) lastError=\(usage.lastError ?? "nil")")
        log.notice("Calling saveUsage()...")
        saveUsage(usage)
        log.notice("saveUsage() returned")

        log.notice("Calling reloadWidget()...")
        await reloadWidget()
        log.notice("reloadWidget() returned")

        if claudeFailed || codexFailed {
            consecutiveFailures += 1
            let failures = consecutiveFailures
            log.notice("\(failures) consecutive failures — applying backoff")
            applyBackoff()
        } else {
            consecutiveFailures = 0
            currentInterval = 30
            log.notice("Fetch successful — resetting interval to 30s")
        }

        log.notice("=== FETCH CYCLE END (\(elapsed)s total) ===")
    }

    private func saveUsage(_ usage: UsageData) {
        log.notice("saveUsage: AppGroup.identifier=\(AppGroup.identifier)")

        AppGroup.saveUsageData(usage)
        log.notice("saveUsage: written via AppGroup.saveUsageData()")

        if AppGroup.loadUsageData() != nil {
            log.notice("SUCCESS: Usage data saved and verified via UserDefaults App Group")
        } else {
            log.notice("saveUsage: data written — extension may read after reload")
        }
    }

    private func reloadWidget() async {
        let now = Date()
        let sinceLast = now.timeIntervalSince(self.lastReloadTime)
        guard sinceLast >= reloadThrottleInterval else {
            log.notice("reloadTimelines(ofKind:) throttled — last reload was \(Int(sinceLast))s ago")
            return
        }
        self.lastReloadTime = now
        log.notice("Calling WidgetCenter.shared.reloadTimelines(ofKind: \(RateLimitWidgetConstants.kind, privacy: .public))")
        await MainActor.run {
            WidgetCenter.shared.reloadTimelines(ofKind: RateLimitWidgetConstants.kind)
        }
        log.notice("WidgetCenter.shared.reloadTimelines(ofKind:) completed")
    }

    private func applyBackoff() {
        let maxBackoff: TimeInterval = 1800
        let newBackoff = min(currentInterval * 1.5, maxBackoff)
        currentInterval = newBackoff
        log.notice("Applying backoff: new interval=\(Int(newBackoff / 60)) min (\(newBackoff)s)")
    }
}
