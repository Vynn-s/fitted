import Foundation
import Testing
@testable import Fitted

private func item(_ category: ClothingCategory, neutral: Bool = true, style: String = "Casual",
                  warmth: Warmth = .mid) -> Item {
    Item(id: UUID(), imageFile: "", category: category, colorHex: "#808080", isNeutral: neutral,
         styles: [style], warmth: warmth)
}

private func suggest(_ items: [Item], tempC: Double? = nil, worn: Set<UUID> = [], locked: [Item] = []) -> [[Item]] {
    SuggestionEngine.suggest(items: items, style: "Casual", tempC: tempC, recentlyWorn: worn, locked: locked)
}

struct SuggestionEngineTests {
    @Test func threeDifferentCompleteOutfitsInTheStyle() {
        let formal = item(.top, style: "Formal")
        let items = [item(.top), item(.top), item(.bottom), item(.bottom), item(.shoes), item(.onePiece), formal]
        let outfits = suggest(items)
        #expect(outfits.count == 3)
        #expect(Set(outfits.map { Set($0.map(\.id)) }).count == 3)
        for outfit in outfits {
            #expect(Outfit.isComplete(Set(outfit.map(\.categoryValue))))
            #expect(!outfit.contains { $0.id == formal.id })
        }
    }

    @Test func atMostOneBoldColor() {
        let items = [item(.top, neutral: false), item(.top), item(.bottom, neutral: false), item(.bottom),
                     item(.shoes, neutral: false), item(.shoes), item(.accessory, neutral: false)]
        for _ in 0..<20 {
            for outfit in suggest(items) { #expect(outfit.count { !$0.isNeutral } <= 1) }
        }
    }

    @Test func skipsRecentlyWornButNotWhenNothingElseIsLeft() {
        let worn = item(.top), fresh = item(.top), onlyShoes = item(.shoes)
        let outfits = suggest([worn, fresh, item(.bottom), onlyShoes], worn: [worn.id, onlyShoes.id])
        #expect(outfits.count == 1)
        #expect(outfits.first?.contains { $0.id == fresh.id } == true)
        #expect(outfits.first?.contains { $0.id == onlyShoes.id } == true)
    }

    @Test func wearHistoryCoversTodayAndTheLastNDays() {
        let now = Date.now
        func log(daysAgo: Int) -> WearLog {
            let log = WearLog(itemIDs: [UUID()])
            log.wornOn = Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)!
            return log
        }
        let logs = [log(daysAgo: 0), log(daysAgo: 3), log(daysAgo: 4)]
        #expect(SuggestionEngine.recentlyWorn(logs, days: 3, now: now) == Set(logs[0].itemIDs + logs[1].itemIDs))
        #expect(SuggestionEngine.recentlyWorn(logs, days: 0, now: now).isEmpty)
    }

    @Test func weatherPicksWarmthAndOuterwear() {
        let light = item(.top, warmth: .light), heavy = item(.top, warmth: .heavy), coat = item(.outerwear)
        let items = [light, heavy, coat, item(.bottom), item(.shoes)]
        let cold = suggest(items, tempC: 5)
        #expect(cold.allSatisfy { Set($0.map(\.id)).isSuperset(of: [heavy.id, coat.id]) } && !cold.isEmpty)
        let hot = suggest(items, tempC: 30)
        #expect(hot.allSatisfy { outfit in outfit.contains { $0.id == light.id } } && !hot.isEmpty)
        #expect(!hot.joined().contains { $0.id == coat.id })
        #expect(!suggest(items).joined().contains { $0.id == coat.id })
    }

    @Test func locksAreKept() {
        let dress = item(.onePiece, neutral: false, style: "Formal")
        let items = [dress, item(.top), item(.bottom), item(.shoes), item(.shoes)]
        let outfits = suggest(items, locked: [dress])
        #expect(outfits.count == 2)
        for outfit in outfits {
            #expect(outfit.contains { $0.id == dress.id })
            #expect(!outfit.contains { $0.categoryValue == .top || $0.categoryValue == .bottom })
        }
    }

    @Test func smallClosets() {
        #expect(suggest([]).isEmpty)
        #expect(suggest([item(.top), item(.bottom)]).isEmpty) // no shoes
        // Two bold pieces are better than no outfit at all.
        #expect(suggest([item(.top, neutral: false), item(.bottom, neutral: false), item(.shoes)]).count == 1)
    }
}
