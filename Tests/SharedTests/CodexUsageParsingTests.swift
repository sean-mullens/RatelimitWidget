import XCTest
@testable import Shared

final class CodexUsageParsingTests: XCTestCase {
    func testParsesValidWhamResponse() throws {
        let data = whamJSON(
            primaryUsedPercent: 33,
            secondaryUsedPercent: 81,
            resetAt: 1_780_000_000,
            limitReached: false
        )

        let usage = try CodexUsageParser.parse(data).get()
        XCTAssertEqual(try XCTUnwrap(usage.fiveHourUtilization), 0.33, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(usage.weeklyUtilization), 0.81, accuracy: 0.0001)
        XCTAssertEqual(usage.planType, "plus")
        XCTAssertEqual(usage.isRateLimited, false)
        XCTAssertEqual(usage.resetDate, Date(timeIntervalSince1970: 1_780_000_000))
    }

    func testParsesLimitReached() throws {
        let data = whamJSON(
            primaryUsedPercent: 100,
            secondaryUsedPercent: 60,
            resetAt: 1_780_000_000,
            limitReached: true
        )

        let usage = try CodexUsageParser.parse(data).get()
        XCTAssertEqual(usage.isRateLimited, true)
        XCTAssertEqual(try XCTUnwrap(usage.fiveHourUtilization), 1.0, accuracy: 0.0001)
    }

    func testFailsOnMalformedPayload() {
        let data = Data(#"{"plan_type":"plus"}"#.utf8)
        XCTAssertThrowsError(try CodexUsageParser.parse(data).get())
    }

    private func whamJSON(
        primaryUsedPercent: Int,
        secondaryUsedPercent: Int,
        resetAt: Int,
        limitReached: Bool
    ) -> Data {
        Data(
            """
            {
              "plan_type": "plus",
              "rate_limit": {
                "allowed": true,
                "limit_reached": \(limitReached),
                "primary_window": {
                  "used_percent": \(primaryUsedPercent),
                  "limit_window_seconds": 18000,
                  "reset_after_seconds": 3600,
                  "reset_at": \(resetAt)
                },
                "secondary_window": {
                  "used_percent": \(secondaryUsedPercent),
                  "limit_window_seconds": 604800,
                  "reset_after_seconds": 86400,
                  "reset_at": \(resetAt + 3600)
                }
              },
              "credits": {
                "has_credits": true,
                "unlimited": false,
                "balance": "0"
              }
            }
            """.utf8
        )
    }
}
