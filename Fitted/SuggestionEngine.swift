import Foundation

/// Rule-based outfit suggestions: style, weather, recent wear and color. No UI, no storage.
enum SuggestionEngine {
    static let warmFrom = 24.0 // °C and up: no heavy pieces
    static let coldBelow = 15.0 // °C: no light pieces, add outerwear

    static func recentlyWorn(_ logs: [WearLog], days: Int, now: Date = .now) -> Set<UUID> {
        guard days > 0 else { return [] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        return Set(logs.filter {
            (calendar.dateComponents([.day], from: calendar.startOfDay(for: $0.wornOn), to: today).day ?? 0) <= days
        }.flatMap(\.itemIDs))
    }

    /// Closet items that could share an outfit with this piece: another slot, a shared style,
    /// and at most one bold color between the two.
    static func goesWith(category: ClothingCategory, isNeutral: Bool, styles: some Collection<String>,
                         closet: [Item]) -> Int {
        closet.count { other in
            let pair: Set = [category, other.categoryValue]
            return pair.count == 2 && pair != [.onePiece, .top] && pair != [.onePiece, .bottom]
                && (isNeutral || other.isNeutral) && other.styles.contains(where: styles.contains)
        }
    }

    /// Up to `count` different complete outfits. Empty when the closet can't make one in this style.
    /// Locked items are always used. The other rules give way rather than return nothing.
    static func suggest(items: [Item], style: String, tempC: Double?, recentlyWorn: Set<UUID> = [],
                        locked: [Item] = [], count: Int = 3) -> [[Item]] {
        func narrow(_ list: [Item], _ keep: (Item) -> Bool) -> [Item] {
            let kept = list.filter(keep)
            return kept.isEmpty ? list : kept
        }
        func pool(_ category: ClothingCategory) -> [Item] {
            if let lock = locked.first(where: { $0.categoryValue == category }) { return [lock] }
            var list = items.filter { $0.categoryValue == category && $0.styles.contains(style) }
            if let tempC, category != .shoes, category != .accessory {
                if tempC >= warmFrom { list = narrow(list) { $0.warmthValue != .heavy } }
                if tempC < coldBelow { list = narrow(list) { $0.warmthValue != .light } }
            }
            return narrow(list) { !recentlyWorn.contains($0.id) }
        }

        let lockedCategories = Set(locked.map(\.categoryValue))
        var bases: [[[Item]]] = []
        if !lockedCategories.contains(.onePiece) { bases.append([pool(.top), pool(.bottom)]) }
        if lockedCategories.isDisjoint(with: [.top, .bottom]) { bases.append([pool(.onePiece)]) }
        bases.removeAll { $0.contains(where: \.isEmpty) }

        let shoes = pool(.shoes)
        let needsOuterwear = lockedCategories.contains(.outerwear) || tempC.map { $0 < coldBelow } == true
        let outerwear = needsOuterwear ? pool(.outerwear) : []
        let accessories = pool(.accessory)
        guard !bases.isEmpty, !shoes.isEmpty else { return [] }

        func bold(_ outfit: [Item]) -> Int { outfit.count { !$0.isNeutral } }

        // shortcut: random sampling instead of listing every combination, fine for a few hundred items.
        var candidates: [Set<UUID>: [Item]] = [:]
        for _ in 0..<300 {
            var outfit = bases.randomElement()!.map { $0.randomElement()! }
            outfit.append(shoes.randomElement()!)
            if let coat = outerwear.randomElement() { outfit.append(coat) }
            let fitting = accessories.filter { lockedCategories.contains(.accessory) || bold(outfit + [$0]) <= 1 }
            if let accessory = fitting.randomElement() { outfit.append(accessory) }
            candidates[Set(outfit.map(\.id))] = outfit
        }

        let oneBold = candidates.values.filter { bold($0) <= 1 }
        var left = (oneBold.isEmpty ? Array(candidates.values) : oneBold).shuffled()
        var picked: [[Item]] = []
        var used: Set<UUID> = []
        while picked.count < count, !left.isEmpty {
            // Prefer the outfit that repeats the fewest pieces already on screen.
            let next = left.indices.min { a, b in
                left[a].count { used.contains($0.id) } < left[b].count { used.contains($0.id) }
            }!
            let outfit = left.remove(at: next)
            used.formUnion(outfit.map(\.id))
            picked.append(outfit)
        }
        return picked
    }
}
