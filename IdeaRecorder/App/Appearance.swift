import SwiftUI

/// Light, dark, or whatever the iPhone is set to.
enum AppTheme: String, CaseIterable, Identifiable {
    static let key = "theme"
    case automatic, light, dark

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .automatic: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var style: UIUserInterfaceStyle {
        switch self {
        case .automatic: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}

/// The app's main color. Radiant Earth unless the person picks another.
///
/// Each color is dark in light mode and light in Dark Mode, so content drawn on top
/// of it can always use the system background color. `AppearanceTests` checks that.
/// Plain red is left out because it marks deleting.
enum AppColor: String, CaseIterable, Identifiable {
    static let key = "mainColor"
    static let standard = AppColor.radiantEarth
    case radiantEarth, monochrome, blue, teal, green, orange, pink

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .radiantEarth: "Radiant Earth"
        case .monochrome: "Monochrome"
        case .blue: "Blue"
        case .teal: "Teal"
        case .green: "Green"
        case .orange: "Orange"
        case .pink: "Pink"
        }
    }

    var uiColor: UIColor {
        let (light, dark) = switch self {
        case .radiantEarth: (0xB94335, 0xE87B69)
        case .monochrome: (0x000000, 0xFFFFFF)
        case .blue: (0x0059C7, 0x6CB0FF)
        case .teal: (0x006D77, 0x5CCFD6)
        case .green: (0x1E7335, 0x6BD685)
        case .orange: (0xA84600, 0xFFAD5C)
        case .pink: (0xB8245F, 0xFF8FB8)
        }
        return UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) }
    }

    var color: Color { Color(uiColor: uiColor) }
}

private extension UIColor {
    convenience init(hex: Int) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension View {
    /// Applies the theme and main color chosen in Settings to everything in the window.
    func appAppearance() -> some View { modifier(AppAppearance()) }

    /// The main action on a screen: filled with the main color, with content that stands out on it.
    func prominentAction() -> some View { modifier(ProminentAction()) }

    /// Marks text in a list as a button, since in monochrome there's no hue to do it.
    func listAction() -> some View { fontWeight(.semibold) }
}

private struct AppAppearance: ViewModifier {
    @AppStorage(AppTheme.key) private var theme = AppTheme.automatic
    @AppStorage(AppColor.key) private var color = AppColor.standard

    func body(content: Content) -> some View {
        content
            .tint(color.color)
            .background(WindowStyle(style: theme.style))
    }
}

/// Sets the theme on the window, so everything in it changes at once, sheets included.
/// `preferredColorScheme` can leave a sheet on the old theme when it goes back to automatic.
private struct WindowStyle: UIViewRepresentable {
    var style: UIUserInterfaceStyle

    final class Probe: UIView {
        var style = UIUserInterfaceStyle.unspecified { didSet { window?.overrideUserInterfaceStyle = style } }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.overrideUserInterfaceStyle = style
        }
    }

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.style = style
        return view
    }

    func updateUIView(_ view: Probe, context: Context) { view.style = style }
}

/// The checkmark at the top of an editor. The toolbar draws symbols white, which is
/// hard to see on the light colors used in Dark Mode, and ignores a foreground style,
/// so the color is part of the image.
struct ToolbarSaveButton: View {
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(role: .confirm, action: action) {
            Label { Text("Save") } icon: { Image(uiImage: checkmark) }
        }
        .buttonStyle(.glassProminent)
    }

    private var checkmark: UIImage {
        let color = isEnabled ? UIColor.systemBackground : .secondaryLabel
        let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        return (UIImage(systemName: "checkmark") ?? UIImage())
            .withTintColor(color.resolvedColor(with: traits), renderingMode: .alwaysOriginal)
    }
}

private struct ProminentAction: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .buttonStyle(.glassProminent)
            .foregroundStyle(isEnabled ? Color(.systemBackground) : Color(.secondaryLabel))
    }
}
