import AVFoundation
import SwiftUI

/// Short sounds made for Fitted (Sounds/*.caf). Quiet, and silent when the phone is on silent.
enum Sound: String, CaseIterable {
    case tick // shuffle, picking a style
    case lock // keeping or adding a piece
    case done // an outfit worn or completed

    var url: URL? { Bundle.main.url(forResource: rawValue, withExtension: "caf") }

    @MainActor func play() {
        guard UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true, let url else { return }
        if Self.players.isEmpty {
            // .ambient obeys the silent switch and mixes with music instead of stopping it.
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
        }
        let player = Self.players[self] ?? (try? AVAudioPlayer(contentsOf: url))
        Self.players[self] = player
        player?.currentTime = 0
        player?.play()
    }

    @MainActor private static var players: [Sound: AVAudioPlayer] = [:]
}

extension View {
    /// A system haptic for `trigger`'s changes, unless haptics are off in Settings.
    func haptic(_ feedback: SensoryFeedback, trigger: some Equatable) -> some View {
        modifier(Haptic(feedback: feedback, trigger: trigger))
    }
}

private struct Haptic<Trigger: Equatable>: ViewModifier {
    @AppStorage("haptics") private var on = true
    let feedback: SensoryFeedback
    let trigger: Trigger

    func body(content: Content) -> some View {
        content.sensoryFeedback(trigger: trigger) { _, _ in on ? feedback : nil }
    }
}
