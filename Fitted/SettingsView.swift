import Supabase
import SwiftUI

/// The app's one accent color, picked in Settings.
let accentColors: [String: Color] = [
    "Blue": .blue, "Indigo": .indigo, "Purple": .purple, "Pink": .pink,
    "Red": .red, "Orange": .orange, "Green": .green, "Teal": .teal,
]

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("city") private var city = ""
    @AppStorage("noRepeatDays") private var noRepeatDays = 3
    @AppStorage("accent") private var accent = "Red"
    @AppStorage("aiPicks") private var aiPicks = true
    @AppStorage("sounds") private var sounds = true
    @AppStorage("haptics") private var haptics = true
    @State private var typedCity = "" // saved on close, so weather isn't fetched for every keystroke

    var body: some View {
        NavigationStack {
            Form {
                AccountSection()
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
                Section {
                    Toggle("AI Picks", systemImage: "sparkles", isOn: $aiPicks)
                } footer: {
                    Text(aiFooter)
                }
                Section {
                    Toggle("Sounds", systemImage: "speaker.wave.2", isOn: $sounds)
                    Toggle("Haptics", systemImage: "iphone.radiowaves.left.and.right", isOn: $haptics)
                } footer: {
                    Text("Sounds stay quiet when your iPhone is on silent.")
                }
                Picker("Accent color", selection: $accent) {
                    ForEach(accentColors.keys.sorted(), id: \.self) { name in
                        Label(name, systemImage: "circle.fill").tint(accentColors[name]).tag(name)
                    }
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

    private var aiFooter: String {
        switch AIPicker.availability {
        case .available:
            "Apple Intelligence picks the best 3 outfits and says why. It runs on your iPhone; nothing is sent anywhere."
        case .unavailable(.appleIntelligenceNotEnabled):
            "Turn on Apple Intelligence in the Settings app to use this. Until then, Today uses the built-in rules."
        case .unavailable(.modelNotReady):
            "Apple Intelligence is still downloading. Until it's ready, Today uses the built-in rules."
        case .unavailable:
            "This iPhone can't run Apple Intelligence, so Today uses the built-in rules."
        }
    }
}

/// Optional sign-in for backup and sync. Everything else works signed out.
private struct AccountSection: View {
    @Environment(\.modelContext) private var context
    @AppStorage("lastSync") private var lastSync = 0.0
    @State private var userEmail = supabase.auth.currentUser?.email
    @State private var email = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var busy = false
    @State private var error: String?
    private let sync = Sync.shared

    var body: some View {
        Section {
            if let userEmail {
                LabeledContent("Signed in as", value: userEmail)
                Button(sync.isRunning ? "Syncing…" : "Sync now") { Task { await sync.run(context) } }
                    .disabled(sync.isRunning)
                Button("Sign out", role: .destructive) {
                    Task {
                        try? await supabase.auth.signOut()
                    }
                }
            } else if !codeSent {
                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Email me a sign-in link") {
                    attempt {
                        try await supabase.auth.signInWithOTP(email: trimmedEmail, redirectTo: signInRedirect)
                        codeSent = true
                    }
                }
                .disabled(busy || !trimmedEmail.contains("@"))
            } else {
                TextField("Code (if the email has one)", text: $code)
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numberPad)
                Button("Sign in") {
                    attempt {
                        try await supabase.auth.verifyOTP(email: trimmedEmail, token: code, type: .email)
                        codeSent = false
                        code = ""
                        await sync.run(context)
                    }
                }
                .disabled(busy || code.count < 6)
                Button("Use a different email") { codeSent = false; code = "" }
            }
        } header: {
            Text("Backup")
        } footer: {
            Text(footer)
        }
        // Covers the email link, the code, sign-out, and a sign-in kept from before a reinstall.
        .task {
            for await (_, session) in supabase.auth.authStateChanges {
                userEmail = session?.user.email
                if session != nil { codeSent = false }
            }
        }
    }

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces).lowercased() }

    private var footer: String {
        if let message = error ?? sync.lastError { return message }
        if userEmail == nil {
            return codeSent ? "Open the email to \(trimmedEmail) on this phone and tap Sign in. If it has a code instead, type it above." : "Optional. Sign in to back up your closet and get it back on a new phone."
        }
        if lastSync == 0 { return "Not synced yet." }
        return "Last synced \(Date(timeIntervalSince1970: lastSync).formatted(.relative(presentation: .named)))."
    }

    private func attempt(_ work: @escaping () async throws -> Void) {
        busy = true
        error = nil
        Task {
            do { try await work() } catch { self.error = error.localizedDescription }
            busy = false
        }
    }
}
