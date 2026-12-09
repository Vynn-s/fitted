import SwiftData
import SwiftUI

struct ClosetView: View {
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil }, sort: \Item.createdAt, order: .reverse)
    private var items: [Item]
    @Query(filter: #Predicate<CustomStyle> { $0.deletedAt == nil }, sort: \CustomStyle.name)
    private var customStyles: [CustomStyle]
    @Query(filter: #Predicate<WearLog> { $0.deletedAt == nil }) private var logs: [WearLog]

    @AppStorage("wishlistBudget") private var budget = 0.0 // 0 = no budget
    @State private var showWishlist = false
    @State private var sortByCost = false
    @State private var category: ClothingCategory?
    @State private var style: String?
    @State private var color: String?
    @State private var adding = false
    @State private var editing: Item?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var before: [UUID: Bool] = [:] // id → wishlist, when a sheet opened
    @State private var fresh: UUID? // just added or bought: highlighted for a moment
    @State private var arrivals = 0 // haptic trigger

    /// Closet or wishlist, whichever the switch shows.
    private var shown: [Item] { items.filter { $0.wishlist == showWishlist } }

    private func overBudget(_ item: Item) -> Bool {
        showWishlist && budget > 0 && (item.pricePaid ?? 0) > budget
    }

    private var filtered: [Item] {
        let list = shown.filter {
            !overBudget($0)
                && (category == nil || $0.category == category?.rawValue)
                && (style == nil || $0.styles.contains(style ?? ""))
                && (color == nil || ColorInfo.name($0.colorHex) == color)
        }
        guard sortByCost, !showWishlist else { return list }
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

    private func wishlistCaption(_ item: Item, _ closet: [Item]) -> String {
        let goes = SuggestionEngine.goesWith(category: item.categoryValue, isNeutral: item.isNeutral,
                                             styles: item.styles, closet: closet)
        return [item.pricePaid.map(Item.money), "Goes with \(goes)"].compactMap(\.self).joined(separator: " · ")
    }

    private var budgetField: Binding<Double?> {
        Binding(get: { budget > 0 ? budget : nil }, set: { budget = max($0 ?? 0, 0) })
    }

    private var isFiltering: Bool { category != nil || style != nil || color != nil }

    var body: some View {
        NavigationStack {
            Group {
                if shown.isEmpty, showWishlist {
                    ContentUnavailableView("Your wishlist is empty", systemImage: "bag",
                                           description: Text("Tap + to paste a store link or add a screenshot."))
                } else if shown.isEmpty {
                    ContentUnavailableView("Your closet is empty", systemImage: "tshirt",
                                           description: Text("Tap + to photograph your first item."))
                } else if filtered.isEmpty, !isFiltering {
                    ContentUnavailableView("Everything is over budget", systemImage: "bag",
                                           description: Text("Raise the budget above to see more."))
                } else if filtered.isEmpty {
                    ContentUnavailableView {
                        Label("No matches", systemImage: "line.3.horizontal.decrease.circle")
                    } actions: {
                        Button("Clear Filters", action: clearFilters)
                    }
                } else {
                    let wears = WearLog.wearCounts(logs)
                    let closet = items.filter { !$0.wishlist }
                    ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 12)], spacing: 12) {
                            ForEach(filtered) { item in
                                Button { snapshot(); editing = item } label: {
                                    VStack(spacing: 4) {
                                        ItemThumb(item: item)
                                            .overlay {
                                                if fresh == item.id {
                                                    RoundedRectangle(cornerRadius: 12).stroke(.tint, lineWidth: 3)
                                                        .transition(.opacity)
                                                }
                                            }
                                            .scaleEffect(fresh == item.id && !reduceMotion ? 1.05 : 1)
                                        if showWishlist {
                                            Text(wishlistCaption(item, closet))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        } else if sortByCost {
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
                        .animation(reduceMotion ? nil : .smooth, value: filtered.map(\.id))
                    }
                    .onChange(of: fresh) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                    }
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                VStack(spacing: 8) {
                    Picker("Show", selection: $showWishlist) {
                        Text("Closet").tag(false)
                        Text("Wishlist").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if showWishlist {
                        let hidden = shown.count(where: overBudget)
                        HStack {
                            TextField("Budget (optional)", value: budgetField,
                                      format: .currency(code: Locale.current.currency?.identifier ?? "USD"))
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                            if hidden > 0 {
                                Text("\(hidden) over budget hidden")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
                .background(.bar)
            }
            .navigationTitle(showWishlist ? "Wishlist" : "Closet")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { filterMenu }
                if !showWishlist {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink(destination: StatsView()) { Label("Stats", systemImage: "chart.bar") }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(showWishlist ? "Add to Wishlist" : "Add Item", systemImage: "plus") {
                        snapshot()
                        adding = true
                    }
                }
            }
            .sheet(isPresented: $adding, onDismiss: showArrival) { AddItemView(wishlist: showWishlist) }
            .sheet(item: $editing, onDismiss: showArrival) { item in
                NavigationStack { ItemEditor(item: item) }
            }
            .haptic(.success, trigger: arrivals)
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
            if !showWishlist {
                Toggle("Sort by Cost per Wear", systemImage: "dollarsign.circle", isOn: $sortByCost)
            }
            if isFiltering { Button("Clear Filters", role: .destructive, action: clearFilters) }
        } label: {
            Label("Filter", systemImage: isFiltering ? "line.3.horizontal.decrease.circle.fill"
                                                     : "line.3.horizontal.decrease.circle")
        }
    }

    private func snapshot() {
        before = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.wishlist) })
    }

    /// After a sheet closes, a new item (or one just bought from the wishlist) is shown and highlighted.
    /// Runs on dismiss rather than on save, so the highlight isn't hidden behind the closing sheet.
    private func showArrival() {
        guard let item = items.first(where: { before[$0.id] != $0.wishlist }) else { return }
        let bought = before[item.id] == true
        if bought { Sound.done() }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .bouncy) {
            showWishlist = item.wishlist
            fresh = item.id
        }
        arrivals += 1
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(.easeOut(duration: 0.4)) { if fresh == item.id { fresh = nil } }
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
            RoundedRectangle(cornerRadius: 12).fill(Color(.lookPanel)) // stands out from list rows in dark mode too
            if let image = ImageStore.load(item.imageFile) {
                Image(uiImage: image).resizable().scaledToFit().padding(8)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(item.label)
    }
}
