import SwiftUI
import UIKit

enum LinePayColor {
    static let canvas = dynamicColor(light: 0xF4F1E8, dark: 0x111417)
    static let surfacePrimary = dynamicColor(light: 0xFBFAF6, dark: 0x1A1F23)
    static let surfaceSecondary = dynamicColor(light: 0xE9E5DB, dark: 0x22282C)
    static let textPrimary = dynamicColor(light: 0x13171A, dark: 0xF4F1E8)
    static let textSecondary = dynamicColor(
        light: 0x3D4549, dark: 0xAAB2B6, highLight: 0x13171A, highDark: 0xF4F1E8)
    static let brandPrimary = dynamicColor(
        light: 0x0E746C, dark: 0x55C9BE, highLight: 0x064C47, highDark: 0x8AE1D5)
    static let actionText = dynamicColor(
        light: 0x064C47, dark: 0x55C9BE, highLight: 0x063E3A, highDark: 0x8AE1D5)
    static let actionOnFill = dynamicColor(light: 0xFFFFFF, dark: 0x111417)
    static let review = dynamicColor(light: 0x7D5700, dark: 0xF2C66D)
    static let difference = dynamicColor(light: 0xB13C35, dark: 0xFFB4AB)
    static let match = dynamicColor(light: 0x276749, dark: 0x88D5A6)
    static let information = dynamicColor(light: 0x2C5F90, dark: 0xA7C8F5)
    static let lineStrong = dynamicColor(
        light: 0x7A8388, dark: 0x75848D, highLight: 0x4A5358, highDark: 0xB5BEC3)
    static let brandCopper = dynamicColor(light: 0xA94E25, dark: 0xE48A59)
    static let tabBarUnselected = UIColor { traits in
        let dark = traits.userInterfaceStyle == .dark
        let highContrast = traits.accessibilityContrast == .high
        let color: UInt32 =
            switch (dark, highContrast) {
            case (false, false): 0x3D4549
            case (false, true): 0x13171A
            case (true, false): 0xAAB2B6
            case (true, true): 0xF4F1E8
            }
        return UIColor(rgb: color)
    }

    private static func dynamicColor(
        light: UInt32, dark: UInt32, highLight: UInt32? = nil, highDark: UInt32? = nil
    ) -> Color {
        Color(
            uiColor: UIColor { traits in
                let isDark = traits.userInterfaceStyle == .dark
                if traits.accessibilityContrast == .high {
                    return UIColor(rgb: isDark ? (highDark ?? dark) : (highLight ?? light))
                }
                return UIColor(rgb: isDark ? dark : light)
            }
        )
    }
}

extension UIColor {
    fileprivate convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum LinePaySpacing {
    static let compact: CGFloat = 8
    static let standard: CGFloat = 16
    static let section: CGFloat = 24
    static let spacious: CGFloat = 32
}

/// Keeps exact values readable when a row no longer has room for two columns.
struct LinePayValueStyle: LabeledContentStyle {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func makeBody(configuration: Configuration) -> some View {
        let stacked = horizontalSizeClass == .compact || dynamicTypeSize >= .xxxLarge
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: LinePaySpacing.compact))
            : AnyLayout(
                HStackLayout(alignment: .firstTextBaseline, spacing: LinePaySpacing.standard))
        layout {
            configuration.label
                .foregroundStyle(LinePayColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if !stacked { Spacer(minLength: 0) }
            configuration.content
                .foregroundStyle(LinePayColor.textPrimary)
                .multilineTextAlignment(stacked ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// The opaque porcelain/graphite reading field behind a list or form. The color ignores every
    /// safe area, including the keyboard's, so the canvas never stops halfway down a pushed form
    /// after the keyboard has been shown.
    func linePayCanvas() -> some View {
        scrollContentBackground(.hidden).background(LinePayColor.canvas.ignoresSafeArea())
            .linePayHardScrollEdges()
    }

    /// Keep scrolling pay facts from fading underneath the system navigation and tab bars.
    /// The bars retain native materials; only the content boundary becomes a hard reading edge.
    @ViewBuilder func linePayHardScrollEdges() -> some View {
        if #available(iOS 26.0, *) {
            scrollEdgeEffectStyle(.hard, for: .vertical)
        } else {
            self
        }
    }

    /// Exact numbers only: no predictive suggestions that one stray tap could append to a rate
    /// or paycheck amount, and no autocapitalization.
    func linePayNumberEntry() -> some View {
        keyboardType(.numbersAndPunctuation)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .monospacedDigit()
    }

    /// Plain lists render buttons in the primary text color, which makes an action read as a
    /// label. Textual actions on neutral surfaces use the action color and a comfortable target.
    func linePayRowAction(minHeight: CGFloat = 48) -> some View {
        foregroundStyle(LinePayColor.actionText)
            .font(.body)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .contentShape(Rectangle())
    }
}

/// A full-width bottom bar for the one commit action of a sheet or setup step. It stays reachable
/// for one-handed use instead of sitting at the end of a long form.
struct LinePayBottomBar<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: LinePaySpacing.compact) { content }
            .padding(.horizontal, LinePaySpacing.standard + 4)
            .padding(.top, LinePaySpacing.compact + 4)
            .padding(.bottom, LinePaySpacing.compact)
            .frame(maxWidth: .infinity)
            .background(LinePayColor.canvas.ignoresSafeArea())
            .overlay(alignment: .top) { Divider() }
    }
}

/// A whole-row checkbox for a statement the worker confirms ("These dates match the paystub").
/// The full row is the hit target, and the state is carried by symbol, text and trait, not color.
struct ConfirmationCheckRow: View {
    let title: String
    @Binding var isOn: Bool

    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
    }

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(isOn ? LinePayColor.actionText : LinePayColor.lineStrong)
                    .accessibilityHidden(true)
                Text(title)
                    .foregroundStyle(LinePayColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .accessibilityValue(
            isOn
                ? String(localized: "Confirmed")
                : String(localized: "Not confirmed")
        )
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct LinePayPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, LinePaySpacing.standard)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(isEnabled ? LinePayColor.actionOnFill : LinePayColor.textSecondary)
            .background(isEnabled ? LinePayColor.brandPrimary : LinePayColor.surfaceSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
            // In a list row the separator would otherwise start under the centered title,
            // leaving a stray half-width line below a full-width button.
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}

/// A full-width action that is available but not the recommended next step.
struct LinePaySecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, LinePaySpacing.standard)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(isEnabled ? LinePayColor.actionText : LinePayColor.textSecondary)
            .background(LinePayColor.surfacePrimary)
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(LinePayColor.lineStrong, lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
            // In a list row the separator would otherwise start under the centered title,
            // leaving a stray half-width line below a full-width button.
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}

/// A persistent label prevents a typed amount from losing its meaning.
struct LinePayTextField: View {
    let title: String
    @Binding var text: String
    let focus: FocusState<String?>.Binding
    let identifier: String

    init(
        _ title: String, text: Binding<String>, focus: FocusState<String?>.Binding,
        identifier: String = ""
    ) {
        self.title = title
        _text = text
        self.focus = focus
        self.identifier = identifier
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(LinePayColor.textSecondary)
                .accessibilityHidden(true)
            TextField("", text: $text, prompt: Text("Enter value"))
                .focused(focus, equals: identifier.isEmpty ? title : identifier)
                .accessibilityLabel(title)
                .accessibilityIdentifier(identifier)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            focus.wrappedValue = identifier.isEmpty ? title : identifier
        }
    }
}
