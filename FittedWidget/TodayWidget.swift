import SwiftUI
import WidgetKit

@main
struct FittedWidgets: WidgetBundle {
    var body: some Widget { TodayWidget() }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Today", provider: Provider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(Color(.systemGray6), for: .widget)
                .widgetURL(URL(string: "fitted://today"))
        }
        .configurationDisplayName("Today's Outfit")
        .description("The first look from Fitted's Today tab.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: TodaySnapshot?
    let image: UIImage?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: nil, image: nil) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(current()) }

    /// The app reloads the widget when Today changes; at midnight it switches to "open Fitted".
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
        completion(Timeline(entries: [current(), Entry(date: midnight, snapshot: nil, image: nil)], policy: .never))
    }

    private func current() -> Entry {
        guard let snapshot = TodaySnapshot.load(), snapshot.day == TodaySnapshot.today() else {
            return Entry(date: .now, snapshot: nil, image: nil)
        }
        let image = TodaySnapshot.imageURL.flatMap { UIImage(contentsOfFile: $0.path(percentEncoded: false)) }
        return Entry(date: .now, snapshot: snapshot, image: image)
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry

    var body: some View {
        if let snapshot = entry.snapshot, snapshot.hasOutfit, let image = entry.image {
            if family == .systemMedium {
                HStack(spacing: 12) {
                    Image(uiImage: image).resizable().scaledToFit()
                    VStack(alignment: .leading, spacing: 4) {
                        Text(snapshot.style).font(.title2.bold()).lineLimit(2).minimumScaleFactor(0.8)
                        if let weather = snapshot.weather {
                            Text(weather).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        status(snapshot)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 4) {
                    Image(uiImage: image).resizable().scaledToFit()
                    Text(snapshot.style).font(.caption.weight(.semibold)).lineLimit(1)
                }
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "tshirt").font(.title2).foregroundStyle(.secondary)
                Text(entry.snapshot == nil ? "Open Fitted for today's outfit" : "Add clothes in Fitted to get outfits")
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
        }
    }

    @ViewBuilder
    private func status(_ snapshot: TodaySnapshot) -> some View {
        if snapshot.worn {
            Label("Worn today", systemImage: "checkmark").font(.caption.weight(.semibold))
        } else {
            Text("Look 1").font(.caption).foregroundStyle(.secondary)
        }
    }
}
