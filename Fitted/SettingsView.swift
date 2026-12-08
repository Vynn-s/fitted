import Supabase
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("city") private var city = ""
    @AppStorage("noRepeatDays") private var noRepeatDays = 3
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
                        self.userEmail = supabase.auth.currentUser?.email
                    }
                }
            } else if !codeSent {
                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Email me a code") {
                    attempt {
                        try await supabase.auth.signInWithOTP(email: trimmedEmail)
                        codeSent = true
                    }
                }
                .disabled(busy || !trimmedEmail.contains("@"))
            } else {
                TextField("Code from the email", text: $code)
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numberPad)
                Button("Sign in") {
                    attempt {
                        try await supabase.auth.verifyOTP(email: trimmedEmail, token: code, type: .email)
                        userEmail = supabase.auth.currentUser?.email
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
    }

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces).lowercased() }

    private var footer: String {
        if let message = error ?? sync.lastError { return message }
        if userEmail == nil {
            return codeSent ? "Check \(trimmedEmail) for a code." : "Optional. Sign in to back up your closet and get it back on a new phone."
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
