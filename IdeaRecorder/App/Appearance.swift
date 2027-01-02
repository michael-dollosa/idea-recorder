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
/// The named colors are WGSN and Coloro Colours of the Year, plus Pop Pink, one of their
/// Key Colours. Coloro doesn't publish screen values, so the shades are sampled from
/// swatches, or for Pop Pink estimated from its code. Each has two versions, dark
/// for light mode and light for Dark Mode, so content drawn on top can always use the
/// system background color. One of the two is the color itself (marked `*`), and the
/// other is adjusted to stay readable. `AppearanceTests` checks the contrast.
enum AppColor: String, CaseIterable, Identifiable {
    /// Not the earlier `mainColor` key, so choices saved while the colors were still
    /// being designed don't hide the default.
    static let key = "mainColorName"
    static let standard = AppColor.radiantEarth

    case radiantEarth, luminousBlue, transformativeTeal, apricotCrush, popPink, neoMint, monochrome

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .radiantEarth: "Radiant Earth"
        case .luminousBlue: "Luminous Blue"
        case .transformativeTeal: "Transformative Teal"
        case .apricotCrush: "Apricot Crush"
        case .popPink: "Pop Pink"
        case .neoMint: "Neo Mint"
        case .monochrome: "Monochrome"
        }
    }

    var uiColor: UIColor {
        let (light, dark) = switch self {
        case .radiantEarth: (0xB94335, 0xE87B69) // 2028, Coloro 017-42-31, * light
        case .luminousBlue: (0x183F8F, 0x7FA3F5) // 2027, Coloro 125-28-38, * light
        case .transformativeTeal: (0x316263, 0x6FB7B8) // 2026, Coloro 092-37-14, * light
        case .apricotCrush: (0xA14E25, 0xE99460) // 2024, Coloro 024-65-27, * dark
        case .popPink: (0xB5305F, 0xF39FC2) // 2027 Key Colour, Coloro 151-73-22, * dark
        case .neoMint: (0x396C3B, 0xA7DCA2) // 2020, Coloro 065-80-23, * dark
        case .monochrome: (0x000000, 0xFFFFFF)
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
