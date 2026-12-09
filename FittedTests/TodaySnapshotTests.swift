import Foundation
import Testing
@testable import Fitted

struct TodaySnapshotTests {
    /// The widget's day must flip at local midnight, not at midnight in London.
    @Test func dayUsesLocalTime() throws {
        let justAfterMidnight = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 5, hour: 0, minute: 30)))
        let lateEvening = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 5, hour: 23, minute: 30)))
        #expect(TodaySnapshot.today(justAfterMidnight) == "2026-03-05")
        #expect(TodaySnapshot.today(lateEvening) == "2026-03-05")
    }
}
