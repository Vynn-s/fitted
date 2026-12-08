import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("city") private var city = ""
    @AppStorage("noRepeatDays") private var noRepeatDays = 3
    @State private var typedCity = "" // saved on close, so weather isn't fetched for every keystroke

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("City", text: $typedCity)
                        .autocorrectionDisabled()
                } header: {
                    Text("Weather")
                } footer: {
                    Text("Leave empty to use your location. [Weather data by Open-Meteo](https://open-meteo.com)")
                }
                Section {
                    Stepper("Rest worn clothes: \(noRepeatDays) days", value: $noRepeatDays, in: 0...14)
                } footer: {
                    Text("Today skips what you wore recently, unless there is nothing else.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear { typedCity = city }
            .onDisappear { city = typedCity.trimmingCharacters(in: .whitespaces) }
        }
    }
}
