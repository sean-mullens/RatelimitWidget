import XCTest
@testable import Shared

final class UsageDataTests: XCTestCase {
    func testUsageStatusThresholds() {
        XCTAssertEqual(UsageData.UsageStatus.from(utilization: 0.0), .active)
        XCTAssertEqual(UsageData.UsageStatus.from(utilization: 0.69), .active)
        XCTAssertEqual(UsageData.UsageStatus.from(utilization: 0.7), .warning)
        XCTAssertEqual(UsageData.UsageStatus.from(utilization: 0.89), .warning)
        XCTAssertEqual(UsageData.UsageStatus.from(utilization: 0.9), .rateLimited)
        XCTAssertEqual(UsageData.UsageStatus.from(utilization: 1.0), .rateLimited)
    }

    func testStaleness() {
        XCTAssertTrue(UsageData().isStale)

        let fresh = UsageData(lastUpdated: Date().addingTimeInterval(-60))
        XCTAssertFalse(fresh.isStale)

        let stale = UsageData(lastUpdated: Date().addingTimeInterval(-1_801))
        XCTAssertTrue(stale.isStale)
    }

    func testMinutesSinceUpdate() {
        XCTAssertEqual(UsageData().minutesSinceUpdate, 0)

        let usage = UsageData(lastUpdated: Date().addingTimeInterval(-125))
        XCTAssertEqual(usage.minutesSinceUpdate, 2)
    }

    func testCountdownFormatting() {
        XCTAssertEqual(formatCountdown(-10), "0m")
        XCTAssertEqual(formatCountdown(0), "0m")
        XCTAssertEqual(formatCountdown(59), "0m")
        XCTAssertEqual(formatCountdown(60), "1m")
        XCTAssertEqual(formatCountdown(3_900), "1h 5m")
    }
}
