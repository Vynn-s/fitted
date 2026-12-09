import Foundation
import Testing
@testable import Fitted

private func item(_ category: ClothingCategory) -> Item {
    Item(id: UUID(), imageFile: "", category: category, colorHex: "#808080", isNeutral: true,
         styles: ["Casual"], warmth: .mid)
}

struct TripTests {
    @Test func fiveDaysPackLightWithoutRepeatingAnOutfit() {
        let items = (0..<5).map { _ in item(.top) } + (0..<4).map { _ in item(.bottom) } + (0..<3).map { _ in item(.shoes) }
        for _ in 0..<20 {
            let days = TripPlanner.capsule(items: items, style: "Casual", highs: Array(repeating: 20, count: 5))
            #expect(days.allSatisfy { Outfit.isComplete(Set($0.map(\.categoryValue))) })
            #expect(Set(days.map { Set($0.map(\.id)) }).count == 5)
            // Fresh every day would need up to 15 pieces; packing light reuses most of them.
            #expect(Set(days.flatMap { $0.map(\.id) }).count <= 9)
        }
    }

    @Test func aDayTheClosetCantDressStaysEmpty() {
        let days = TripPlanner.capsule(items: [item(.top), item(.bottom)], style: "Casual", highs: [nil, nil])
        #expect(days == [[], []])
    }

    @Test func tripDaysRunFirstToLast() {
        let start = Trip.date("2026-12-30")
        let trip = Trip(name: "Tokyo", city: "Tokyo", start: start,
                        end: Calendar.current.date(byAdding: .day, value: 4, to: start)!, style: "Casual")
        #expect(trip.dates.map { TodaySnapshot.today($0) } == ["2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02", "2027-01-03"])
    }

    @Test func forecastCoversTheNextSixteenDaysOnly() {
        let now = Date.now
        #expect(Weather.forecastReaches(Calendar.current.date(byAdding: .day, value: 15, to: now)!, now: now))
        #expect(!Weather.forecastReaches(Calendar.current.date(byAdding: .day, value: 16, to: now)!, now: now))
    }
}
