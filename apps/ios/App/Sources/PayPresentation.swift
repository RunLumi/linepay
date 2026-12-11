import Foundation
import LinePayDomain
import SwiftUI

struct LineGapMark: View {
    var body: some View {
        Image(decorative: "LinePaycheckLogo")
            .resizable().scaledToFit().frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .accessibilityHidden(true)
    }
}

extension PaystubField {
    var title: String {
        switch self {
        case .periodStart: String(localized: "Period starts")
        case .periodEnd: String(localized: "Period ends")
        case .grossPay: String(localized: "Gross pay")
        case .regularHours: String(localized: "Regular hours")
        case .regularPay: String(localized: "Regular pay")
        case .overtimeHours: String(localized: "Overtime hours")
        case .overtimePay: String(localized: "Overtime pay")
        case .doubleTimeHours: String(localized: "Double-time hours")
        case .doubleTimePay: String(localized: "Double-time pay")
        case .calloutPay: String(localized: "Callout guarantee")
        case .perDiemPay: String(localized: "Per diem")
        }
    }
}

extension PayRuleKey {
    var title: String {
        switch self {
        case .base: String(localized: "Base rate")
        case .schedule: String(localized: "Regular schedule")
        case .weekday: String(localized: "Weekday premium")
        case .date: String(localized: "Date premium")
        case .dailyOvertime: String(localized: "Daily overtime")
        case .callout: String(localized: "Callout minimum")
        case .perDiem: String(localized: "Per diem")
        }
    }
}

extension PaystubGrossBasis {
    var title: String {
        switch self {
        case .unconfirmed: String(localized: "Not confirmed")
        case .wagesOnly: String(localized: "Wages only; per diem is separate")
        case .wagesAndPerDiem: String(localized: "Wages and per diem together")
        }
    }
}
extension PaystubLineLayout {
    var title: String {
        switch self {
        case .unconfirmed: String(localized: "Not confirmed")
        case .fullRateBuckets: String(localized: "Each line includes its full hourly pay")
        case .basePlusPremium: String(localized: "Base pay for all hours, plus premium-only lines")
        }
    }
}
extension PaystubHoursBasis {
    var title: String {
        switch self {
        case .unconfirmed: String(localized: "Not confirmed")
        case .actualWork: String(localized: "Actual worked hours")
        case .paidEquivalents: String(localized: "Includes guaranteed paid hours")
        }
    }
}
extension PaystubGuaranteeLayout {
    var title: String {
        switch self {
        case .unconfirmed: String(localized: "Not confirmed")
        case .separateLine: String(localized: "Separate callout guarantee line")
        case .includedInHourlyLines: String(localized: "Included in the hourly earnings lines")
        }
    }
}

extension AuditDisplayStatus {
    static func assessment(_ assessment: PaycheckAssessment?) -> AuditDisplayStatus {
        guard let assessment else { return .needsReview }
        switch assessment.verdict {
        case .matches: return assessment.scope == .grossOnly ? .grossMatches : .matches
        case .possibleShortfall: return .possibleShortfall
        case .possibleOverpayment: return .possibleOverpayment
        case .needsReview: return .needsReview
        case .notComparable: return .notComparable
        }
    }
}

