import SwiftUI

/// The lookbook look: black-and-white pages, a heavy condensed look number, small spaced capitals.
extension Font {
    static let lookNumber = Font.system(.title, weight: .heavy).width(.condensed)
}

extension View {
    /// Small spaced capitals for labels, like the captions on a lookbook page.
    func capsLabel() -> some View {
        font(.footnote.weight(.semibold)).textCase(.uppercase).tracking(1)
    }

    /// The light grey sheet an outfit is laid out on.
    func lookPanel() -> some View {
        padding(.vertical, 12).frame(maxWidth: .infinity).background(Color(.lookPanel))
    }
}

extension UIColor {
    /// Grey enough to show against list rows in both light and dark mode.
    static let lookPanel = UIColor { $0.userInterfaceStyle == .dark ? .systemGray5 : .systemGray6 }
}

/// The main action on a look: a full-width ink bar that inverts in dark mode.
struct InkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold)).textCase(.uppercase).tracking(1.2)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(isEnabled ? Color(.systemBackground) : .secondary)
            .background(isEnabled ? Color.primary : Color(.systemGray5))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
