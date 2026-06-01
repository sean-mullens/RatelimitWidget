import Foundation
import OSLog

private let log = Logger(subsystem: "com.seanmullens.ratelimitwidget", category: "AppGroup")

public enum AppGroup {
    public static let identifier = "WK4Z5XA447.group.com.seanmullens.ratelimitwidget"

    public static func saveUsageData(_ usage: UsageData) {
        guard let defaults = UserDefaults(suiteName: identifier) else {
            log.error("saveUsageData: UserDefaults(suiteName:) returned nil")
            return
        }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(usage)
            defaults.set(data, forKey: "usageData")
            defaults.synchronize()
            log.notice("saveUsageData: wrote \(data.count) bytes")
        } catch {
            log.error("saveUsageData: encode failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    public static func loadUsageData() -> UsageData? {
        guard let defaults = UserDefaults(suiteName: identifier) else {
            log.error("loadUsageData: UserDefaults(suiteName:) returned nil")
            return nil
        }
        defaults.synchronize()
        guard let data = defaults.data(forKey: "usageData") else {
            log.notice("loadUsageData: no data for key 'usageData'")
            return nil
        }
        do {
            let usage = try JSONDecoder().decode(UsageData.self, from: data)
            log.notice("loadUsageData: read \(data.count) bytes")
            return usage
        } catch {
            log.error("loadUsageData: decode failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
