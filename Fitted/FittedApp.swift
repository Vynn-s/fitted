import SwiftData
import SwiftUI

@main
struct FittedApp: App {
    #if DEBUG
    init() {
        Outfit.selfCheck()
        FlatLayView.selfCheck()
    }
    #endif

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [Item.self, CustomStyle.self, Outfit.self, WearLog.self, Inspiration.self, PlannedDay.self, Trip.self])
    }
}
