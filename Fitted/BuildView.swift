import SwiftData
import SwiftUI

struct BuildView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }, sort: \Item.createdAt, order: .reverse)
    private var items: [Item]

    @State private var selection: [ClothingCategory: UUID] = [:]
    @State private var picking: ClothingCategory?
    @State private var picked: (id: UUID?, category: ClothingCategory)? // applied once the sheet is gone, so the piece's spring shows
    @State private var saved = false // shows "Saved" over the flat-lay for a moment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var completions = 0 // haptic trigger

    private func selected(_ category: ClothingCategory) -> Item? {
        items.first { $0.id == selection[category] }
    }

    private var chosen: [Item] { ClothingCategory.allCases.compactMap(selected) }
    private var isComplete: Bool { Outfit.isComplete(Set(chosen.map(\.categoryValue))) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    FlatLayView(items: chosen)
                        .frame(height: 230) // short enough that the first rows of pieces show without scrolling
                        .lookPanel()
                        .overlay {
                            if chosen.isEmpty, !saved {
                                Text(items.isEmpty ? "Add clothes in the Closet tab first." : "Tap pieces below to build an outfit.").foregroundStyle(.secondary)
                            }
                        }
                        .overlay(alignment: .bottom) {
                            if saved {
                                Label("Saved to your outfits", systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(.background, in: .capsule)
                                    .padding(.bottom, 16)
                                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                        .listRowInsets(EdgeInsets())
                } footer: {
                    if !isComplete, !saved { Text("Pick shoes plus a top and bottom, or shoes plus a one-piece.") }
                }
                ForEach(ClothingCategory.allCases) { category in
                    let pieces = items.filter { $0.categoryValue == category }
                    if !pieces.isEmpty { tray(category, pieces) }
                }
            }
            .navigationTitle("Build")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear") { selection = [:] }.disabled(chosen.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save", action: save).disabled(!isComplete)
                }
            }
            .sheet(item: $picking, onDismiss: {
                if let picked { choose(picked.id, for: picked.category) }
                picked = nil
            }) { category in
                ItemPicker(category: category, items: items.filter { $0.categoryValue == category },
                           selected: selection[category]) { picked = ($0, category) }
            }
            .haptic(.impact(weight: .light), trigger: selection)
            .haptic(.success, trigger: completions)
        }
    }

    /// One scrolling row of pieces per category. Tap to put a piece on, tap again to take it off.
    private func tray(_ category: ClothingCategory, _ pieces: [Item]) -> some View {
        Section {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(pieces) { item in
                        let on = selection[category] == item.id
                        Button { choose(on ? nil : item.id, for: category) } label: {
                            ItemThumb(item: item)
                                .frame(width: 76)
                                .overlay {
                                    if on { RoundedRectangle(cornerRadius: 12).stroke(.tint, lineWidth: 3) }
                                }
                                .scaleEffect(on && !reduceMotion ? 1.06 : 1)
                                .animation(reduceMotion ? nil : .bouncy(duration: 0.3), value: on)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityHint(on ? "Takes it off the outfit" : "Adds it to the outfit")
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .listRowInsets(EdgeInsets())
        } header: {
            HStack {
                Text(category.title)
                Spacer()
                if pieces.count > 6 {
                    Button("See All") { picking = category }.font(.subheadline).textCase(nil)
                }
            }
        }
    }

    private func choose(_ id: UUID?, for category: ClothingCategory) {
        let wasComplete = isComplete
        defer { if isComplete, !wasComplete { completions += 1 } }
        selection[category] = id
        guard id != nil else { return }
        // A one-piece replaces the top and bottom, and the other way around.
        if category == .onePiece {
            selection[.top] = nil
            selection[.bottom] = nil
        } else if category == .top || category == .bottom {
            selection[.onePiece] = nil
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

private struct ItemPicker: View {
    @Environment(\.dismiss) private var dismiss
    let category: ClothingCategory
    let items: [Item]
    let selected: UUID?
    let onPick: (UUID?) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView("Nothing here yet", systemImage: "tshirt",
                                           description: Text("Add an item in this category from the Closet tab."))
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 12)], spacing: 12) {
                            ForEach(items) { item in
                                Button { pick(item.id) } label: {
                                    ItemThumb(item: item).overlay {
                                        if item.id == selected {
                                            RoundedRectangle(cornerRadius: 12).stroke(.tint, lineWidth: 3)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(item.id == selected ? .isSelected : [])
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle(category.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if selected != nil {
                    ToolbarItem(placement: .confirmationAction) { Button("Remove") { pick(nil) } }
                }
            }
        }
    }

    private func pick(_ id: UUID?) {
        onPick(id)
        dismiss()
    }
}
