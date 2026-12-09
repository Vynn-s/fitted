import SwiftData
import Foundation

/// Pack-light outfits for a trip: a few pieces mixed and matched across the days.
enum TripPlanner {
    /// One outfit per day (empty if the closet can't make one), for each day's high.
    static func capsule(items: [Item], style: String, highs: [Double?]) -> [[Item]] {
        var days: [[Item]] = []
        var packed: Set<UUID> = []
        for high in highs {
            let options = SuggestionEngine.suggest(items: items, style: style, tempC: high, count: 15)
            let worn = Set(days.map { Set($0.map(\.id)) })
            let yesterdaysTop = days.last?.first { $0.categoryValue == .top }?.id
            // In order: no outfit twice, no top two days running, then the fewest pieces added to the suitcase.
            func cost(_ outfit: [Item]) -> (Int, Int, Int) {
                (worn.contains(Set(outfit.map(\.id))) ? 1 : 0,
                 outfit.contains { $0.id == yesterdaysTop } ? 1 : 0,
                 outfit.count { !packed.contains($0.id) })
            }
            let pick = options.min { cost($0) < cost($1) } ?? []
            days.append(pick)
            packed.formUnion(pick.map(\.id))
        }
        return days
    }

    /// Plans the trip's days (only the unplanned ones with `keepPlanned`) for the weather there.
    @MainActor static func plan(_ trip: Trip, highs: [String: Double], items: [Item], plans: [PlannedDay],
                                context: ModelContext, keepPlanned: Bool = false) {
        let dates = trip.dates.filter {
            !keepPlanned || PlannedDay.current(plans, day: TodaySnapshot.today($0))?.pieces(from: items) == nil
        }
        let outfits = capsule(items: items, style: trip.style, highs: dates.map { highs[TodaySnapshot.today($0)] })
        for (date, outfit) in zip(dates, outfits) where !outfit.isEmpty {
            PlannedDay.set(TodaySnapshot.today(date), itemIDs: outfit.map(\.id), style: trip.style, plans: plans, context: context)
        }
    }
}
