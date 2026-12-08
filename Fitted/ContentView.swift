import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Today", systemImage: "sun.max") { TodayView() }
            Tab("Closet", systemImage: "tshirt") { ClosetView() }
            Tab("Build", systemImage: "square.stack.3d.up") { BuildView() }
            Tab("Saved", systemImage: "bookmark") { SavedView() }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Item.self, CustomStyle.self, Outfit.self, WearLog.self], inMemory: true)
}
