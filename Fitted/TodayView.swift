import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase // coming back on a new day refreshes weather and outfits
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }) private var items: [Item]
    @Query(filter: #Predicate<CustomStyle> { $0.deletedAt == nil }, sort: \CustomStyle.name)
    private var customStyles: [CustomStyle]
    @Query(filter: #Predicate<WearLog> { $0.deletedAt == nil }) private var logs: [WearLog]
    @Query(filter: #Predicate<PlannedDay> { $0.deletedAt == nil }) private var plans: [PlannedDay]

    @AppStorage("todayStyle") private var style = "Casual"
    @AppStorage("city") private var city = ""
    @AppStorage("noRepeatDays") private var noRepeatDays = 3
    @AppStorage("aiPicks") private var aiPicks = true

    @State private var outfits: [[Item]] = []
    @State private var reasons: [String] = []
    @State private var thinking = false
    @State private var shuffles = 0 // an AI answer for an older shuffle is dropped
    @State private var shownKey = ""
    @State private var locks: Set<UUID> = []
    @State private var high: Double?
    @State private var showSettings = false
    @State private var showPlan = false
    @State private var wears = 0 // haptic triggers

    private var day: String { TodaySnapshot.today() } // local date, so the new day starts at midnight

    /// Suggestions are remade only when this changes, so logging a wear doesn't swap the outfit you just picked.
    private var key: String {
        let edited = items.map(\.updatedAt).max()?.timeIntervalSince1970 ?? 0
        return "\(day)|\(style)|\(high ?? -999)|\(noRepeatDays)|\(items.count)|\(edited)|\(aiPicks)"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label(weatherText, systemImage: "thermometer.medium")
                } footer: {
                    if thinking {
                        Label("Apple Intelligence is picking…", systemImage: "sparkles")
                    } else if !outfits.isEmpty {
                        Text("Tap a piece to keep it, then shuffle the rest.")
                    }
                }
                if let plannedPieces {
                    Section { card(plannedPieces, number: 0, planned: true) }
                }
                ForEach(outfits.indices, id: \.self) { index in
                    Section {
                        card(outfits[index], number: index + 1)
                    } footer: {
                        if let reason = reasons.indices.contains(index) ? reasons[index] : nil, !reason.isEmpty {
                            Label(reason, systemImage: "sparkles")
                        }
                    }
                }
                if outfits.isEmpty {
                    ContentUnavailableView("No \(style) outfit yet", systemImage: "tshirt",
                                           description: Text(missingText))
                }
            }
            .contentMargins(.top, 8, for: .scrollContent)
            .safeAreaInset(edge: .top) { styleChips }
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Plan the Week", systemImage: "calendar") { showPlan = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Shuffle", systemImage: "shuffle", action: shuffle)
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showPlan) { PlanWeekView() }
            .haptic(.selection, trigger: shuffles)
            .haptic(.selection, trigger: style)
            .haptic(.impact(flexibility: .rigid), trigger: locks)
            .haptic(.success, trigger: wears)
            .task(id: "\(day)|\(city)|\(scenePhase == .active)") { high = await Weather.todayHigh(city: city) }
            .onChange(of: key, initial: true) { if key != shownKey { shuffle() } }
            .onChange(of: "\(firstLook?.map(\.id) ?? [])|\(firstWorn)|\(high ?? -999)", initial: true) {
                WidgetSync.publish(firstLook ?? [], style: style, weather: high.map(temperature), worn: firstWorn)
            }
        }
    }

    private var weatherText: String {
        guard let high else { return "No weather. Allow location or set a city in Settings." }
        return "Feels like up to \(temperature(high)) today"
    }

    private func temperature(_ celsius: Double) -> String {
        Measurement(value: celsius, unit: UnitTemperature.celsius).formatted(.measurement(width: .abbreviated, usage: .weather))
    }

    /// Today's plan, or nil when there is none or one of its pieces was deleted.
    private var plannedPieces: [Item]? { PlannedDay.current(plans, day: day)?.pieces(from: items) }

    /// What the widget shows: the plan first, otherwise Look 1.
    private var firstLook: [Item]? { plannedPieces ?? outfits.first }

    private var firstWorn: Bool {
        guard let ids = firstLook.map({ Set($0.map(\.id)) }) else { return false }
        return logs.contains { Calendar.current.isDateInToday($0.wornOn) && Set($0.itemIDs) == ids }
    }

    private var missingText: String {
        let have = Set(items.filter { $0.styles.contains(style) }.map(\.categoryValue))
        var missing: [String] = []
        if !have.contains(.shoes) { missing.append("shoes") }
        if !have.contains(.onePiece) {
            if !have.contains(.top) { missing.append("a top") }
            if !have.contains(.bottom) { missing.append("a bottom") }
        }
        return "Add \(missing.formatted()) tagged \(style) in the Closet."
    }

    /// Style names as lookbook tabs: the chosen one in the accent colour, underlined.
    private var styleChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 20) {
                ForEach(allStyles(customStyles), id: \.self) { name in
                    let chosen = name == style
                    Button {
                        guard !chosen else { return }
                        locks = []
                        style = name
                    } label: {
                        Text(name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(chosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                            .padding(.vertical, 6)
                            .overlay(alignment: .bottom) {
                                if chosen { Rectangle().fill(.tint).frame(height: 2) }
                            }
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding(.horizontal)
            .animation(reduceMotion ? nil : .snappy, value: style)
        }
        .scrollIndicators(.hidden)
        .background(.bar)
    }

    @ViewBuilder
    private func card(_ pieces: [Item], number: Int, planned: Bool = false) -> some View {
        let ids = pieces.map(\.id)
        let worn = logs.contains { Calendar.current.isDateInToday($0.wornOn) && Set($0.itemIDs) == Set(ids) }
        Group {
            if planned {
                Text("Your Plan")
            } else {
                Text("Look \(number) \(Text("of \(outfits.count)").foregroundStyle(.tertiary))")
                    .accessibilityLabel("Look \(number) of \(outfits.count)")
            }
        }
        .font(.lookNumber)
        .listRowSeparator(.hidden)
        FlatLayView(items: pieces).frame(height: 320)
            .id(ids)
            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace))
            .lookPanel()
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
        HStack {
            ForEach(pieces) { item in
                let locked = locks.contains(item.id)
                Button { toggleLock(item) } label: {
                    ItemThumb(item: item)
                        .overlay(alignment: .topTrailing) {
                            if locked {
                                Image(systemName: "lock.fill").font(.caption).padding(4)
                                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.symbolEffect(.drawOn)))
                            }
                        }
                        .overlay {
                            if locked { RoundedRectangle(cornerRadius: 12).stroke(Color.primary, lineWidth: 2) }
                        }
                        .animation(reduceMotion ? nil : .snappy, value: locked)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: 64)
                .accessibilityAddTraits(locked ? .isSelected : [])
                .accessibilityHint(locked ? "Unlocks this piece" : "Keeps this piece when shuffling")
            }
        }
        .frame(maxWidth: .infinity)
        .listRowSeparator(.hidden)
        Button {
            context.insert(WearLog(itemIDs: ids))
            wears += 1
            Sound.done()
        } label: {
            Label(worn ? "Worn Today" : "Wearing This", systemImage: worn ? "checkmark" : "hanger")
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(InkButtonStyle())
        .disabled(worn)
        .listRowSeparator(.hidden)
    }

    /// One lock per spot: a new lock replaces whatever it can't be worn with.
    private func toggleLock(_ item: Item) {
        if locks.remove(item.id) != nil { return }
        let category = item.categoryValue
        let clashes: Set<ClothingCategory> = switch category {
        case .onePiece: [.onePiece, .top, .bottom]
        case .top, .bottom: [category, .onePiece]
        default: [category]
        }
        locks = locks.filter { id in !items.contains { $0.id == id && clashes.contains($0.categoryValue) } }
        locks.insert(item.id)
    }

    private func shuffle() {
        shownKey = key
        shuffles += 1
        let useAI = aiPicks && AIPicker.availability == .available
        // The first 3 of a longer list are the same 3 the rules alone would give, so they can show right away.
        let candidates = SuggestionEngine.suggest(
            items: items, style: style, tempC: high,
            recentlyWorn: SuggestionEngine.recentlyWorn(logs, days: noRepeatDays),
            locked: items.filter { locks.contains($0.id) }, count: useAI ? 15 : 3)
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth) { outfits = Array(candidates.prefix(3)) }
        reasons = []
        thinking = false
        guard useAI, !candidates.isEmpty else { return }
        let shuffle = shuffles
        thinking = true
        Task {
            let picks = await AIPicker.pick(from: candidates, style: style, tempC: high)
            guard shuffle == shuffles else { return }
            thinking = false
            guard let picks else { return }
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth) {
                outfits = picks.map(\.outfit)
                reasons = picks.map(\.reason)
            }
        }
    }
}
