import SwiftData
import SwiftUI

struct BuildView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }) private var items: [Item]

    @State private var selection: [ClothingCategory: UUID] = [:]
    @State private var saved = false // shows "Saved" over the flat-lay for a moment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var chosen: [Item] { OutfitBuilder.pieces(selection, from: items) }

    var body: some View {
        NavigationStack {
            List {
                OutfitBuilder(selection: $selection, saved: saved)
            }
            .navigationTitle("Build")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear") { selection = [:] }.disabled(chosen.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save", action: save).disabled(!Outfit.isComplete(Set(chosen.map(\.categoryValue))))
                }
            }
        }
    }

    private func save() {
        context.insert(Outfit(itemIDs: chosen.map(\.id)))
        Sound.done()
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth) {
            selection = [:]
            saved = true
        }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.easeOut(duration: 0.3)) { saved = false }
        }
    }
}
