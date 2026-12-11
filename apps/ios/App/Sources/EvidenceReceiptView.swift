import LinePayDomain
import SwiftUI

struct EvidenceReceiptView: View {
    let component: PayComponent
    let agreement: AgreementSnapshot
    let work: [WorkEntry]
    var model: AppModel? = nil
    var body: some View {
        List {
            Section {
                PayAmount(
                    label: componentTitle(component), money: component.amount, prominent: true)
            }
            Section("Work facts") {
                if let entry = work.first(where: { $0.id == component.workIntervalID }) {
                    Text(workKindTitle(entry.interval.kind)).font(.headline)
                    Text(LinePayFormat.shiftTimes(entry.interval))
                    LabeledContent(
                        String(localized: "Actual work"),
                        value: LinePayFormat.workDuration(entry.interval.durationHours))
                    if let text = LinePayFormat.breakDuration(entry.interval) { Text(text) }
                    Text(
                        String(
                            localized:
                                "Payroll timezone: \(LinePayFormat.timeZoneName(entry.interval.timeZoneIdentifier))"
                        )
                    ).font(.footnote)
                    if !entry.note.isEmpty { Text(entry.note) }
                } else {
                    Text("Work date: \(LinePayFormat.localDate(component.localDate))")
                    Text("This amount applies to the worked date, not an invented extra shift.")
                        .font(.footnote)
                }
            }
            Section("Applied rule and arithmetic") {
                Text(component.explanation)
                if component.category == .calloutGuarantee, let rule = agreement.calloutMinimum {
                    LabeledContent(
                        "Minimum",
                        value: String(
                            localized:
                                "\(LinePayFormat.workDuration(rule.minimumHours)) paid equivalent"))
                    Text(
                        String(
                            localized:
                                "Actual clock time remains unchanged. The amount below is a derived top-up."
                        )
                    )
                    .font(.footnote)
                }
                if let hours = component.hours, component.multiplier != nil {
                    LabeledContent(
                        component.category == .calloutGuarantee
                            ? String(localized: "Additional paid equivalent")
                            : String(localized: "Worked time"),
                        value: LinePayFormat.workDuration(hours))
                    Text(componentFormula(component, fallbackRate: agreement.hourlyRate) ?? "")
                        .monospacedDigit().textSelection(.enabled)
                }
                LabeledContent("Rounded amount", value: LinePayFormat.money(component.amount))
                Text(
                    String(
                        localized:
                            "Rounded to \(agreement.rounding.scale) decimal places using this rule snapshot."
                    )
                )
                .font(.footnote)
            }
            Section("Rule evidence") {
                RuleSnapshotSummary(agreement: agreement)
                NavigationLink("Sources for this amount") {
                    RuleSourcesView(agreement: agreement, keys: component.ruleKeys, model: model)
                }
            }
        }
        .linePayCanvas()
        .navigationTitle("Why this amount?")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("ledger.evidence-receipt")
    }
}

struct RuleSnapshotSummary: View {
    let agreement: AgreementSnapshot
    var body: some View {
        LabeledContent("Profile", value: agreement.displayName)
        LabeledContent("Rule version", value: agreement.version)
        if let timestamp = agreement.confirmedEpochSeconds {
            Text(
                String(
                    localized:
                        "Confirmed by you: \(Date(timeIntervalSince1970: TimeInterval(timestamp)).formatted(date: .abbreviated, time: .shortened))"
                )
            )
            .font(.footnote)
        } else {
            Text("Worker-entered rules. No confirmation date was recorded for this older snapshot.")
                .font(.footnote)
        }
        if let notes = agreement.unsupportedRuleNotes, !notes.isEmpty {
            Label("Incomplete rule coverage", systemImage: "exclamationmark.triangle")
                .foregroundStyle(LinePayColor.review)
            Text(notes)
        }
    }
}

