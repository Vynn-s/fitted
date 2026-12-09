import SwiftData
import SwiftUI

struct ClosetView: View {
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil }, sort: \Item.createdAt, order: .reverse)
    private var items: [Item]
    @Query(filter: #Predicate<CustomStyle> { $0.deletedAt == nil }, sort: \CustomStyle.name)
    private var customStyles: [CustomStyle]
    @Query(filter: #Predicate<WearLog> { $0.deletedAt == nil }) private var logs: [WearLog]

    @State private var sortByCost = false
    @State private var category: ClothingCategory?
    @State private var style: String?
    @State private var color: String?
    @State private var adding = false
    @State private var editing: Item?

    private var filtered: [Item] {
        let list = items.filter {
            (category == nil || $0.category == category?.rawValue)
                && (style == nil || $0.styles.contains(style ?? ""))
                && (color == nil || ColorInfo.name($0.colorHex) == color)
        }
        guard sortByCost else { return list }
        let wears = WearLog.wearCounts(logs)
        return list.sorted {
            Item.costPerWearRank(price: $0.pricePaid, wears: wears[$0.id] ?? 0)
                > Item.costPerWearRank(price: $1.pricePaid, wears: wears[$1.id] ?? 0)
        }
    }

    /// Shown under each photo while sorting by cost per wear.
    private func costCaption(_ item: Item, _ wears: [UUID: Int]) -> String {
        guard item.pricePaid != nil else { return "No price" }
        return Item.costPerWear(price: item.pricePaid, wears: wears[item.id] ?? 0).map { "\(Item.money($0))/wear" }
            ?? "Not worn yet"
    }

    private var isFiltering: Bool { category != nil || style != nil || color != nil }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView("Your closet is empty", systemImage: "tshirt",
                                           description: Text("Tap + to photograph your first item."))
                } else if filtered.isEmpty {
                    ContentUnavailableView {
                        Label("No matches", systemImage: "line.3.horizontal.decrease.circle")
                    } actions: {
                        Button("Clear Filters", action: clearFilters)
                    }
                } else {
                    let wears = WearLog.wearCounts(logs)
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 12)], spacing: 12) {
                            ForEach(filtered) { item in
                                Button { editing = item } label: {
                                    VStack(spacing: 4) {
                                        ItemThumb(item: item)
                                        if sortByCost {
                                            Text(costCaption(item, wears))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Closet")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { filterMenu }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add Item", systemImage: "plus") { adding = true }
                }
            }
            .sheet(isPresented: $adding) { AddItemView() }
            .sheet(item: $editing) { item in
                NavigationStack { ItemEditor(item: item) }
            }
        }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Category", selection: $category) {
                Text("All Categories").tag(ClothingCategory?.none)
                ForEach(ClothingCategory.allCases) { Text($0.title).tag(Optional($0)) }
            }
            .pickerStyle(.menu)
            Picker("Style", selection: $style) {
                Text("All Styles").tag(String?.none)
                ForEach(defaultStyles + customStyles.map(\.name).filter { !defaultStyles.contains($0) }, id: \.self) {
                    Text($0).tag(Optional($0))
                }
            }
            .pickerStyle(.menu)
            Picker("Color", selection: $color) {
                Text("All Colors").tag(String?.none)
                ForEach(ColorInfo.names, id: \.self) { Text($0).tag(Optional($0)) }
            }
            .pickerStyle(.menu)
            Toggle("Sort by Cost per Wear", systemImage: "dollarsign.circle", isOn: $sortByCost)
            if isFiltering { Button("Clear Filters", role: .destructive, action: clearFilters) }
        } label: {
            Label("Filter", systemImage: isFiltering ? "line.3.horizontal.decrease.circle.fill"
                                                     : "line.3.horizontal.decrease.circle")
        }
    }

    private func clearFilters() {
        category = nil
        style = nil
        color = nil
    }
}

struct ItemThumb: View {
    let item: Item

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground))
            if let image = ImageStore.load(item.imageFile) {
                Image(uiImage: image).resizable().scaledToFit().padding(8)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(item.label)
    }
}
