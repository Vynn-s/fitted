import Supabase
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @AppStorage("accent") private var accent = "Blue"

    var body: some View {
        TabView {
            Tab("Today", systemImage: "sun.max") { TodayView() }
            Tab("Closet", systemImage: "tshirt") { ClosetView() }
            Tab("Build", systemImage: "square.stack.3d.up") { BuildView() }
            Tab("Saved", systemImage: "bookmark") { SavedView() }
            Tab("Inspo", systemImage: "photo.on.rectangle.angled") { InspirationView() }
        }
        .tint(accentColors[accent] ?? .blue)
        // The sign-in email's link opens the app here.
        .onOpenURL { url in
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
            if phase == .active { Task { await Sync.shared.run(context) } }
        }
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

#Preview {
    ContentView()
        .modelContainer(for: [Item.self, CustomStyle.self, Outfit.self, WearLog.self, Inspiration.self], inMemory: true)
}