struct PayAmount: View {
    let label: String
    let money: Money?
    var prominent = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline).foregroundStyle(LinePayColor.textSecondary)
            Text(money.map(LinePayFormat.money) ?? "Unavailable")
                .font(prominent ? .largeTitle.bold() : .title2.bold())
                .monospacedDigit().foregroundStyle(LinePayColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The comparison a worker came for, readable without opening the audit. Only render it for a
/// current assessment; a stale result must send the worker back to review instead.
struct CheckSummaryRows: View {
    let assessment: PaycheckAssessment
    var body: some View {
        if let expected = assessment.expectedGross {
            LabeledContent("Expected gross") {
                Text(LinePayFormat.money(expected)).monospacedDigit()
            }
        }
        LabeledContent("Paystub gross") {
            Text(LinePayFormat.money(assessment.paidGross)).monospacedDigit()
        }
        if let difference = assessment.difference, difference.amount != 0 {
            LabeledContent(
                difference.amount > 0
                    ? String(localized: "Paystub is lower by")
                    : String(localized: "Paystub is higher by")
            ) {
                Text(
                    LinePayFormat.money(
                        Money(
                            amount: difference.amount.magnitude,
                            currencyCode: difference.currencyCode))
                )
                .monospacedDigit()
            }
            .font(.headline)
            .accessibilityIdentifier("pay.check-difference")
        }
    }
}

struct ComparisonAmounts: View {
    let expected: Money?
    let paid: Money
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let layout =
            horizontalSizeClass == .compact || dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: LinePaySpacing.standard))
            : AnyLayout(HStackLayout(alignment: .top, spacing: LinePaySpacing.section))
        layout {
            PayAmount(label: String(localized: "Expected, same basis"), money: expected)
                .frame(maxWidth: .infinity, alignment: .leading)
            PayAmount(label: String(localized: "Confirmed paid"), money: paid)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct LineGapComparison: View {
    let difference: Money?
    var body: some View {
        if let difference {
            HStack(spacing: difference.amount == 0 ? 0 : 12) {
                Rectangle().frame(height: 2)
                Rectangle().frame(height: 2)
            }
            .foregroundStyle(LinePayColor.brandPrimary)
            .padding(.vertical, 8)
            .accessibilityHidden(true)
        }
    }
}

func workKindTitle(_ kind: WorkKind) -> String {
    switch kind {
    case .regular: String(localized: "Regular work")
    case .callout: String(localized: "Callout")
    case .other: String(localized: "Other work")
    }
}

func componentTitle(_ component: PayComponent) -> String {
    switch component.category {
    case .calloutGuarantee: return String(localized: "Callout minimum top-up")
    case .perDiem: return String(localized: "Per diem")
    case .workedHours:
        let multiplier = component.multiplier ?? 1
        guard multiplier != 1 else { return String(localized: "Regular hours") }
        let keys = component.ruleKeys ?? []
        let name =
            if keys.contains(.dailyOvertime) {
                "Overtime"
            } else if keys.contains(.date) {
                String(localized: "Holiday or date premium")
            } else if keys.contains(.weekday) {
                String(localized: "Weekday premium")
            } else if keys.contains(.schedule) {
                String(localized: "Outside-schedule premium")
            } else {
                String(localized: "Premium hours")
            }
        return String(localized: "\(name) · \(LinePayFormat.decimal(multiplier))×")
    }
}

/// The arithmetic behind one ledger amount, such as "2 hr at $50.00/h × 1.5". Returns nil when the
/// saved component does not carry enough facts to show the formula honestly.
func componentFormula(_ component: PayComponent, fallbackRate: Money) -> String? {
    switch component.category {
    case .perDiem: return nil
    case .workedHours, .calloutGuarantee:
        guard let hours = component.hours, let multiplier = component.multiplier else { return nil }
        let rate = LinePayFormat.money(component.baseRate ?? fallbackRate)
        let prefix = component.category == .calloutGuarantee ? String(localized: "Top-up ") : ""
        return multiplier == 1
            ? String(localized: "\(prefix)\(LinePayFormat.workDuration(hours)) at \(rate)/h")
            : String(
                localized:
                    "\(prefix)\(LinePayFormat.workDuration(hours)) at \(rate)/h × \(LinePayFormat.decimal(multiplier))"
            )
    }
}

struct CalculationProblemView: View {
    let message: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Calculation unavailable", systemImage: "exclamationmark.triangle")
                .font(.headline)
            Text(message)
            Text(
                String(
                    localized:
                        "Review work and rule effective dates in Settings. No zero estimate has been substituted."
                )
            )
            .font(.footnote)
        }
        .foregroundStyle(LinePayColor.review)
        .accessibilityIdentifier("pay.calculation-error")
    }
}

/// A Done control that closes the keyboard. It is an owned row above the screen's own bottom bar,
/// not `ToolbarItemGroup(placement: .keyboard)`: on iOS 26 that system toolbar intermittently
/// fails to appear (issue #106) and, when it does, floats over hint text. The row exists only
/// while a keyboard is on screen, so it never costs space otherwise.
struct KeyboardDismissModifier: ViewModifier {
    @State private var keyboardVisible = false

    func body(content: Content) -> some View {
        content.scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if keyboardVisible {
                    HStack {
                        Spacer()
                        Button("Done") {
                            UIApplication.shared.sendAction(
                                #selector(UIResponder.resignFirstResponder), to: nil, from: nil,
                                for: nil)
                        }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(LinePayColor.actionText)
                        .frame(minWidth: 64, minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("keyboard.done")
                        .accessibilityHint("Closes the keyboard")
                    }
                    .padding(.horizontal, LinePaySpacing.standard)
                    .background(LinePayColor.canvas.ignoresSafeArea(edges: .horizontal))
                    .overlay(alignment: .top) { Divider() }
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: UIResponder.keyboardWillShowNotification)
            ) { _ in keyboardVisible = true }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: UIResponder.keyboardWillHideNotification)
            ) { _ in keyboardVisible = false }
    }
}
extension View {
    func linePayKeyboardDismiss() -> some View { modifier(KeyboardDismissModifier()) }
}

func appliedSnapshot(
    for component: PayComponent, in calculation: CalculationResult, fallback: AgreementSnapshot
) -> AgreementSnapshot {
    guard let reference = component.appliedAgreement else { return fallback }
    return calculation.agreementSnapshots?.first {
        $0.id == reference.id && $0.version == reference.version
    } ?? fallback
}
