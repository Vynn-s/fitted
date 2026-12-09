import Foundation
import Supabase
import SwiftData

// The publishable key is meant to ship in apps: row-level security (supabase/schema.sql) protects the data.
let supabase = SupabaseClient(
    supabaseURL: URL(string: "https://hqglszhvpjmaxkhneyba.supabase.co")!,
    supabaseKey: "sb_publishable_1OiUmVlpVg0LM-1JFVTRQA_Kgv8z93i",
    options: .init(auth: .init(emitLocalSessionAsInitialSession: true))
)
/// Where the sign-in email's link sends you. Must be listed in Supabase → Authentication → URL Configuration.
let signInRedirect = URL(string: "fitted://login-callback")!

/// Backup and sync with Supabase. SwiftData stays the source of truth; signed out, this does nothing.
@MainActor @Observable
final class Sync {
    static let shared = Sync()
    private(set) var isRunning = false
    private(set) var photosDownloaded = 0
    var lastError: String?

    private let defaults = UserDefaults.standard
    /// Server time of the newest row pulled so far.
    private var cursor: Date {
        get { Date(timeIntervalSince1970: defaults.double(forKey: "syncCursor")) }
        set { defaults.set(newValue.timeIntervalSince1970, forKey: "syncCursor") }
    }

    func run(_ context: ModelContext) async {
        guard !isRunning, let user = supabase.auth.currentUser else { return }
        // This phone's closet belongs to whoever synced it first, so friends' data never mixes.
        let owner = defaults.string(forKey: "syncUserID")
        guard owner == nil || owner == user.id.uuidString else {
            lastError = "This phone's closet is linked to another account. Sign out, then sign in with that account."
            return
        }
        isRunning = true
        defer { isRunning = false }
        do {
            let folder = user.id.uuidString.lowercased()
            try await push(context, folder: folder)
            try await pull(context, folder: folder)
            if context.hasChanges { try context.save() } // an empty save would trigger another sync
            defaults.set(user.id.uuidString, forKey: "syncUserID")
            defaults.set(Date.now.timeIntervalSince1970, forKey: "lastSync")
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: Push

    private func push(_ context: ModelContext, folder: String) async throws {
        let items = try context.fetch(FetchDescriptor<Item>(predicate: #Predicate { $0.isDirty }))
        let outfits = try context.fetch(FetchDescriptor<Outfit>(predicate: #Predicate { $0.isDirty }))
        let logs = try context.fetch(FetchDescriptor<WearLog>(predicate: #Predicate { $0.isDirty }))
        let styles = try context.fetch(FetchDescriptor<CustomStyle>(predicate: #Predicate { $0.isDirty }))
        let inspirations = try context.fetch(FetchDescriptor<Inspiration>(predicate: #Predicate { $0.isDirty }))
        let plans = try context.fetch(FetchDescriptor<PlannedDay>(predicate: #Predicate { $0.isDirty }))
        let trips = try context.fetch(FetchDescriptor<Trip>(predicate: #Predicate { $0.isDirty }))

        // Photos first, so a row never points at a photo the server doesn't have.
        for item in items where item.deletedAt == nil { try await upload(item.imageFile, folder: folder) }
        for outfit in outfits where outfit.deletedAt == nil {
            if let file = outfit.renderFile { try await upload(file, folder: folder) }
        }
        for photo in inspirations where photo.deletedAt == nil { try await upload(photo.imageFile, folder: folder) }

        try await upsert("items", items, ItemRow.init)
        try await upsert("outfits", outfits, OutfitRow.init)
        try await upsert("wear_logs", logs, WearLogRow.init)
        try await upsert("custom_styles", styles, StyleRow.init)
        try await upsert("inspirations", inspirations, InspirationRow.init)
        try await upsert("planned_days", plans, PlanRow.init) // late: before its table exists, only plans fail
        try await upsert("trips", trips, TripRow.init) // last, for the same reason

        // shortcut: the old photo of an edited item stays in storage; add cleanup if storage nears the 1 GB limit.
        let gone = (items.filter { $0.deletedAt != nil }.map(\.imageFile)
            + inspirations.filter { $0.deletedAt != nil }.map(\.imageFile)).map { "\(folder)/\($0)" }
        if !gone.isEmpty { _ = try? await supabase.storage.from("images").remove(paths: gone) }
    }

    private func upsert<M: SoftDeletable, Row: Encodable & Sendable>(
        _ table: String, _ models: [M], _ row: (M) -> Row
    ) async throws {
        guard !models.isEmpty else { return }
        let stamps = models.map(\.updatedAt)
        try await supabase.from(table).upsert(models.map(row), returning: .minimal).execute()
        // Something edited during the upload stays dirty for the next sync.
        for (model, stamp) in zip(models, stamps) where model.updatedAt == stamp { model.isDirty = false }
    }

    private func upload(_ file: String, folder: String) async throws {
        let url = ImageStore.dir.appending(path: file)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        do {
            // A changed photo always gets a new filename, so an existing file is already up to date.
            try await supabase.storage.from("images")
                .upload("\(folder)/\(file)", fileURL: url,
                        options: FileOptions(contentType: file.hasSuffix(".jpg") ? "image/jpeg" : "image/png"))
        } catch let error as StorageError where error.statusCode == "409" || error.error == "Duplicate" {
        }
    }

    // MARK: Pull

    private func pull(_ context: ModelContext, folder: String) async throws {
        // Overlap a minute so a row saved while the last pull ran isn't missed; re-applying is harmless.
        let since = cursor.addingTimeInterval(-60)
        var newest = cursor

        let items: [ItemRow] = try await fetch("items", since: since)
        for row in items {
            let local = try context.fetch(FetchDescriptor<Item>(predicate: #Predicate { $0.id == row.id })).first
            guard Sync.remoteWins(row.updatedAt, over: local?.updatedAt) else { continue }
            let item = local ?? {
                let new = Item(id: row.id, imageFile: row.imageFile, category: .top, colorHex: "", isNeutral: true,
                               styles: [], warmth: .mid)
                context.insert(new)
                return new
            }()
            if local != nil, item.imageFile != row.imageFile { ImageStore.delete(item.imageFile) }
            row.apply(to: item)
            if item.deletedAt != nil { ImageStore.delete(item.imageFile) }
        }

        let outfits: [OutfitRow] = try await fetch("outfits", since: since)
        for row in outfits {
            let local = try context.fetch(FetchDescriptor<Outfit>(predicate: #Predicate { $0.id == row.id })).first
            guard Sync.remoteWins(row.updatedAt, over: local?.updatedAt) else { continue }
            let outfit = local ?? { let new = Outfit(itemIDs: []); new.id = row.id; context.insert(new); return new }()
            if let old = outfit.renderFile, old != row.renderFile { ImageStore.delete(old) }
            row.apply(to: outfit)
            if outfit.deletedAt != nil, let file = outfit.renderFile { ImageStore.delete(file) }
        }

        let logs: [WearLogRow] = try await fetch("wear_logs", since: since)
        for row in logs {
            let local = try context.fetch(FetchDescriptor<WearLog>(predicate: #Predicate { $0.id == row.id })).first
            guard Sync.remoteWins(row.updatedAt, over: local?.updatedAt) else { continue }
            let log = local ?? { let new = WearLog(itemIDs: []); new.id = row.id; context.insert(new); return new }()
            row.apply(to: log)
        }

        let styles: [StyleRow] = try await fetch("custom_styles", since: since)
        for row in styles {
            let local = try context.fetch(FetchDescriptor<CustomStyle>(predicate: #Predicate { $0.id == row.id })).first
            guard Sync.remoteWins(row.updatedAt, over: local?.updatedAt) else { continue }
            let style = local ?? { let new = CustomStyle(name: row.name); new.id = row.id; context.insert(new); return new }()
            row.apply(to: style)
        }

        let inspirations: [InspirationRow] = try await fetch("inspirations", since: since)
        for row in inspirations {
            let local = try context.fetch(FetchDescriptor<Inspiration>(predicate: #Predicate { $0.id == row.id })).first
            guard Sync.remoteWins(row.updatedAt, over: local?.updatedAt) else { continue }
            let photo = local ?? {
                let new = Inspiration(id: row.id, imageFile: row.imageFile)
                context.insert(new)
                return new
            }()
            row.apply(to: photo)
            if photo.deletedAt != nil { ImageStore.delete(photo.imageFile) }
        }

        let plans: [PlanRow] = try await fetch("planned_days", since: since)
        for row in plans {
            let local = try context.fetch(FetchDescriptor<PlannedDay>(predicate: #Predicate { $0.id == row.id })).first
            guard Sync.remoteWins(row.updatedAt, over: local?.updatedAt) else { continue }
            let plan = local ?? {
                let new = PlannedDay(day: row.day, itemIDs: [], style: nil)
                new.id = row.id
                context.insert(new)
                return new
            }()
            row.apply(to: plan)
        }

        let trips: [TripRow] = try await fetch("trips", since: since)
        for row in trips {
            let local = try context.fetch(FetchDescriptor<Trip>(predicate: #Predicate { $0.id == row.id })).first
            guard Sync.remoteWins(row.updatedAt, over: local?.updatedAt) else { continue }
            let trip = local ?? {
                let new = Trip(name: row.name, city: row.city, start: .now, end: .now, style: row.style)
                new.id = row.id
                context.insert(new)
                return new
            }()
            row.apply(to: trip)
        }

        for date in items.map(\.syncedAt) + outfits.map(\.syncedAt) + logs.map(\.syncedAt) + styles.map(\.syncedAt)
            + inspirations.map(\.syncedAt) + plans.map(\.syncedAt) + trips.map(\.syncedAt) {
            newest = max(newest, date)
        }
        if context.hasChanges { try context.save() }
        cursor = newest
        await downloadMissingPhotos(context, folder: folder)
    }

    // shortcut: Supabase returns at most 1000 rows per request; page this if a table ever passes 1000 changes between syncs.
    private func fetch<Row: Decodable & Sendable>(_ table: String, since: Date) async throws -> [Row] {
        try await supabase.from(table).select().gt("synced_at", value: since).order("synced_at").execute().value
    }

    /// Photos missing on this phone, e.g. after a reinstall. A failed download is retried next sync.
    private func downloadMissingPhotos(_ context: ModelContext, folder: String) async {
        let items = (try? context.fetch(FetchDescriptor<Item>(predicate: #Predicate { $0.deletedAt == nil }))) ?? []
        let outfits = (try? context.fetch(FetchDescriptor<Outfit>(predicate: #Predicate { $0.deletedAt == nil }))) ?? []
        let photos = (try? context.fetch(FetchDescriptor<Inspiration>(predicate: #Predicate { $0.deletedAt == nil }))) ?? []
        let files = items.map(\.imageFile) + outfits.compactMap(\.renderFile) + photos.map(\.imageFile)
        for file in files {
            let url = ImageStore.dir.appending(path: file)
            guard !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
                  let data = try? await supabase.storage.from("images").download(path: "\(folder)/\(file)")
            else { continue }
            if (try? data.write(to: url, options: .atomic)) != nil { photosDownloaded += 1 }
        }
    }

    /// Newest change wins; a row this phone doesn't have yet always wins.
    nonisolated static func remoteWins(_ remote: Date, over local: Date?) -> Bool {
        local.map { remote > $0 } ?? true
    }
}

// MARK: Rows as stored in Supabase

struct ItemRow: Codable, Sendable {
    var id: UUID
    var imageFile: String
    var category: String
    var colorHex: String
    var isNeutral: Bool
    var styles: [String]
    var warmth: String
    var name: String?
    var brand: String?
    var pricePaid: Double?
    var notes: String?
    var wishlist: Bool? // missing until supabase/m7_wishlist.sql has run
    var link: String?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var syncedAt: Date = .distantPast // set by the server

    enum CodingKeys: String, CodingKey {
        case id, category, styles, warmth, name, brand, notes, wishlist, link
        case imageFile = "image_file", colorHex = "color_hex", isNeutral = "is_neutral", pricePaid = "price_paid"
        case createdAt = "created_at", updatedAt = "updated_at", deletedAt = "deleted_at", syncedAt = "synced_at"
    }

    init(_ m: Item) {
        id = m.id; imageFile = m.imageFile; category = m.category; colorHex = m.colorHex; isNeutral = m.isNeutral
        styles = m.styles; warmth = m.warmth; name = m.name; brand = m.brand; pricePaid = m.pricePaid; notes = m.notes
        wishlist = m.wishlist; link = m.link
        createdAt = m.createdAt; updatedAt = m.updatedAt; deletedAt = m.deletedAt
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(imageFile, forKey: .imageFile)
        try c.encode(category, forKey: .category); try c.encode(colorHex, forKey: .colorHex)
        try c.encode(isNeutral, forKey: .isNeutral); try c.encode(styles, forKey: .styles)
        try c.encode(warmth, forKey: .warmth); try c.encode(name, forKey: .name); try c.encode(brand, forKey: .brand)
        try c.encode(pricePaid, forKey: .pricePaid); try c.encode(notes, forKey: .notes)
        try c.encode(wishlist, forKey: .wishlist); try c.encode(link, forKey: .link)
        try c.encode(createdAt, forKey: .createdAt); try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(deletedAt, forKey: .deletedAt) // explicit null, so an undelete clears it on the server
    }

    func apply(to m: Item) {
        m.imageFile = imageFile; m.category = category; m.colorHex = colorHex; m.isNeutral = isNeutral
        m.styles = styles; m.warmth = warmth; m.name = name; m.brand = brand; m.pricePaid = pricePaid; m.notes = notes
        m.wishlist = wishlist ?? false; m.link = link
        m.createdAt = createdAt; m.updatedAt = updatedAt; m.deletedAt = deletedAt; m.isDirty = false
    }
}

struct OutfitRow: Codable, Sendable {
    var id: UUID
    var itemIDs: [UUID]
    var style: String?
    var renderFile: String?
    var savedAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var syncedAt: Date = .distantPast

    enum CodingKeys: String, CodingKey {
        case id, style
        case itemIDs = "item_ids", renderFile = "render_file", savedAt = "saved_at"
        case updatedAt = "updated_at", deletedAt = "deleted_at", syncedAt = "synced_at"
    }

    init(_ m: Outfit) {
        id = m.id; itemIDs = m.itemIDs; style = m.style; renderFile = m.renderFile; savedAt = m.savedAt
        updatedAt = m.updatedAt; deletedAt = m.deletedAt
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(itemIDs, forKey: .itemIDs); try c.encode(style, forKey: .style)
        try c.encode(renderFile, forKey: .renderFile); try c.encode(savedAt, forKey: .savedAt)
        try c.encode(updatedAt, forKey: .updatedAt); try c.encode(deletedAt, forKey: .deletedAt)
    }

    func apply(to m: Outfit) {
        m.itemIDs = itemIDs; m.style = style; m.renderFile = renderFile; m.savedAt = savedAt
        m.updatedAt = updatedAt; m.deletedAt = deletedAt; m.isDirty = false
    }
}

struct WearLogRow: Codable, Sendable {
    var id: UUID
    var itemIDs: [UUID]
    var wornOn: Date
    var updatedAt: Date
    var deletedAt: Date?
    var syncedAt: Date = .distantPast

    enum CodingKeys: String, CodingKey {
        case id
        case itemIDs = "item_ids", wornOn = "worn_on", updatedAt = "updated_at", deletedAt = "deleted_at"
        case syncedAt = "synced_at"
    }

    init(_ m: WearLog) {
        id = m.id; itemIDs = m.itemIDs; wornOn = m.wornOn; updatedAt = m.updatedAt; deletedAt = m.deletedAt
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(itemIDs, forKey: .itemIDs); try c.encode(wornOn, forKey: .wornOn)
        try c.encode(updatedAt, forKey: .updatedAt); try c.encode(deletedAt, forKey: .deletedAt)
    }

    func apply(to m: WearLog) {
        m.itemIDs = itemIDs; m.wornOn = wornOn; m.updatedAt = updatedAt; m.deletedAt = deletedAt; m.isDirty = false
    }
}

struct StyleRow: Codable, Sendable {
    var id: UUID
    var name: String
    var updatedAt: Date
    var deletedAt: Date?
    var syncedAt: Date = .distantPast

    enum CodingKeys: String, CodingKey {
        case id, name
        case updatedAt = "updated_at", deletedAt = "deleted_at", syncedAt = "synced_at"
    }

    init(_ m: CustomStyle) { id = m.id; name = m.name; updatedAt = m.updatedAt; deletedAt = m.deletedAt }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name)
        try c.encode(updatedAt, forKey: .updatedAt); try c.encode(deletedAt, forKey: .deletedAt)
    }

    func apply(to m: CustomStyle) { m.name = name; m.updatedAt = updatedAt; m.deletedAt = deletedAt; m.isDirty = false }
}

struct InspirationRow: Codable, Sendable {
    var id: UUID
    var imageFile: String
    var styles: [String]
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var syncedAt: Date = .distantPast

    enum CodingKeys: String, CodingKey {
        case id, styles
        case imageFile = "image_file", createdAt = "created_at", updatedAt = "updated_at"
        case deletedAt = "deleted_at", syncedAt = "synced_at"
    }

    init(_ m: Inspiration) {
        id = m.id; imageFile = m.imageFile; styles = m.styles
        createdAt = m.createdAt; updatedAt = m.updatedAt; deletedAt = m.deletedAt
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(imageFile, forKey: .imageFile); try c.encode(styles, forKey: .styles)
        try c.encode(createdAt, forKey: .createdAt); try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(deletedAt, forKey: .deletedAt)
    }

    func apply(to m: Inspiration) {
        m.imageFile = imageFile; m.styles = styles; m.createdAt = createdAt
        m.updatedAt = updatedAt; m.deletedAt = deletedAt; m.isDirty = false
    }
}

struct PlanRow: Codable, Sendable {
    var id: UUID
    var day: String
    var itemIDs: [UUID]
    var style: String?
    var updatedAt: Date
    var deletedAt: Date?
    var syncedAt: Date = .distantPast

    enum CodingKeys: String, CodingKey {
        case id, day, style
        case itemIDs = "item_ids", updatedAt = "updated_at", deletedAt = "deleted_at", syncedAt = "synced_at"
    }

    init(_ m: PlannedDay) {
        id = m.id; day = m.day; itemIDs = m.itemIDs; style = m.style; updatedAt = m.updatedAt; deletedAt = m.deletedAt
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(day, forKey: .day); try c.encode(itemIDs, forKey: .itemIDs)
        try c.encode(style, forKey: .style); try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(deletedAt, forKey: .deletedAt)
    }

    func apply(to m: PlannedDay) {
        m.day = day; m.itemIDs = itemIDs; m.style = style
        m.updatedAt = updatedAt; m.deletedAt = deletedAt; m.isDirty = false
    }
}

struct TripRow: Codable, Sendable {
    var id: UUID
    var name: String
    var city: String
    var startDay: String
    var endDay: String
    var style: String
    var updatedAt: Date
    var deletedAt: Date?
    var syncedAt: Date = .distantPast

    enum CodingKeys: String, CodingKey {
        case id, name, city, style
        case startDay = "start_day", endDay = "end_day"
        case updatedAt = "updated_at", deletedAt = "deleted_at", syncedAt = "synced_at"
    }

    init(_ m: Trip) {
        id = m.id; name = m.name; city = m.city; startDay = m.startDay; endDay = m.endDay; style = m.style
        updatedAt = m.updatedAt; deletedAt = m.deletedAt
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name); try c.encode(city, forKey: .city)
        try c.encode(startDay, forKey: .startDay); try c.encode(endDay, forKey: .endDay)
        try c.encode(style, forKey: .style); try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(deletedAt, forKey: .deletedAt)
    }

    func apply(to m: Trip) {
        m.name = name; m.city = city; m.startDay = startDay; m.endDay = endDay; m.style = style
        m.updatedAt = updatedAt; m.deletedAt = deletedAt; m.isDirty = false
    }
}
