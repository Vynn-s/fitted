import Foundation

/// Numbers for the Stats screen. Wishlist and deleted items are ignored; `now` is a parameter so tests can fix the date.
struct ClosetStats {
    struct Row: Identifiable {
        let item: Item
        let wears: Int
        let lastWorn: Date?
        var id: UUID { item.id }
    }

    struct Spend: Identifiable {
        let category: ClothingCategory
        let total: Double
        var id: String { category.id }
    }

    static let staleDays = 90

    let rows: [Row]
    private let cutoff: Date

    init(items: [Item], logs: [WearLog], now: Date = .now) {
        let live = logs.filter { $0.deletedAt == nil }
        let counts = WearLog.wearCounts(live)
        var last: [UUID: Date] = [:]
        for log in live { for id in log.itemIDs { last[id] = max(last[id] ?? .distantPast, log.wornOn) } }
        rows = items.filter { $0.deletedAt == nil && !$0.wishlist }
            .map { Row(item: $0, wears: counts[$0.id] ?? 0, lastWorn: last[$0.id]) }
        cutoff = Calendar.current.date(byAdding: .day, value: -Self.staleDays, to: now) ?? now
    }

    var mostWorn: [Row] {
        Array(rows.filter { $0.wears > 0 }.sorted { $0.wears > $1.wears }.prefix(5))
    }

    /// Never worn first, then fewest wears; oldest piece first on ties.
    var leastWorn: [Row] {
        Array(rows.sorted { ($0.wears, $0.item.createdAt) < ($1.wears, $1.item.createdAt) }.prefix(5))
    }

    /// Last worn over 90 days ago, or never worn and added over 90 days ago. Longest idle first.
    var notWornRecently: [Row] {
        rows.filter { ($0.lastWorn ?? $0.item.createdAt) < cutoff }
            .sorted { ($0.lastWorn ?? $0.item.createdAt) < ($1.lastWorn ?? $1.item.createdAt) }
    }

    var spendByCategory: [Spend] {
        ClothingCategory.allCases.compactMap { category in
            let prices = rows.filter { $0.item.category == category.rawValue }.compactMap(\.item.pricePaid)
            return prices.isEmpty ? nil : Spend(category: category, total: prices.reduce(0, +))
        }
    }

    var totalSpend: Double { spendByCategory.reduce(0) { $0 + $1.total } }

    /// Mean of price / wears over items with a price and at least one wear.
    var averageCostPerWear: Double? {
        let costs = rows.compactMap { Item.costPerWear(price: $0.item.pricePaid, wears: $0.wears) }
        return costs.isEmpty ? nil : costs.reduce(0, +) / Double(costs.count)
    }
}
