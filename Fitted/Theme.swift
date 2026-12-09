import SwiftUI

/// The lookbook look: black-and-white pages, a bold look title in the app's own font, rounded ink buttons.
extension Font {
    static let lookNumber = Font.system(.title, weight: .bold)
}

extension View {
    /// The light grey sheet an outfit is laid out on.
    func lookPanel() -> some View {
        padding(.vertical, 12).frame(maxWidth: .infinity).background(Color(.lookPanel))
    }
}

extension UIColor {
    /// Grey enough to show against list rows in both light and dark mode.
    static let lookPanel = UIColor { $0.userInterfaceStyle == .dark ? .systemGray5 : .systemGray6 }
}

/// The main action on a look: a full-width rounded ink button that inverts in dark mode.
struct InkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(isEnabled ? Color(.systemBackground) : .secondary)
            .background(isEnabled ? Color.primary : Color(.systemGray5), in: .rect(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
