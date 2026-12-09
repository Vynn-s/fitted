import Foundation
import Testing
@testable import Fitted

@MainActor
struct PlannedDayTests {
    @Test func newestPlanForTheDayWins() {
        let old = PlannedDay(day: "2026-12-15", itemIDs: [UUID()], style: "Casual")
        old.updatedAt = .distantPast
        let new = PlannedDay(day: "2026-12-15", itemIDs: [UUID()], style: "Work")
        let otherDay = PlannedDay(day: "2026-12-16", itemIDs: [UUID()], style: nil)
        #expect(PlannedDay.current([old, new, otherDay], day: "2026-12-15") === new)
        new.softDelete()
        #expect(PlannedDay.current([old, new, otherDay], day: "2026-12-15") === old)
        #expect(PlannedDay.current([old, new, otherDay], day: "2026-12-17") == nil)
    }

    @Test func planWithADeletedPieceShowsNothing() {
        let top = Item(id: UUID(), imageFile: "a.png", category: .top, colorHex: "000000", isNeutral: true,
                       styles: [], warmth: .mid)
        let shoes = Item(id: UUID(), imageFile: "b.png", category: .shoes, colorHex: "000000", isNeutral: true,
                         styles: [], warmth: .mid)
        let plan = PlannedDay(day: "2026-12-15", itemIDs: [top.id, shoes.id], style: nil)
        #expect(plan.pieces(from: [top, shoes])?.count == 2)
        #expect(plan.pieces(from: [top]) == nil)
    }
}
