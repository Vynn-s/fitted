import Foundation
import Testing
@testable import Fitted

struct AIPickerTests {
    private let candidates: [[Item]] = (0..<5).map { _ in
        [Item(id: UUID(), imageFile: "", category: .top, colorHex: "#000000", isNeutral: true, styles: [], warmth: .mid)]
    }

    @Test func keepsTheModelsOrderAndReasons() {
        let picked = AIPicker.chosen([(3, "a"), (1, "b"), (5, "c")], from: candidates, count: 3)
        #expect(picked.map { $0.outfit[0].id } == [candidates[2][0].id, candidates[0][0].id, candidates[4][0].id])
        #expect(picked.map(\.reason) == ["a", "b", "c"])
    }

    @Test func dropsMadeUpAndRepeatedNumbersThenTopsUp() {
        let picked = AIPicker.chosen([(0, "x"), (9, "x"), (2, "ok"), (2, "again")], from: candidates, count: 3)
        #expect(picked.count == 3)
        #expect(picked[0].outfit[0].id == candidates[1][0].id && picked[0].reason == "ok")
        #expect(picked[1].outfit[0].id == candidates[0][0].id && picked[1].reason.isEmpty)
        #expect(Set(picked.map { $0.outfit[0].id }).count == 3)
    }

    @Test func fewerCandidatesThanAsked() {
        #expect(AIPicker.chosen([], from: Array(candidates.prefix(2)), count: 3).count == 2)
    }
}
