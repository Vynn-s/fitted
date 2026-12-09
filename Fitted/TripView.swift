import SwiftData
import SwiftUI

/// A trip: its days with their outfits, and the pieces to pack.
struct TripView: View {
    let trip: Trip

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }) private var items: [Item]
    @Query(filter: #Predicate<PlannedDay> { $0.deletedAt == nil }) private var plans: [PlannedDay]
    @State private var highs: [String: Double] = [:]
    @State private var lastYear = false
    @State private var editing = false
    @State private var confirmReplan = false
    @State private var confirmDelete = false
    @State private var replans = 0 // haptic trigger

    private func pieces(_ date: Date) -> [Item]? {
        PlannedDay.current(plans, day: TodaySnapshot.today(date))?.pieces(from: items)
    }

    /// Every piece the days use, in category order, with how many days each is worn.
    private var packing: [(item: Item, days: Int)] {
        let worn = trip.dates.compactMap(pieces).flatMap(\.self)
        let counts = Dictionary(worn.map { ($0.id, 1) }, uniquingKeysWith: +)
        let unique = Dictionary(worn.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }).values
        return unique.map { ($0, counts[$0.id] ?? 0) }.sorted {
            let a = ClothingCategory.allCases.firstIndex(of: $0.item.categoryValue)!
            let b = ClothingCategory.allCases.firstIndex(of: $1.item.categoryValue)!
            return a == b ? $0.days > $1.days : a < b
        }
    }

    var body: some View {
        let dates = trip.dates
        let packing = packing
        List {
            Section {
                LabeledContent("Dates", value: TripView.dates(trip))
                LabeledContent(lastYear ? "Weather (last year)" : "Weather", value: weather)
            } footer: {
                if lastYear, !highs.isEmpty {
                    Text("The forecast isn't out yet, so this is the same days last year. It updates once the trip is 16 days away.")
                }
            }
            Section {
                ForEach(packing, id: \.item.id) { entry in
                    HStack(spacing: 12) {
                        ItemThumb(item: entry.item).frame(width: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.item.label)
                            Text(entry.days == 1 ? "Worn 1 day" : "Worn \(entry.days) days")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Pack")
            } footer: {
                if !packing.isEmpty {
                    Text(packing.count == 1 ? "1 piece for \(dates.count) days" : "\(packing.count) pieces for \(dates.count) days")
                } else {
                    Text("Nothing planned yet. Add shoes plus a top and bottom tagged \(trip.style) in the Closet, then Re-plan.")
                }
            }
            Section("Days") {
                ForEach(Array(dates.enumerated()), id: \.element) { index, date in
                    let day = TodaySnapshot.today(date)
                    NavigationLink {
                        DayPlanner(date: date, high: highs[day])
                    } label: {
                        DayRow(title: "Day \(index + 1) · " + date.formatted(.dateTime.weekday(.abbreviated).month().day()),
                               detail: [pieces(date) == nil ? "Not planned" : nil, highs[day].map(PlanWeekView.temperature)]
                                .compactMap(\.self).joined(separator: " · "),
                               pieces: pieces(date))
                    }
                }
            }
        }
        .navigationTitle(trip.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Trip", systemImage: "ellipsis") {
                    Button("Edit Trip", systemImage: "pencil") { editing = true }
                    Button("Re-plan Outfits", systemImage: "shuffle") { confirmReplan = true }
                    Button("Delete Trip", systemImage: "trash", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .confirmationDialog("Re-plan every day of this trip?", isPresented: $confirmReplan, titleVisibility: .visible) {
            Button("Re-plan Outfits") {
                TripPlanner.plan(trip, highs: highs, items: items, plans: plans, context: context)
                replans += 1
            }
        } message: {
            Text("Outfits you picked yourself are replaced too.")
        }
        .confirmationDialog("Delete this trip?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Trip", role: .destructive) {
                for date in dates { PlannedDay.current(plans, day: TodaySnapshot.today(date))?.softDelete() }
                trip.softDelete()
                dismiss()
            }
        } message: {
            Text("Its planned outfits are removed too. Your clothes stay in the Closet.")
        }
        .sheet(isPresented: $editing) { TripForm(trip: trip) }
        .haptic(.success, trigger: replans)
        .task(id: "\(trip.city)|\(trip.startDay)|\(trip.endDay)") {
            (highs, lastYear) = await Weather.tripHighs(city: trip.city, dates: trip.dates)
        }
    }

    private var weather: String {
        let values = highs.values
        guard let low = values.min(), let high = values.max() else { return "Not available" }
        let (a, b) = (PlanWeekView.degrees(low), PlanWeekView.degrees(high))
        return a == b ? "up to \(b)" : "\(a) to \(b)"
    }

    static func dates(_ trip: Trip) -> String {
        (trip.start..<trip.end.addingTimeInterval(1)).formatted(.interval.month(.abbreviated).day())
    }
}

/// New trip, or editing one: where, when, and what style. Saving plans its days.
struct TripForm: View {
    var trip: Trip?
    var onCreate: (Trip) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }) private var items: [Item]
    @Query(filter: #Predicate<PlannedDay> { $0.deletedAt == nil }) private var plans: [PlannedDay]
    @Query(filter: #Predicate<CustomStyle> { $0.deletedAt == nil }, sort: \CustomStyle.name)
    private var customStyles: [CustomStyle]
    @AppStorage("todayStyle") private var todayStyle = "Casual"

    @State private var city = ""
    @State private var found: (name: String, fullName: String)?
    @State private var searching = false
    @State private var start = Calendar.current.date(byAdding: .day, value: 14, to: .now)!
    @State private var end = Calendar.current.date(byAdding: .day, value: 18, to: .now)!
    @State private var style = ""
    @State private var saving = false

    private var lastDay: Date { Calendar.current.date(byAdding: .day, value: 29, to: start)! }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("City", text: $city)
                        .textContentType(.addressCity)
                        .autocorrectionDisabled()
                } header: {
                    Text("Destination")
                } footer: {
                    if searching {
                        Text("Looking up \(city)…")
                    } else if let found {
                        Label(found.fullName, systemImage: "mappin.and.ellipse")
                    } else if !city.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("No city found. Check the spelling, or try a nearby big city.")
                    } else {
                        Text("Used for the weather there.")
                    }
                }
                Section {
                    DatePicker("Starts", selection: $start, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                    DatePicker("Ends", selection: $end, in: start...lastDay, displayedComponents: .date)
                } footer: {
                    Text(Trip.dates(from: start, to: end).count == 1 ? "1 day" : "\(Trip.dates(from: start, to: end).count) days")
                }
                Section {
                    Picker("Style", selection: $style) {
                        ForEach(allStyles(customStyles), id: \.self) { Text($0) }
                    }
                }
            }
            .navigationTitle(trip == nil ? "New Trip" : "Edit Trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button(trip == nil ? "Plan Trip" : "Save", action: save).disabled(found == nil || searching)
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .onAppear {
                guard style.isEmpty else { return }
                style = trip?.style ?? todayStyle
                if let trip { city = trip.city; start = trip.start; end = trip.end }
            }
            .onChange(of: start) { _, new in end = min(max(end, new), lastDay) }
            .task(id: city) {
                found = nil
                guard !city.trimmingCharacters(in: .whitespaces).isEmpty else { searching = false; return }
                searching = true
                try? await Task.sleep(for: .milliseconds(500)) // wait for typing to pause
                guard !Task.isCancelled else { return }
                found = await Weather.findCity(city)
                if !Task.isCancelled { searching = false }
            }
        }
    }

    private func save() {
        guard let found else { return }
        saving = true
        let saved: Trip
        if let trip {
            // Days that are no longer part of the trip lose their plans.
            let newDays = Set(Trip.dates(from: start, to: end).map { TodaySnapshot.today($0) })
            for date in trip.dates where !newDays.contains(TodaySnapshot.today(date)) {
                PlannedDay.current(plans, day: TodaySnapshot.today(date))?.softDelete()
            }
            let changed = trip.city != city || trip.style != style
            trip.name = found.name; trip.city = city; trip.style = style
            trip.startDay = TodaySnapshot.today(start); trip.endDay = TodaySnapshot.today(end)
            trip.updatedAt = .now; trip.isDirty = true
            saved = trip
            Task { await plan(saved, keepPlanned: !changed) }
        } else {
            saved = Trip(name: found.name, city: city, start: start, end: end, style: style)
            context.insert(saved)
            Task {
                await plan(saved, keepPlanned: true) // days already planned keep their outfits
                Sound.done()
                onCreate(saved)
            }
        }
    }

    private func plan(_ trip: Trip, keepPlanned: Bool) async {
        let weather = await Weather.tripHighs(city: trip.city, dates: trip.dates)
        TripPlanner.plan(trip, highs: weather.highs, items: items, plans: plans, context: context, keepPlanned: keepPlanned)
        dismiss()
    }
}
