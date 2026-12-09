import Foundation
import SwiftData

enum ClothingCategory: String, CaseIterable, Identifiable {
    case top, bottom, onePiece, outerwear, shoes, accessory

    var id: String { rawValue }
    var title: String {
        switch self {
        case .top: "Top"
        case .bottom: "Bottom"
        case .onePiece: "One-piece"
        case .outerwear: "Outerwear"
        case .shoes: "Shoes"
        case .accessory: "Accessory"
        }
    }
}

enum Warmth: String, CaseIterable, Identifiable {
    case light, mid, heavy

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

let defaultStyles = ["Casual", "Smart Casual", "Formal", "Athleisure", "Loungewear", "Streetwear"]

/// Built-in styles plus the user's own.
func allStyles(_ custom: [CustomStyle]) -> [String] {
    // Two phones can each add the same style name; show it once.
    custom.map(\.name).reduce(into: defaultStyles) { if !$0.contains($1) { $0.append($1) } }
}

protocol SoftDeletable: AnyObject {
    var updatedAt: Date { get set }
    var deletedAt: Date? { get set }
    var isDirty: Bool { get set }
}

extension SoftDeletable {
    /// Keeps the row, so the deletion can sync later.
    func softDelete() {
        deletedAt = .now
        updatedAt = .now
        isDirty = true
    }
}

// Every synced record carries id / updatedAt / deletedAt / isDirty so M4 sync needs no migration.
@Model
final class Item: SoftDeletable {
    @Attribute(.unique) var id: UUID
    var imageFile: String
    var category: String // ClothingCategory.rawValue
    var colorHex: String
    var isNeutral: Bool
    var styles: [String]
    var warmth: String // Warmth.rawValue
    var name: String?
    var brand: String?
    var pricePaid: Double?
    var notes: String?
    var wishlist: Bool = false // not bought yet: kept out of Today, Build and cost per wear
    var link: String? // store page, for wishlist items
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var isDirty: Bool

    init(id: UUID, imageFile: String, category: ClothingCategory, colorHex: String, isNeutral: Bool,
         styles: [String], warmth: Warmth) {
        self.id = id
        self.imageFile = imageFile
        self.category = category.rawValue
        self.colorHex = colorHex
        self.isNeutral = isNeutral
        self.styles = styles
        self.warmth = warmth.rawValue
        self.createdAt = .now
        self.updatedAt = .now
        self.isDirty = true
    }

    var categoryValue: ClothingCategory { ClothingCategory(rawValue: category) ?? .top }
    var warmthValue: Warmth { Warmth(rawValue: warmth) ?? .mid }
    var label: String { name ?? "\(ColorInfo.name(colorHex)) \(categoryValue.title)" }

    /// Price paid divided by times worn. Nil without a price or before the first wear.
    static func costPerWear(price: Double?, wears: Int) -> Double? {
        guard let price, wears > 0 else { return nil }
        return price / Double(wears)
    }

    /// Closet sort key, highest first: priced but never worn, then cost per wear, then no price.
    static func costPerWearRank(price: Double?, wears: Int) -> Double {
        guard price != nil else { return -1 }
        return costPerWear(price: price, wears: wears) ?? .infinity
    }

    static func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD"))
    }
}

@Model
final class CustomStyle: SoftDeletable {
    @Attribute(.unique) var id: UUID
    var name: String
    var updatedAt: Date
    var deletedAt: Date?
    var isDirty: Bool

    init(name: String) {
        self.id = UUID()
        self.name = name
        self.updatedAt = .now
        self.isDirty = true
    }
}

@Model
final class Outfit: SoftDeletable {
    @Attribute(.unique) var id: UUID
    var itemIDs: [UUID]
    var style: String?
    var renderFile: String? // AI picture of the outfit worn, in ImageStore
    var savedAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var isDirty: Bool

    init(itemIDs: [UUID]) {
        self.id = UUID()
        self.itemIDs = itemIDs
        self.savedAt = .now
        self.updatedAt = .now
        self.isDirty = true
    }

    /// Shoes plus either a one-piece or a top and bottom.
    static func isComplete(_ categories: Set<ClothingCategory>) -> Bool {
        categories.contains(.shoes) && (categories.contains(.onePiece) || categories.isSuperset(of: [.top, .bottom]))
    }

