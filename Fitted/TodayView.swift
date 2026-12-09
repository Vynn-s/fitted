import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase // coming back on a new day refreshes weather and outfits
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }) private var items: [Item]
    @Query(filter: #Predicate<CustomStyle> { $0.deletedAt == nil }, sort: \CustomStyle.name)
    private var customStyles: [CustomStyle]
    @Query(filter: #Predicate<WearLog> { $0.deletedAt == nil }) private var logs: [WearLog]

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

    private var day: String { Date.now.formatted(.iso8601.year().month().day()) }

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
                ForEach(outfits.indices, id: \.self) { index in
                    Section {
                        card(outfits[index])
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
                    Button("Shuffle", systemImage: "shuffle", action: shuffle)
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .task(id: "\(day)|\(city)|\(scenePhase == .active)") { high = await Weather.todayHigh(city: city) }
            .onChange(of: key, initial: true) { if key != shownKey { shuffle() } }
        }
    }

    private var weatherText: String {
        guard let high else { return "No weather. Allow location or set a city in Settings." }
        let temperature = Measurement(value: high, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, usage: .weather))
        return "Feels like up to \(temperature) today"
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

    private var styleChips: some View {
        ScrollView(.horizontal) {
            HStack {
                ForEach(allStyles(customStyles), id: \.self) { name in
                    if name == style {
                        Button(name) {}.buttonStyle(.borderedProminent).accessibilityAddTraits(.isSelected)
                    } else {
                        Button(name) {
                            locks = []
                            style = name
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .background(.bar)
    }

    @ViewBuilder
    private func card(_ pieces: [Item]) -> some View {
        let ids = pieces.map(\.id)
        let worn = logs.contains { Calendar.current.isDateInToday($0.wornOn) && Set($0.itemIDs) == Set(ids) }
        FlatLayView(items: pieces).frame(height: 320)
        HStack {
            ForEach(pieces) { item in
                let locked = locks.contains(item.id)
                Button { toggleLock(item) } label: {
                    ItemThumb(item: item)
                        .overlay(alignment: .topTrailing) {
                            if locked { Image(systemName: "lock.fill").font(.caption).padding(4) }
                        }
                        .overlay {
                            if locked { RoundedRectangle(cornerRadius: 12).stroke(.tint, lineWidth: 2) }
                        }
                }
                .buttonStyle(.plain)
                .frame(maxWidth: 64)
                .accessibilityAddTraits(locked ? .isSelected : [])
                .accessibilityHint(locked ? "Unlocks this piece" : "Keeps this piece when shuffling")
            }
        }
        .frame(maxWidth: .infinity)
        Button(worn ? "Worn Today ✓" : "Wearing This") { context.insert(WearLog(itemIDs: ids)) }
            .buttonStyle(.borderedProminent)
            .disabled(worn)
            .frame(maxWidth: .infinity)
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
        outfits = Array(candidates.prefix(3))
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
            outfits = picks.map(\.outfit)
            reasons = picks.map(\.reason)
        }
    }
}
