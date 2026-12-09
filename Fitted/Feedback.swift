import AudioToolbox
import SwiftUI

/// Apple's own "done" chime (the Apple Pay one), for the big buttons only.
/// System sounds follow the silent switch, so it stays quiet on silent.
enum Sound {
    @MainActor static func done() {
        guard UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true else { return }
        if id == 0 {
            let url = URL(fileURLWithPath: "/System/Library/Audio/UISounds/payment_success.caf")
            AudioServicesCreateSystemSoundID(url as CFURL, &id)
        }
        AudioServicesPlaySystemSound(id)
    }

    @MainActor private static var id: SystemSoundID = 0
}

extension View {
    /// A system haptic for `trigger`'s changes, unless haptics are off in Settings.
    func haptic<T: Equatable>(_ feedback: SensoryFeedback, trigger: T,
                              when: @escaping (T, T) -> Bool = { _, _ in true }) -> some View {
        modifier(Haptic(feedback: feedback, trigger: trigger, when: when))
    }
}

private struct Haptic<Trigger: Equatable>: ViewModifier {
    @AppStorage("haptics") private var on = true
    let feedback: SensoryFeedback
    let trigger: Trigger
    let when: (Trigger, Trigger) -> Bool

    func body(content: Content) -> some View {
        content.sensoryFeedback(trigger: trigger) { old, new in on && when(old, new) ? feedback : nil }
    }
}