    #if DEBUG
    static func selfCheck() {
        assert(isComplete([.top, .bottom, .shoes]))
        assert(isComplete([.onePiece, .shoes, .outerwear]))
        assert(!isComplete([.top, .bottom]))
        assert(!isComplete([.top, .shoes, .accessory]))
    }
    #endif
}

@Model
final class WearLog: SoftDeletable {
    @Attribute(.unique) var id: UUID
    var itemIDs: [UUID]
    var wornOn: Date
    var updatedAt: Date
    var deletedAt: Date?
    var isDirty: Bool

    init(itemIDs: [UUID]) {
        self.id = UUID()
        self.itemIDs = itemIDs
        self.wornOn = .now
        self.updatedAt = .now
        self.isDirty = true
    }

    /// Times each item was worn. Deleted logs don't count.
    static func wearCounts(_ logs: [WearLog]) -> [UUID: Int] {
        logs.filter { $0.deletedAt == nil }.flatMap(\.itemIDs).reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }
}

/// The outfit picked ahead for one day. `day` is the local date, e.g. "2026-12-15".
@Model
final class PlannedDay: SoftDeletable {
    @Attribute(.unique) var id: UUID
    var day: String
    var itemIDs: [UUID]
    var style: String?
    var updatedAt: Date
    var deletedAt: Date?
    var isDirty: Bool

    init(day: String, itemIDs: [UUID], style: String?) {
        self.id = UUID()
        self.day = day
        self.itemIDs = itemIDs
        self.style = style
        self.updatedAt = .now
        self.isDirty = true
    }

    /// The plan for `day`. Two phones planning the same day both sync, so the newest one wins.
    static func current(_ plans: [PlannedDay], day: String) -> PlannedDay? {
        plans.filter { $0.day == day && $0.deletedAt == nil }.max { $0.updatedAt < $1.updatedAt }
    }

    /// Plans `day`, replacing its plan if it has one.
    @MainActor static func set(_ day: String, itemIDs: [UUID], style: String?, plans: [PlannedDay], context: ModelContext) {
        if let plan = current(plans, day: day) {
            plan.itemIDs = itemIDs
            plan.style = style
            plan.updatedAt = .now
            plan.isDirty = true
        } else {
            context.insert(PlannedDay(day: day, itemIDs: itemIDs, style: style))
        }
    }

    /// The plan's pieces, or nil if any of them has since been deleted.
    func pieces(from items: [Item]) -> [Item]? {
        let found = itemIDs.compactMap { id in items.first { $0.id == id } }
        return found.count == itemIDs.count && !found.isEmpty ? found : nil
    }
}

/// A trip away. Each of its days is planned as a PlannedDay, so Today and the widget show it on the day.
@Model
final class Trip: SoftDeletable {
    @Attribute(.unique) var id: UUID
    var name: String
    var city: String
    var startDay: String // local "yyyy-MM-dd", like PlannedDay.day
    var endDay: String
    var style: String
    var updatedAt: Date
    var deletedAt: Date?
    var isDirty: Bool

    init(name: String, city: String, start: Date, end: Date, style: String) {
        self.id = UUID()
        self.name = name
        self.city = city
        self.startDay = TodaySnapshot.today(start)
        self.endDay = TodaySnapshot.today(end)
        self.style = style
        self.updatedAt = .now
        self.isDirty = true
    }

    var start: Date { Trip.date(startDay) }
    var end: Date { Trip.date(endDay) }

    /// Every day of the trip, first to last.
    var dates: [Date] { Trip.dates(from: start, to: end) }

    static func dates(from start: Date, to end: Date) -> [Date] {
        let calendar = Calendar.current
        let first = calendar.startOfDay(for: start), last = calendar.startOfDay(for: end)
        guard first <= last else { return [first] }
        return (0...(calendar.dateComponents([.day], from: first, to: last).day ?? 0))
            .compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    static func date(_ day: String) -> Date {
        (try? Date.ISO8601FormatStyle(timeZone: .current).year().month().day().parse(day)) ?? .now
    }
}

/// An outfit photo imported from Photos, tagged by style. Not part of the closet.
@Model
final class Inspiration: SoftDeletable {
    @Attribute(.unique) var id: UUID
    var imageFile: String // JPEG in ImageStore
    var styles: [String]
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var isDirty: Bool

    init(id: UUID, imageFile: String) {
        self.id = id
        self.imageFile = imageFile
        self.styles = []
        self.createdAt = .now
        self.updatedAt = .now
        self.isDirty = true
    }
}
