import SwiftUI
import WidgetKit

/// Saves Today's first look as a picture for the Home Screen widget.
@MainActor
enum WidgetSync {
    private static var last: (TodaySnapshot, [UUID])?

    static func publish(_ pieces: [Item], style: String, weather: String?, worn: Bool) {
        let snapshot = TodaySnapshot(day: TodaySnapshot.today(), style: style, weather: weather,
                                     worn: worn, hasOutfit: !pieces.isEmpty)
        let ids = pieces.map(\.id)
        if let last, last.0 == snapshot, last.1 == ids { return } // nothing changed, skip the redraw
        last = (snapshot, ids)
        if let url = TodaySnapshot.imageURL {
            if pieces.isEmpty {
                try? FileManager.default.removeItem(at: url)
            } else {
                let renderer = ImageRenderer(content: FlatLayView(items: pieces).frame(width: 240, height: 320))
                renderer.scale = 2
                try? renderer.uiImage?.pngData()?.write(to: url, options: .atomic)
            }
        }
        snapshot.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
