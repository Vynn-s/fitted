import Foundation

/// What the widget shows: Today's first look, saved by the app into the folder it shares with the widget.
/// The widget never opens the closet itself, it only reads this file and the picture next to it.
struct TodaySnapshot: Codable, Equatable {
    var day: String // local date, so it goes stale at midnight
    var style: String
    var weather: String?
    var worn: Bool
    var hasOutfit: Bool

    static let group = "group.com.vynn.fitted"
    static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) }
    static var imageURL: URL? { folder?.appending(path: "today.png") }
    private static var fileURL: URL? { folder?.appending(path: "today.json") }

    static func today(_ date: Date = .now) -> String {
        Date.ISO8601FormatStyle(timeZone: .current).year().month().day().format(date)
    }

    static func load() -> TodaySnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(TodaySnapshot.self, from: data)
    }

    func save() {
        guard let url = Self.fileURL, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
