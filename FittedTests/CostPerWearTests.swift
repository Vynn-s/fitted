import Foundation
import Testing
@testable import Fitted

struct CostPerWearTests {
    @Test func priceDividedByWears() {
        #expect(Item.costPerWear(price: 60, wears: 4) == 15)
        #expect(Item.costPerWear(price: 60, wears: 0) == nil)
        #expect(Item.costPerWear(price: nil, wears: 3) == nil)
    }

    @Test func neverWornSortsFirstAndNoPriceLast() {
        let unworn = Item.costPerWearRank(price: 10, wears: 0)
        let worn = Item.costPerWearRank(price: 100, wears: 2)
        let noPrice = Item.costPerWearRank(price: nil, wears: 9)
        #expect(unworn > worn && worn > noPrice)
    }

    @Test func wearCountsSkipDeletedLogs() {
        let shirt = UUID(), jeans = UUID()
        let gone = WearLog(itemIDs: [shirt])
        gone.softDelete()
        let counts = WearLog.wearCounts([WearLog(itemIDs: [shirt, jeans]), WearLog(itemIDs: [shirt]), gone])
        #expect(counts[shirt] == 2)
        #expect(counts[jeans] == 1)
    }
}
