import SwiftUI

// The app is black, white, and gray. The accent color is black in light mode and
// white in Dark Mode, so anything filled with it needs its content set to the opposite.

extension View {
    /// The main action on a screen: black with white content, or the reverse in Dark Mode.
    func prominentAction() -> some View { modifier(ProminentAction()) }

    /// Marks text in a list as a button, since there's no accent hue to do it.
    func listAction() -> some View { fontWeight(.semibold) }
}

private struct ProminentAction: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .buttonStyle(.glassProminent)
            .foregroundStyle(isEnabled ? Color(.systemBackground) : Color(.secondaryLabel))
    }
}