struct RuleSourcesView: View {
    let agreement: AgreementSnapshot
    var keys: [PayRuleKey]? = nil
    var model: AppModel? = nil
    var body: some View {
        List {
            if keys == nil {
                Section("Rules") { AgreementSummaryView(agreement: agreement) }
                    .labeledContentStyle(LinePayValueStyle())
            }
            Section("Snapshot") { RuleSnapshotSummary(agreement: agreement) }
            if let keys {
                Section("Applied rules") { ForEach(keys, id: \.self) { Text($0.title) } }
            }
            Section("Sources") {
                let relevant = agreement.sources.filter {
                    $0.ruleKey == nil || keys == nil || keys!.contains($0.ruleKey!)
                }
                if relevant.isEmpty {
                    Text("Rule confirmed by you; no source attached.")
                }
                ForEach(Array(relevant.enumerated()), id: \.offset) { _, source in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(source.title).font(.headline)
                        Text(
                            source.ruleKey?.title
                                ?? String(
                                    localized:
                                        "Agreement-level reference; not verified for each rule")
                        )
                        .font(.footnote).foregroundStyle(LinePayColor.textSecondary)
                        if let section = source.section { Text(section) }
                        if let quote = source.quotedText {
                            Text("Recorded source excerpt").font(.caption.weight(.semibold))
                            Text(quote).textSelection(.enabled)
                        }
                        if let documentID = source.documentID, let page = source.documentPage,
                            let model
                        {
                            NavigationLink("Open cited PDF page \(page + 1)") {
                                AgreementOriginalView(
                                    model: model, documentID: documentID, page: page,
                                    expectedSHA256: source.documentSHA256)
                            }
                            .accessibilityIdentifier("rules.open-agreement-source")
                        }
                        if let digest = source.documentSHA256 {
                            Text("Recorded PDF fingerprint: \(digest)")
                                .font(.caption.monospaced()).textSelection(.enabled)
                        }
                        if let url = AppModel.safeSourceURL(source.url) {
                            Link("Open source link", destination: url).frame(minHeight: 44)
                        }
                        Text(
                            String(
                                localized:
                                    "Added by you. LinePaycheck has not independently verified this source."
                            )
                        )
                        .font(.footnote)
                    }.padding(.vertical, 6)
                }
            }
        }
        .linePayCanvas()
        .navigationTitle(
            keys == nil
                ? String(localized: "Rules used")
                : String(localized: "Rule sources")
        )
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PayLedgerRows: View {
    let calculation: CalculationResult
    let agreement: AgreementSnapshot
    let work: [WorkEntry]
    var model: AppModel? = nil
    var body: some View {
        let dates = Array(Set(calculation.components.map(\.localDate))).sorted()
        ForEach(dates, id: \.self) { date in
            Section(LinePayFormat.localDate(date)) {
                ForEach(calculation.components.filter { $0.localDate == date }) { component in
                    NavigationLink {
                        EvidenceReceiptView(
                            component: component,
                            agreement: appliedSnapshot(
                                for: component, in: calculation, fallback: agreement), work: work,
                            model: model)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(componentTitle(component)).font(.headline)
                                Spacer(minLength: LinePaySpacing.compact)
                                Text(LinePayFormat.money(component.amount))
                                    .font(.headline).monospacedDigit()
                            }
                            if let formula = componentFormula(
                                component,
                                fallbackRate: appliedSnapshot(
                                    for: component, in: calculation, fallback: agreement
                                ).hourlyRate)
                            {
                                Text(formula).font(.subheadline).monospacedDigit()
                                    .foregroundStyle(LinePayColor.textSecondary)
                            }
                            if component.category == .calloutGuarantee {
                                Text("Paid-equivalent hours, not extra time worked")
                                    .font(.footnote)
                                    .foregroundStyle(LinePayColor.textSecondary)
                            }
                        }
                        .foregroundStyle(LinePayColor.textPrimary)
                        .padding(.vertical, 6)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
