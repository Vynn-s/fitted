import Foundation
import Testing
@testable import Fitted

struct ClosetStatsTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func days(_ n: Int) -> Date { now.addingTimeInterval(Double(-n) * 86400) }

    func item(_ category: ClothingCategory = .top, price: Double? = nil, added: Int = 0, wishlist: Bool = false) -> Item {
        let item = Item(id: UUID(), imageFile: "x", category: category, colorHex: "#000000", isNeutral: true,
                        styles: [], warmth: .mid)
        item.pricePaid = price
        item.wishlist = wishlist
        item.createdAt = days(added)
        return item
    }

    func log(_ items: [Item], daysAgo: Int) -> WearLog {
        let log = WearLog(itemIDs: items.map(\.id))
        log.wornOn = days(daysAgo)
        return log
    }

    @Test func staleUsesLastWearOrAddedDate() {
        let old = item(added: 200), recent = item(added: 200), newbie = item(added: 10), neverOld = item(added: 100)
        let stats = ClosetStats(items: [old, recent, newbie, neverOld],
                                logs: [log([old], daysAgo: 120), log([old], daysAgo: 95), log([recent], daysAgo: 5)], now: now)
        #expect(Set(stats.notWornRecently.map(\.item.id)) == [old.id, neverOld.id])
        #expect(stats.notWornRecently.first?.item.id == neverOld.id) // idle 100 days vs 95
    }

    @Test func exactlyNinetyDaysIsNotStale() {
        let edge = item(added: 90)
        #expect(ClosetStats(items: [edge], logs: [], now: now).notWornRecently.isEmpty)
    }

    @Test func mostAndLeastWorn() {
        let a = item(), b = item(), c = item()
        let stats = ClosetStats(items: [a, b, c], logs: [log([a, b], daysAgo: 1), log([a], daysAgo: 2)], now: now)
        #expect(stats.mostWorn.map(\.item.id) == [a.id, b.id])
        #expect(stats.leastWorn.first?.item.id == c.id)
    }

    @Test func spendSkipsWishlistAndNoPrice() {
        let shirt = item(.top, price: 20), tee = item(.top, price: 30), free = item(.top)
        let wish = item(.shoes, price: 500, wishlist: true)
        let stats = ClosetStats(items: [shirt, tee, free, wish], logs: [], now: now)
        #expect(stats.spendByCategory.count == 1)
        #expect(stats.spendByCategory.first?.total == 50)
        #expect(stats.totalSpend == 50)
    }

    @Test func averageCostPerWear() {
        let a = item(price: 60), b = item(price: 10), unworn = item(price: 99), noPrice = item()
        let logs = [log([a, noPrice], daysAgo: 1), log([a], daysAgo: 2), log([b], daysAgo: 3)]
        let stats = ClosetStats(items: [a, b, unworn, noPrice], logs: logs, now: now)
        #expect(stats.averageCostPerWear == 20) // (60/2 + 10/1) / 2
        #expect(ClosetStats(items: [unworn], logs: [], now: now).averageCostPerWear == nil)
    }
}
