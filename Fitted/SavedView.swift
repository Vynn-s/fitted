import SwiftData
import SwiftUI

struct SavedView: View {
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil }) private var items: [Item]
    @Query(filter: #Predicate<Outfit> { $0.deletedAt == nil }, sort: \Outfit.savedAt, order: .reverse)
    private var outfits: [Outfit]
    @Query(filter: #Predicate<WearLog> { $0.deletedAt == nil }, sort: \WearLog.wornOn, order: .reverse)
    private var logs: [WearLog]

    @State private var showHistory = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Deleted items drop out of old outfits and history.
    private func pieces(_ ids: [UUID]) -> [Item] { ids.compactMap { id in items.first { $0.id == id } } }

    private func wornToday(_ outfit: Outfit) -> Bool {
        logs.contains { Calendar.current.isDateInToday($0.wornOn) && Set($0.itemIDs) == Set(outfit.itemIDs) }
    }

    var body: some View {
        NavigationStack {
            List {
                if showHistory {
                    ForEach(logs) { log in
                        Section(log.wornOn.formatted(date: .complete, time: .omitted)) {
                            FlatLayView(items: pieces(log.itemIDs))
                                .frame(height: 180)
                                .swipeActions { Button("Delete", role: .destructive) { log.softDelete() } }
                        }
                    }
                } else {
                    ForEach(outfits) { outfit in
                        Section {
                            OutfitCard(outfit: outfit, pieces: pieces(outfit.itemIDs), worn: wornToday(outfit))
                                .swipeActions { Button("Delete", role: .destructive) { delete(outfit) } }
                        }
                    }
                }
            }
            .overlay {
                if showHistory && logs.isEmpty {
                    ContentUnavailableView("Nothing worn yet", systemImage: "calendar",
                                           description: Text("Tap Wearing This in Today or on a saved outfit."))
                } else if !showHistory && outfits.isEmpty {
                    ContentUnavailableView("No saved outfits", systemImage: "bookmark",
                                           description: Text("Make one in the Build tab."))
                }
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth, value: showHistory)
            .navigationTitle("Saved")
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Show", selection: $showHistory) {
                        Text("Outfits").tag(false)
                        Text("History").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
    }

    private func delete(_ outfit: Outfit) {
        if let file = outfit.renderFile { ImageStore.delete(file) }
        outfit.renderFile = nil
        outfit.softDelete()
    }
}
