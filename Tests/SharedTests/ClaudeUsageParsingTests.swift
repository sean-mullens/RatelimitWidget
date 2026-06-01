import XCTest
@testable import Shared

final class ClaudeUsageParsingTests: XCTestCase {
    func testParsesValidUsageResponse() throws {
        let result = ClaudeUsageParser.parse([
            "five_hour": [
                "utilization": 42.5,
                "resets_at": "2026-06-02T12:34:56.000Z",
            ],
            "seven_day": [
                "utilization": 71,
                "resets_at": "2026-06-07T12:34:56Z",
            ],
        ])

        let usage = try result.get()
        XCTAssertEqual(usage.fiveHourUtilization, 0.425, accuracy: 0.0001)
        XCTAssertEqual(usage.sevenDayUtilization, 0.71, accuracy: 0.0001)
        XCTAssertEqual(usage.status, .warning)
    }

    func testFailsWhenWindowIsMissing() {
        let result = ClaudeUsageParser.parse([
            "five_hour": [
                "utilization": 42,
                "resets_at": "2026-06-02T12:34:56Z",
            ],
        ])

        XCTAssertThrowsError(try result.get())
    }

    func testParsesUtilizationRepresentations() throws {
        let result = ClaudeUsageParser.parse([
            "five_hour": [
                "utilization": "90",
                "resets_at": "2026-06-02T12:34:56.123456+00:00",
            ],
            "seven_day": [
                "utilization": 12,
                "resets_at": "2026-06-07T12:34:56+00:00",
            ],
        ])

        let usage = try result.get()
        XCTAssertEqual(usage.fiveHourUtilization, 0.9, accuracy: 0.0001)
        XCTAssertEqual(usage.sevenDayUtilization, 0.12, accuracy: 0.0001)
        XCTAssertEqual(usage.status, .rateLimited)
    }
}
