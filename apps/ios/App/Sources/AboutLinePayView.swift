import SwiftUI

struct AboutLinePayView: View {
    var body: some View {
        List {
            Section("Paycheck Audit") {
                Text("Check every paycheck.").font(.title2.bold())
                LabeledContent(
                    "Version",
                    value:
                        String(
                            localized:
                                "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"))"
                        )
                )
                Text(
                    String(
                        localized:
                            "Estimates expected pay from confirmed work and rules, then compares the paycheck facts you review. It is not payroll, legal advice, or an authority on your agreement."
                    )
                )
            }
            Section {
                ComparisonScopeView()
                Text(ComparisonScopeDisclosure.safeUse).font(.footnote)
            }
            Section {
                NavigationLink("Privacy policy") { LegalTextView(kind: .privacy) }
                NavigationLink("Terms of use") { LegalTextView(kind: .terms) }
                NavigationLink("Acknowledgements") { LegalTextView(kind: .acknowledgements) }
                NavigationLink("Support and data recovery") { LegalTextView(kind: .support) }
                Link("User Guide", destination: AppLinks.userGuide)
                    .accessibilityIdentifier("settings.user-guide")
                    .frame(minHeight: 44)
            }
        }.linePayCanvas().navigationTitle("About Paycheck Audit").navigationBarTitleDisplayMode(
            .inline)
    }
}

struct LegalTextView: View {
    enum Kind { case privacy, terms, acknowledgements, support }
    let kind: Kind
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(title).font(.title2.bold())
                Text(content).textSelection(.enabled)
                if kind == .terms,
                    let url = URL(
                        string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
                {
                    Link(
                        String(
                            localized:
                                "Apple Standard Licensed Application End User License Agreement"),
                        destination: url
                    ).frame(minHeight: 44)
                }
                if kind == .privacy {
                    Link("Open published privacy policy", destination: AppLinks.privacy).frame(
                        minHeight: 44)
                }
                if kind == .support {
                    Link("Open support website", destination: AppLinks.support).frame(minHeight: 44)
                }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }.linePayCanvas().navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
    private var title: String {
        switch kind {
        case .privacy: String(localized: "Privacy policy")
        case .terms: String(localized: "Terms of use")
        case .acknowledgements: String(localized: "Acknowledgements")
        case .support: String(localized: "Support and recovery")
        }
    }
    private var content: String {
        switch kind {
        case .privacy:
            String(
                localized:
                    "Paycheck Audit processes your work records, pay rules, original paystubs, OCR suggestions and confirmed audit facts on your device. It does not create a Paycheck Audit account or transmit these records to a Paycheck Audit server. No advertising, tracking or third-party analytics SDK is included.\n\nAnonymous usage statistics: unless you turn it off in Settings, the app sends app opens, how long you use the app, the app and iOS version, your language and a random install ID to our own Paycheck Audit server. They never include your pay, hours, employer, agreement or paystub content, are not linked to you, and are not used for tracking. The server derives an approximate country from the request and does not keep your IP address in its usage records. Turning the setting off stops sending and erases anything not yet sent.\n\nPurchases are processed by Apple. The app reads verified App Store entitlement information to unlock future audits; subscription entitlements are not part of data backups.\n\nSharing and backups are your choice. Saving to iCloud Drive or another Files provider transfers the selected file to that provider. Complete backups contain sensitive pay information. You can protect a manual backup with a password; without that protection, anyone who can open the file can read its contents. The app cannot recover a forgotten password. Use a private destination. iOS device backups follow your Apple and device settings.\n\nYou can remove originals while keeping confirmed figures, export records, or delete local data. Local deletion does not delete copies you previously exported and does not cancel an App Store subscription.\n\nSource websites open only when you choose their links. Those sites have their own privacy practices. Do not attach a paystub or complete backup to an initial support request. Start with a synthetic example. Any necessary sensitive submission needs a separately agreed handling process; voluntary sharing alone does not establish that process."
            )
        case .terms:
            String(
                localized:
                    "The app uses Apple's Standard Licensed Application End User License Agreement.\n\nPaycheck Audit's estimates depend on the work, agreement rules, paystub layout and values you confirm. Missing or unsupported rules and ambiguous statements can limit an audit. Review the evidence and discuss discrepancies with payroll or an appropriate adviser. A comparison is not a legal determination that money is owed.\n\nThe first comparable audit is free. Pro covers future paychecks; existing work, confirmed audits and worker-owned data remain accessible without an active subscription. Billing periods and localized prices are shown from the App Store. Subscriptions renew until cancelled through Apple subscription settings. Deleting the app or its local data does not cancel a subscription."
            )
        case .acknowledgements:
            String(
                localized:
                    "Built with Swift, SwiftUI and Apple platform frameworks. The payroll domain is maintained as a separate local Swift package. No third-party tracking or advertising framework is included.\n\nXcodeGen and testing tools are development dependencies, not runtime services. Apple and framework names belong to their respective owners. Paycheck Audit is not affiliated with, endorsed by or an authority for a union, employer or payroll provider."
            )
        case .support:
            String(
                localized:
                    "Keep your saved data until a problem is understood. From Settings, create a complete backup when the app can read your records. If data cannot be opened, export the recovery file before choosing a destructive reset or replacement restore.\n\nFor an incorrect amount, note the app version, pay-period timezone, rule version, work facts and exact comparison. Use synthetic or redacted examples when contacting support. Never include Social Security numbers, bank details or employer credentials.\n\nDo not attach a paystub or complete backup to an initial request. Avoid coworkers' identifiers and operational information. The publisher cannot retrieve records that you have not sent from your device.\n\nUsing the app does not extend any filing or grievance deadline. Support explains inputs and calculations, not legal entitlement or employer liability. Use the app away from active electrical work and driving.\n\nOpen the support website below for the publisher's current contact and recovery guidance."
            )
        }
    }
}
