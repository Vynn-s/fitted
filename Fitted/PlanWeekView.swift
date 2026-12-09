import SwiftData
import SwiftUI

/// The next 7 days, each with its planned outfit (if any). Opened from Today.
struct PlanWeekView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }) private var items: [Item]
    @Query(filter: #Predicate<PlannedDay> { $0.deletedAt == nil }) private var plans: [PlannedDay]
    @AppStorage("city") private var city = ""
    @State private var highs: [String: Double] = [:]

    private var days: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: .now) }
    }

    var body: some View {
        NavigationStack {
            List(days, id: \.self) { date in
                let day = TodaySnapshot.today(date)
                let pieces = PlannedDay.current(plans, day: day)?.pieces(from: items)
                NavigationLink {
                    DayPlanner(date: date, high: highs[day])
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(PlanWeekView.title(date)).font(.headline)
                            Text(detail(pieces: pieces, high: highs[day]))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let pieces {
                            FlatLayView(items: pieces)
                                .frame(width: 56, height: 72)
                                .padding(4)
                                .background(Color(.lookPanel), in: .rect(cornerRadius: 12))
                        }
                    }
                    .frame(minHeight: 60)
                }
            }
            .navigationTitle("Plan the Week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task { highs = await Weather.weekHighs(city: city) }
        }
    }

    private func detail(pieces: [Item]?, high: Double?) -> String {
        [pieces == nil ? "Not planned" : "Planned", high.map(PlanWeekView.temperature)]
            .compactMap(\.self).joined(separator: " · ")
    }

    static func title(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.wide).month().day())
    }

    static func temperature(_ celsius: Double) -> String {
        "up to " + Measurement(value: celsius, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, usage: .weather))
    }
}

/// Pick one outfit for a day: suggestions for that day's weather, or built by hand.
struct DayPlanner: View {
    let date: Date
    let high: Double?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }) private var items: [Item]
    @Query(filter: #Predicate<PlannedDay> { $0.deletedAt == nil }) private var plans: [PlannedDay]
    @Query(filter: #Predicate<WearLog> { $0.deletedAt == nil }) private var logs: [WearLog]
    @Query(filter: #Predicate<CustomStyle> { $0.deletedAt == nil }, sort: \CustomStyle.name)
    private var customStyles: [CustomStyle]
    @AppStorage("todayStyle") private var todayStyle = "Casual"
    @AppStorage("noRepeatDays") private var noRepeatDays = 3

    @State private var style = ""
    @State private var pieces: [Item] = []
    @State private var shuffles = 0
    @State private var planned = 0 // haptic trigger
    @State private var building = false
    @State private var selection: [ClothingCategory: UUID] = [:]

    private var day: String { TodaySnapshot.today(date) }
    private var plan: PlannedDay? { PlannedDay.current(plans, day: day) }

    var body: some View {
        List {
            Section {
                Picker("Mode", selection: $building) {
                    Text("Suggest").tag(false)
                    Text("Build").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            Section {
                if !building {
                    Picker("Style", selection: $style) {
                        ForEach(allStyles(customStyles), id: \.self) { Text($0) }
                    }
                }
                if let high { LabeledContent("Weather", value: PlanWeekView.temperature(high)) }
            }
            if building {
                OutfitBuilder(selection: $selection, height: 320)
            } else {
                suggestion
                Section { planButton }
            }
            if plan != nil {
                Section {
                    Button("Remove Plan", role: .destructive) {
                        plan?.softDelete()
                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .navigationTitle(PlanWeekView.title(date))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if building {
                    Button(isPlanned ? "Planned" : "Plan", action: save).disabled(!canPlan)
                } else {
                    Button("Shuffle", systemImage: "shuffle", action: shuffle).disabled(style.isEmpty)
                }
            }
        }
        .haptic(.selection, trigger: shuffles)
        .haptic(.success, trigger: planned)
        .onAppear {
            guard style.isEmpty else { return }
            if let plan, let saved = plan.pieces(from: items) {
                style = plan.style ?? todayStyle
                pieces = saved
            } else {
                style = todayStyle
                shuffle()
            }
        }
        .onChange(of: style) { old, _ in if !old.isEmpty { shuffle() } }
        // Build starts from the outfit on screen; what's built carries back to Suggest.
        .onChange(of: building) { _, now in
            if now { selection = Dictionary(pieces.map { ($0.categoryValue, $0.id) }, uniquingKeysWith: { a, _ in a }) }
        }
        .onChange(of: selection) { _, new in if building { pieces = OutfitBuilder.pieces(new, from: items) } }
    }

    private var suggestion: some View {
        Section {
            if pieces.isEmpty {
                ContentUnavailableView("No \(style) outfit", systemImage: "tshirt",
                                       description: Text("Add shoes plus a top and bottom tagged \(style) in the Closet."))
            } else {
                FlatLayView(items: pieces).frame(height: 320)
                    .id(pieces.map(\.id))
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace))
                    .lookPanel()
                    .listRowInsets(EdgeInsets())
            }
        }
    }

    private var planButton: some View {
        Button {
            save()
        } label: {
            Label(isPlanned ? "Planned" : "Plan This", systemImage: isPlanned ? "checkmark" : "calendar.badge.plus")
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(InkButtonStyle())
        .disabled(!canPlan)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var canPlan: Bool {
        !isPlanned && Outfit.isComplete(Set(pieces.map(\.categoryValue)))
    }

    private var isPlanned: Bool {
        guard let ids = plan?.itemIDs else { return false }
        return Set(ids) == Set(pieces.map(\.id))
    }

    private func shuffle() {
        shuffles += 1
        let next = SuggestionEngine.suggest(
            items: items, style: style, tempC: high,
            recentlyWorn: SuggestionEngine.recentlyWorn(logs, days: noRepeatDays), count: 1
        ).first ?? []
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth) { pieces = next }
    }

    /// One plan per day: planning again replaces it.
    private func save() {
        let ids = pieces.map(\.id)
        if let plan {
            plan.itemIDs = ids
            plan.style = style
            plan.updatedAt = .now
            plan.isDirty = true
        } else {
            context.insert(PlannedDay(day: day, itemIDs: ids, style: style))
        }
        planned += 1
    }
}

#Preview {
    PlanWeekView()
        .modelContainer(for: [Item.self, CustomStyle.self, Outfit.self, WearLog.self, Inspiration.self, PlannedDay.self],
                        inMemory: true)
}
