import UIKit

/// Photos live as files on disk (PNG cut-outs, JPEG inspiration photos); SwiftData stores only the filename.
enum ImageStore {
    static let dir: URL = {
        let d = URL.applicationSupportDirectory.appending(path: "images")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    static func save(_ data: Data, id: UUID, ext: String = "png") throws -> String {
        let name = "\(id.uuidString).\(ext)"
        try data.write(to: dir.appending(path: name), options: .atomic)
        return name
    }

    /// Upright JPEG, longest side at most `maxSide`, to keep full photos small in storage.
    static func jpeg(_ data: Data, maxSide: CGFloat = 1200) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let s = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * s).rounded(), height: (image.size.height * s).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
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
