import UIKit

/// Item photos live as PNG files on disk; SwiftData stores only the filename.
enum ImageStore {
    static let dir: URL = {
        let d = URL.applicationSupportDirectory.appending(path: "images")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    static func save(_ png: Data, id: UUID) throws -> String {
        let name = "\(id.uuidString).png"
        try png.write(to: dir.appending(path: name), options: .atomic)
        return name
    }

    // shortcut: decodes the full PNG on every call, add a thumbnail cache if the closet grid stutters.
    @MainActor static func load(_ name: String) -> UIImage? {
        _ = Sync.shared.photosDownloaded // views showing photos redraw when sync downloads missing ones
        return UIImage(contentsOfFile: dir.appending(path: name).path(percentEncoded: false))
    }

    static func delete(_ name: String) {
        try? FileManager.default.removeItem(at: dir.appending(path: name))
    }
}
