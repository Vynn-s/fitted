import SwiftData
import SwiftUI

struct BuildView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }, sort: \Item.createdAt, order: .reverse)
    private var items: [Item]

    @State private var selection: [ClothingCategory: UUID] = [:]
    @State private var picking: ClothingCategory?
    @State private var picked: (id: UUID?, category: ClothingCategory)? // applied once the sheet is gone, so the piece's spring shows
    @State private var saved = false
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
                        .frame(height: 300)
                        .lookPanel()
                        .overlay {
                            if chosen.isEmpty { Text("Your outfit shows up here.").foregroundStyle(.secondary) }
                        }
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    ForEach(ClothingCategory.allCases) { category in
                        Button { picking = category } label: {
                            LabeledContent {
                                Text(selected(category)?.label ?? "None")
                                    .contentTransition(.opacity)
                            } label: {
                                Text(category.title).foregroundStyle(Color.primary)
                            }
                        }
                    }
                } footer: {
                    if !isComplete { Text("Pick shoes plus a top and bottom, or shoes plus a one-piece.") }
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
            .alert("Outfit saved", isPresented: $saved) {
                Button("OK") {}
            } message: {
                Text("You'll find it in the Saved tab.")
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
        selection = [:]
        saved = true
        Sound.done()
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
