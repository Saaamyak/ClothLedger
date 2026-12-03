import SwiftUI
import UIKit

/// Central Dark Academia design tokens. Views never hardcode colors.
enum Theme {
    // MARK: Palette
    static let background = Color(hex: 0x14110F)   // Deep Espresso Obsidian
    static let card = Color(hex: 0x1E1916)         // Aged Mahogany
    static let input = Color(hex: 0x28221E)        // Smoked Walnut
    static let text = Color(hex: 0xEAE0D5)         // Warm Parchment
    static let muted = Color(hex: 0xA69888)        // Sepia Ink
    static let brass = Color(hex: 0xC6A15B)        // Antique Brass
    static let sage = Color(hex: 0x3D5A45)         // Forest Sage
    static let oxblood = Color(hex: 0x8C2D2D)      // Oxblood Crimson
    /// Light oxblood tint for small alert text on dark surfaces (oxblood itself fails contrast as text).
    static let oxbloodText = Color(hex: 0xE6B9A8)
    static let activeTile = Color(hex: 0x251E19)
    static let hairline = brass.opacity(0.25)
    static let faintRule = brass.opacity(0.12)

    // MARK: Metrics
    static let radius: CGFloat = 12
    static let gutter: CGFloat = 16

    // MARK: Type
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .serif, weight: weight)
    }

    // MARK: UIKit appearance (navigation bar uses serif titles, no system blue)
    static func configureAppearance() {
        // Title fonts only: replacing the whole bar appearance hides large titles on iOS 26+ glass bars.
        let navBar = UINavigationBar.appearance()
        navBar.largeTitleTextAttributes = [
            .font: UIFont.systemFont(ofSize: 34, weight: .bold).withDesign(.serif),
            .foregroundColor: UIColor(text)
        ]
        navBar.titleTextAttributes = [
            .font: UIFont.systemFont(ofSize: 17, weight: .semibold).withDesign(.serif),
            .foregroundColor: UIColor(text)
        ]
        navBar.tintColor = UIColor(brass)

        UITextField.appearance().tintColor = UIColor(brass)
        UITextView.appearance().tintColor = UIColor(brass)
        UIDatePicker.appearance().tintColor = UIColor(brass)
        UISwitch.appearance().onTintColor = UIColor(brass)
        UIPageControl.appearance().currentPageIndicatorTintColor = UIColor(brass)
        UIPageControl.appearance().pageIndicatorTintColor = UIColor(muted).withAlphaComponent(0.5)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension UIFont {
    func withDesign(_ design: UIFontDescriptor.SystemDesign) -> UIFont {
        guard let descriptor = fontDescriptor.withDesign(design) else { return self }
        return UIFont(descriptor: descriptor, size: 0)
    }
}

// MARK: - Formatting

enum LedgerFormat {
    static let inrLocale = Locale(identifier: "en_IN")

    static func rupees(_ amount: Double) -> String {
        amount.formatted(.currency(code: "INR").locale(inrLocale).precision(.fractionLength(0...2)))
    }

    private static func formatter(_ pattern: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = pattern
        return f
    }

    private static let dayMonth = formatter("d MMM")
    private static let dayMonthYear = formatter("d MMM yyyy")
    private static let weekdayDayMonth = formatter("EEE d MMM")
    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateStyle = .none
        f.timeStyle = .short
        return f
    }()

    static func short(_ date: Date) -> String { dayMonth.string(from: date) }
    static func long(_ date: Date) -> String { dayMonthYear.string(from: date) }
    static func weekday(_ date: Date) -> String { weekdayDayMonth.string(from: date) }
    static func clock(_ date: Date) -> String { time.string(from: date) }
    static func dateTime(_ date: Date) -> String { "\(weekday(date)), \(clock(date))" }
}

// MARK: - Reusable styling

struct LedgerCard: ViewModifier {
    var fill: Color = Theme.card
    func body(content: Content) -> some View {
        content
            .background(fill, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
    }
}

extension View {
    func ledgerCard(fill: Color = Theme.card) -> some View { modifier(LedgerCard(fill: fill)) }

    func sectionHeader() -> some View {
        self.font(Theme.serif(.footnote))
            .foregroundStyle(Theme.muted)
            .textCase(.uppercase)
            .tracking(1.0)
    }
}

/// Primary Antique Brass button.
struct BrassButtonStyle: ButtonStyle {
    var fill: Color = Theme.brass
    var foreground: Color = Theme.background
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(fill, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Square walnut control (steppers, small icon buttons).
struct WalnutIconButtonStyle: ButtonStyle {
    var size: CGFloat = 38
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.text)
            .frame(width: size, height: size)
            .background(Theme.input, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
            .contentShape(Rectangle())
    }
}
