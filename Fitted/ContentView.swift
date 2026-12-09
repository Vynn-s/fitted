import Supabase
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @AppStorage("accent") private var accent = "Red"
    @State private var tab = 0
    @State private var incoming: Incoming?

    /// A shared photo or link being finished in the add screen.
    private struct Incoming: Identifiable {
        let item: SharedItem
        let image: Data?
        var id: UUID { item.id }
    }

    var body: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "sun.max", value: 0) { TodayView() }
            Tab("Closet", systemImage: "tshirt", value: 1) { ClosetView() }
            Tab("Build", systemImage: "square.stack.3d.up", value: 2) { BuildView() }
            Tab("Saved", systemImage: "bookmark", value: 3) { SavedView() }
            Tab("Inspo", systemImage: "photo.on.rectangle.angled", value: 4) { InspirationView() }
        }
        .tint(accentColors[accent] ?? .red)
        .sheet(item: $incoming, onDismiss: checkInbox) { incoming in
            AddItemView(wishlist: incoming.item.destination == .wishlist,
                        initialData: incoming.image, initialLink: incoming.item.link)
        }
        // The sign-in email's link opens the app here.
        .onOpenURL { url in
            if url.host == "today" { tab = 0; return } // tapped the Home Screen widget
            Task {
                do {
                    try await supabase.auth.session(from: url)
                    await Sync.shared.run(context)
                } catch {
                    Sync.shared.lastError = "Sign-in link didn't work: \(error.localizedDescription)"
                }
            }
        }
        // Sync on launch and whenever the app comes back to the front.
        .onChange(of: phase, initial: true) {
            if phase == .active {
                Task { await Sync.shared.run(context) }
                checkInbox()
            }
        }
        .haptic(.success, trigger: tab == 4) { !$0 && $1 && incoming == nil }
        // Sync a few seconds after edits are saved, once the user pauses.
        .task {
            var pending: Task<Void, Never>?
            for await _ in NotificationCenter.default.notifications(named: ModelContext.didSave) {
                pending?.cancel()
                pending = Task {
                    try? await Task.sleep(for: .seconds(3))
                    if !Task.isCancelled { await Sync.shared.run(context) }
                }
            }
        }
    }
}

extension ContentView {
    /// Picks up the next thing shared from another app: Inspo photos are added right away,
    /// clothes open the usual add screen. One at a time; the sheet closing checks for the next.
    private func checkInbox() {
        guard incoming == nil, let next = ShareInbox.pending().first else { return }
        let image = ShareInbox.image(for: next)
        ShareInbox.remove(next) // taken out first, so it's never added twice
        if next.destination == .inspo {
            Task {
                if let image { _ = await Inspiration.add(image, to: context) }
                tab = 4
                checkInbox()
            }
        } else {
            tab = 1
            incoming = Incoming(item: next, image: image)
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Item.self, CustomStyle.self, Outfit.self, WearLog.self, Inspiration.self, PlannedDay.self, Trip.self], inMemory: true)
}
