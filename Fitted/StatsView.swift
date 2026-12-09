import Charts
import SwiftData
import SwiftUI

struct StatsView: View {
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }) private var items: [Item]
    @Query(filter: #Predicate<WearLog> { $0.deletedAt == nil }) private var logs: [WearLog]
    @State private var editing: Item?

    var body: some View {
        Group {
            if items.isEmpty {
                ContentUnavailableView("Nothing to count yet", systemImage: "chart.bar",
                                       description: Text("Add a few pieces to your closet and stats will show up here."))
            } else if logs.isEmpty {
                ContentUnavailableView("No wears logged yet", systemImage: "chart.bar",
                                       description: Text("Tap Wearing This on Today and your most and least worn pieces will show up here."))
            } else {
                list(ClosetStats(items: items, logs: logs))
            }
        }
        .navigationTitle("Stats")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { item in NavigationStack { ItemEditor(item: item) } }
    }

    private func list(_ stats: ClosetStats) -> some View {
        List {
            Section("Most worn") { rows(stats.mostWorn) { "Worn \($0.wears)×" } }
            Section("Least worn") { rows(stats.leastWorn) { $0.wears == 0 ? "Never worn" : "Worn \($0.wears)×" } }
            Section("Not worn in 3+ months") {
                if stats.notWornRecently.isEmpty {
                    Text("You've worn everything lately.").foregroundStyle(.secondary)
                }
                rows(stats.notWornRecently) { row in
                    row.lastWorn.map { "Last worn \($0.formatted(.relative(presentation: .named)))" } ?? "Never worn"
                }
            }
            if !stats.spendByCategory.isEmpty {
                Section("Spend by category") {
                    Chart(stats.spendByCategory) { spend in
                        BarMark(x: .value("Category", spend.category.title), y: .value("Spent", spend.total))
                            .foregroundStyle(.tint)
                            .accessibilityLabel(spend.category.title)
                            .accessibilityValue(Item.money(spend.total))
                    }
                    .chartYAxis { AxisMarks(format: .currency(code: Locale.current.currency?.identifier ?? "USD")) }
                    .frame(height: 200)
                    .padding(.vertical, 8)
                    LabeledContent("Total spent", value: Item.money(stats.totalSpend))
                    if let average = stats.averageCostPerWear {
                        LabeledContent("Average cost per wear", value: Item.money(average))
                    }
                }
            }
        }
    }

    private func rows(_ rows: [ClosetStats.Row], detail: @escaping (ClosetStats.Row) -> String) -> some View {
        ForEach(rows) { row in
            Button { editing = row.item } label: {
                HStack(spacing: 12) {
                    ItemThumb(item: row.item).frame(width: 44, height: 44)
                    VStack(alignment: .leading) {
                        Text(row.item.label).foregroundStyle(.primary)
                        Text(detail(row)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }
}
