import Foundation
import LinePayDomain

enum ImportedRuleKind: String, Codable, CaseIterable, Hashable, Sendable {
    case baseRate, dailyOvertime, dailyDoubleTime, sundayPremium, holidayPremium
    case calloutMinimum, perDiem, weeklyOvertime, benefitRate, shiftDifferential
    case mealPremium, showUpMinimum, effectiveStart, effectiveEnd, unmapped

    var title: String {
        switch self {
        case .baseRate: String(localized: "Base hourly rate")
        case .dailyOvertime: String(localized: "Daily overtime")
        case .dailyDoubleTime: String(localized: "Daily double time")
        case .sundayPremium: String(localized: "Sunday premium")
        case .holidayPremium: String(localized: "Holiday premium")
        case .calloutMinimum: String(localized: "Callout minimum")
        case .perDiem: String(localized: "Per diem per worked date")
        case .weeklyOvertime: String(localized: "Weekly overtime")
        case .benefitRate: String(localized: "Employer benefit contribution")
        case .shiftDifferential: String(localized: "Shift differential")
        case .mealPremium: String(localized: "Meal premium")
        case .showUpMinimum: String(localized: "Show-up minimum")
        case .effectiveStart: String(localized: "Effective start")
        case .effectiveEnd: String(localized: "Effective end")
        case .unmapped: String(localized: "Unmapped clause")
        }
    }

    var canPreparePayRule: Bool {
        [.baseRate, .dailyOvertime, .dailyDoubleTime, .sundayPremium, .calloutMinimum, .perDiem]
            .contains(self)
    }

    var ruleKey: PayRuleKey? {
        switch self {
        case .baseRate: .base
        case .dailyOvertime, .dailyDoubleTime: .dailyOvertime
        case .sundayPremium: .weekday
        case .calloutMinimum: .callout
        case .perDiem: .perDiem
        default: nil
        }
    }

    var valueLabel: String {
        switch self {
        case .baseRate: String(localized: "Hourly amount")
        case .dailyOvertime, .dailyDoubleTime: String(localized: "After worked hours per day")
        case .sundayPremium, .holidayPremium: String(localized: "Multiplier")
        case .calloutMinimum, .showUpMinimum: String(localized: "Minimum paid hours")
        case .perDiem: String(localized: "Amount per worked date")
        default: String(localized: "Value")
        }
    }

    var behavior: String {
        switch self {
        case .baseRate: String(localized: "Straight-time hourly wage, in the profile's currency.")
        case .dailyOvertime, .dailyDoubleTime:
            String(
                localized:
                    "A payroll-local calendar-day threshold. The highest applicable multiplier wins; premiums do not stack. Selected daily tiers replace the draft's daily tiers."
            )
        case .sundayPremium:
            String(localized: "A multiplier for work on Sunday in the payroll timezone.")
        case .calloutMinimum:
            String(
                localized:
                    "An isolated paid-hours minimum per confirmed physical callout. Separate callout rates, adjoining work, rest and repeated-call interactions are not inferred."
            )
        case .perDiem:
            String(localized: "One flat allowance per worked local date, kept apart from wages.")
        default:
            String(
                localized:
                    "This clause needs separate review. It is not automatically applied to expected wages."
            )
        }
    }
}

enum ImportedRuleStatus: String, Codable, Hashable, Sendable {
    case suggested, manualReview, conflicting, unsupported
}

struct ImportedRuleCandidate: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let kind: ImportedRuleKind
    let page: Int
    let quote: String
    var value: String?
    var multiplier: String?
    let currencyCode: String?
    let recognitionConfidence: Double?
    var status: ImportedRuleStatus
    var reason: String?
}

enum ImportedRuleDecision: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case unreviewed, confirmed, notApplicable, unresolved
    var id: String { rawValue }
    var title: String {
        switch self {
        case .unreviewed: String(localized: "Not reviewed")
        case .confirmed: String(localized: "Reviewed for my work")
        case .notApplicable: String(localized: "Not applicable to my work")
        case .unresolved: String(localized: "Keep as unresolved")
        }
    }
}

struct ImportedRuleReview: Identifiable, Codable, Hashable, Sendable {
    let candidateID: String
    var decision: ImportedRuleDecision = .unreviewed
    var value: String
    var multiplier: String
    var id: String { candidateID }

    init(candidate: ImportedRuleCandidate) {
        candidateID = candidate.id
        value = candidate.value ?? ""
        multiplier = candidate.multiplier ?? ""
    }
}

struct AgreementImportReview: Codable, Hashable, Sendable {
    var rules: [ImportedRuleReview] = []
    var applicabilityConfirmed = false
    var currencyConfirmed = false
    var currencyCode = "USD"
    var timeZoneIdentifier = TimeZone.current.identifier
    var startDate: Date?
    var endDate: Date?
    var datesConfirmed = false
    var noEndDateSpecified = false
    var dailyTierReplacementConfirmed = false
}

struct ImportedAgreementDocument: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let filename: String
    let sha256: String
    var evidence: PaystubEvidence?
    var pageCount: Int?
    var candidates: [ImportedRuleCandidate]?
    var extractionNotice: String?
    var review: AgreementImportReview?
    let importedEpochSeconds: Int64
    let extractionVersion: String
}

struct AgreementTextLine: Sendable {
    let text: String
    let page: Int
    let confidence: Double?
}

struct AgreementExtraction: Sendable {
    let pageCount: Int
    let candidates: [ImportedRuleCandidate]
    let notice: String?
}

extension AppPersistentState {
    var referencedAgreementDocumentIDs: Set<UUID> {
        var agreements = [profile?.agreement, profile?.baselineAgreement, activePeriod?.agreement]
            .compactMap { $0 }
        agreements += (profile?.agreementChanges ?? []).map(\.agreement)
        agreements += (activePeriod?.agreementChanges ?? []).map(\.agreement)
        agreements += history.map(\.agreement)
        agreements += history.flatMap { ($0.agreementChanges ?? []).map(\.agreement) }
        agreements += history.flatMap { $0.calculation?.agreementSnapshots ?? [] }
        for revision in (activePeriod?.auditRevisions ?? [])
            + history.flatMap({ $0.auditRevisions ?? [] })
        {
            agreements.append(revision.agreement)
            agreements += (revision.agreementChanges ?? []).map(\.agreement)
            agreements += revision.calculation?.agreementSnapshots ?? []
        }
        var ids = Set(agreements.flatMap(\.sources).compactMap(\.documentID))
        if let id = setupDraft?.sourceDocumentID { ids.insert(id) }
        ids.formUnion((setupDraft?.additionalSources ?? []).compactMap(\.documentID))
        let benefits =
            (benefitAudits ?? []).flatMap { $0.revisions.map(\.input) }
            + [benefitAuditDraft].compactMap { $0 }
        ids.formUnion(benefits.flatMap(\.segments).flatMap(\.sources).compactMap(\.documentID))
        return ids
    }
}
