import Foundation

/// Something shared to Fitted from another app, waiting in the shared folder until Fitted opens.
struct SharedItem: Codable, Identifiable, Equatable {
    enum Destination: String, Codable, CaseIterable, Identifiable {
        case closet, wishlist, inspo
        var id: String { rawValue }
        var title: String {
            switch self {
            case .closet: "Closet"
            case .wishlist: "Wishlist"
            case .inspo: "Inspo"
            }
        }
    }

    var id = UUID()
    var destination: Destination
    var link: String?
    var hasImage: Bool
    var sharedAt = Date.now
}

/// The share extension writes here; the app reads and clears it.
enum ShareInbox {
    static var folder: URL? { TodaySnapshot.folder?.appending(path: "inbox") }

    static func add(_ item: SharedItem, image: Data?) throws {
        guard let folder else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let image { try image.write(to: folder.appending(path: "\(item.id).image"), options: .atomic) }
        // The JSON goes last, so the app never sees an item whose picture isn't written yet.
        try JSONEncoder().encode(item).write(to: folder.appending(path: "\(item.id).json"), options: .atomic)
    }

    /// Oldest first.
    static func pending() -> [SharedItem] {
        guard let folder,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return [] }
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(SharedItem.self, from: Data(contentsOf: $0)) }
            .sorted { $0.sharedAt < $1.sharedAt }
    }

    static func image(for item: SharedItem) -> Data? {
        guard item.hasImage, let folder else { return nil }
        return try? Data(contentsOf: folder.appending(path: "\(item.id).image"))
    }

    static func remove(_ item: SharedItem) {
        guard let folder else { return }
        for ext in ["json", "image"] { try? FileManager.default.removeItem(at: folder.appending(path: "\(item.id).\(ext)")) }
    }
}
