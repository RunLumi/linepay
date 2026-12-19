# User-guide source coverage

The original full-site content review was completed **2026-09-06** against `streamentry/linepay` main commit **fdf323e8e370bf50c93fb5596ffac542c58f31dd**. It is now known to be stale for several later user-visible changes; issue #60 owns the complete release-candidate re-review and issue #64 owns a machine-checkable freshness contract.

Targeted legal/help refresh **2026-09-07** was performed against the integrated candidate at `519f81e1b7926bd3c990b3b4159dc54e2e74b4a3` (tree `4cdb5bcb3e17ec327799cc4597c4968550001be2`), with the large-text app-link assertion stabilized in `edda6f9`. It covers only changing-rules/pay-profile, evidence-and-reports, support, and the in-app User Guide link. The full-site review remains pending under #60; this entry is not a release-wide freshness attestation.

The follow-up application candidate `5c51fdef140eb2835d05760e1f113c44aa1bb6a0` was used as the source context for targeted guide corrections covering the first-run onboarding route, Apple/local-data billing wording, and unresolved-calculation period closure guidance. The latest guide-content tree is `2208a970238531bb9490d06ae30939c938917f10` (a guide-only follow-up commit); Hugo static checks, CSS fixtures, and browser smoke passed on this content. These are narrow issue-#60 fixes, not a complete review of all 20 guides; the full-site candidate source map and manual walkthrough remain pending.

For issue #40, the **Recording work**, related **Troubleshooting**, and **Glossary** Repeat Shift guidance was separately re-reviewed on **2026-09-06** against the merged `d05428e34103088dd85179ad39c74b904df10061` implementation. This partial review does not relabel the rest of the site as current.

For issue #41, the **Recording work**, **Overtime, callouts, and per diem**, and **Supported rules** callout-event guidance was separately re-reviewed on **2026-09-07** against the `fix/41-callout-event-identity` candidate based on main `87410ba1494c49ae583ffeb1e329f4b7aeac08ba` plus the issue-#41 changes. This is a source/contract review only; it does not claim hosted native execution while #37 remains unresolved.

For issue #69, the **Pay rules** and **Supported rules** weekly-review guidance was re-reviewed on **2026-09-06** against the `weekly-review-error-copy` candidate based on main **dcd23bc6f9121cad29b43cd42a3b8e78e45ccf0e** plus the issue-#69 changes. This partial review covers the restricted weekly regular-rate instructions and failure wording only; the full-site freshness review remains owned by #60/#64.

For issue #44, the **Pay periods**, **History**, and **Troubleshooting** guidance was re-reviewed on **2026-09-09** against the merged #82/#81 implementation on main `a0479466e8f0c0b27f84535ce52162dd374ad8c3`. This targeted review covers unresolved-period closure, frozen-history review, later paycheck facts, retry, backup wording, and next-period independence; it is not a release-wide freshness attestation.

For LinePaycheck **1.0.4–1.0.5**, the **Getting started**, **Pay profile**, **Pay rules**, **Supported rules**, **Pro and billing**, **Troubleshooting** and **Glossary** guidance was re-reviewed on **2026-10-04** against main `3cc0093` plus the issue-#67 change: pay currency (USD/CAD/VND) chosen at setup and fixed per profile, region decimal entry (`58,40`, whole-đồng amounts), U.S./Canada/Vietnam storefronts with local prices, the dated trial timeline and opt-in reminder, and the weekly review staying separate from Expected wages and keeping the audit open past 40 hours. The footer review date was updated to match. A full label sweep followed on the same date: every bolded UI label in all 20 guides was checked against the app and domain sources, and 26 labels renamed by the September 30 whole-app review were corrected (for example **Your first shift**, **Add a shift**, **Compare with expected pay**, **Save without comparing**, **My work log covers this whole pay period**, **Paycheck result**, **Line by line**, **Prepare a report to share**, **View that shift**, **Weekly overtime review**). With the content changes above, this is the full-site review #60 asked for at LinePaycheck 1.0.5; [`source-review.json`](source-review.json) records the reviewed sources.

Targeted privacy refresh **2026-12-19** (ADR 0037, `docs/adr/0037-first-party-usage-telemetry.md`): the **Control your data and original documents** guide now states that the app sends anonymous usage statistics (app opens, session length, app/iOS version, language, random install ID) to LinePaycheck's own server unless **Share anonymous usage statistics** is turned off in Settings, and that the device-local activity ledger is never sent anywhere. Source: `SettingsView.swift`, `AboutLinePayView.swift`, `LocalDiagnosticsView.swift` and the `LinePayTelemetry` package. Partial review only; it does not relabel the rest of the site as current.

## Source map

Paths below are relative to the repository root. These notes are outside `content/` and are not published.

| Public guides | Primary implementation / contract |
| --- | --- |
| Get started; pay profile | `apps/ios/App/Sources/OnboardingFlowView.swift`, `PayProfileSetupView.swift`, `TodayView.swift` |
| Work periods; history | `PayLedgerView.swift`, `HistoryView.swift`, `AppSession.swift`, `SettingsView.swift`, `AppState.swift`, `AppStateValidation.swift`; `UnresolvedPeriodLifecycleTests.swift` |
| Recording work | `AddWorkView.swift`, `CalloutEntryWorkflow.swift`, `RepeatWorkView.swift`, `RepeatWorkDraft.swift`, `TodayView.swift`; domain `apps/ios/Packages/LinePayDomain/Sources/LinePayDomain/WorkTemplate.swift`; app regressions in `CalloutEntryWorkflowTests.swift` / `RepeatWorkDraftTests.swift` and domain `ProductBoundaryTests.swift` |
| Pay rules; weekly review; dated changes; expected pay | `PayProfileSetupView.swift`, `PayLedgerView.swift`, `WeeklyOvertimeReviewView.swift`, `AuditDetailView.swift`; domain `PayCalculator.swift`, `AgreementTimeline.swift`, `WeeklyRegularRate.swift`, `WeeklyRecordedWork.swift`, `PaycheckAssessment.swift`; root `AGENTS.md` |
| Imports; confirmation; layouts | `PaystubImportView.swift` (includes the review and field-editor views); domain `PaycheckAssessment.swift` |
| Audit results; evidence; reports | `AuditDetailView.swift`, `AuditStatusView.swift`, `PaycheckResolutionView.swift`, `PaycheckResolution.swift`, `ReconciliationReportExporter.swift`, `ReportSharingView.swift`, `AppState.swift`, `AppStateValidation.swift`, domain `PaycheckAssessment.swift` |
| Backup; data; deletion | `BackupRestoreView.swift`, `BackupArchive.swift`, `BackupStateMapping.swift`, `BackupIO.swift`, `AppSession.swift`, `SettingsView.swift`, `HistoryView.swift` |
| Portable financial transfer; frozen imported evidence; explicit adoption | `PortableStateMapping.swift`, `NativePortableStateWriter.swift`, `PortableReceiptEvidenceView.swift`, `PortableAdoptionSetupView.swift`, `PayProfileSetupView.swift`; shared portable-state contract reviewed as a boundary, not runtime evidence |
| Pro and billing | `SubscriptionStore.swift`, `SettingsView.swift`, `AuditDetailView.swift`, `docs/pricing.md` |
| Support addresses | `apps/ios/App/Sources/AppLinks.swift` |

The machine-readable form of this map is [`source-review.json`](source-review.json). `scripts/check-freshness.py` fails when a tracked source changes without updating that record; see #64.
| Visual language | `DESIGN.md` revision 2.0; semantic implementation must be rechecked on the exact release candidate |

## Important reconciliation decisions

- Current UI is a four-step setup, not the older single-form onboarding draft.
- Current Release code enables commerce. The guide does not repeat the obsolete disabled-commerce statement, and does not infer successful live purchase validation from a flag.
- The pricing contract now includes an eligible seven-day Annual offer. This supersedes the earlier no-calendar-trial discussion; actual StoreKit metadata/eligibility and purchase-sheet prices govern the user's offer.
- The app explicitly keeps existing records and exports available without Pro. Do not turn the older pricing feature list into a restriction on reading/exporting saved data.
- Expected wages and per diem are separate. Paystub gross basis and complete-work confirmation are required for a comparable full-paycheck result.
- A completed period whose expected pay cannot be calculated safely can close for later review. Its frozen work, rules, and nonempty calculation issue remain in History; a later paycheck can be recorded as **Unable to verify** without inventing expected pay or consuming the Free audit. Retry uses only that period's frozen facts.
- The weekly regular-rate review is a restricted complete-workweek estimate. It requires explicit profile applicability and complete-week confirmation; it does not establish state, CBA, public-agency, exemption, or universal statutory coverage.
- Late-arriving paychecks and audit revisions exist in current History. They are not described as missing features.
- Current statuses are `No difference within compared items`, `No difference within compared items: gross total only`, `Unable to verify`, `Possible difference: paystub is lower`, `Possible difference: paystub is higher`, `Needs review`, and `Not compared yet`, with `Awaiting paycheck` as a history/workflow state.
- Numeric guidance follows the field UI: amounts use the iPhone region's decimal separator (`58.40` or `58,40`), a lone `58.40` is accepted in comma regions, and whole-đồng amounts take no decimals. Money is in the profile's fixed pay currency (USD, CAD or VND).
- `New rules from a date` is described using the explicit dated-timeline contract. The complete rule-change UX is tracked separately and must be re-reviewed under #15/#60.
- Backup is manual, not live sync, and replaces rather than merges. The v2 candidate offers optional password protection for complete native backups and requires protection for separate portable financial transfers. Restore Purchases is separate. JSON/PDF exports and portable transfers are not complete native backups.
- Repeat Shift copies payroll-local wall-clock facts for the shift and every recorded break. A repeated DST fold requires an explicit occurrence choice; a nonexistent local time requires manual fact review; unresolved copies cannot be saved. The ordinary Add Work editor no longer owns a template-copy API.
- Callout iOS 1.0 uses **one saved Callout row per confirmed physical callout event**. Adjacent continuation is explicitly merged; a separate adjacent event requires explicit confirmation. The row count itself must not silently decide a minimum entitlement, and legacy rows without event identity remain reviewable rather than auto-grouped.
- Do not claim source verification, universal agreement coverage, tax treatment, legally owed wages, or a recovery amount. All numerical examples are synthetic and their arithmetic is checked.

## Maintenance gate

`scripts/check-freshness.py` enforces the first step mechanically: it runs in `scripts/check.sh` and in the repository script tests (so in the iOS gate and `agent-verify.sh quick`). When it reports a tracked source as changed, re-review the mapped guides, then run `python3 user-guide/scripts/check-freshness.py --record`; for a change that alters no public instruction, set that entry's `disposition` to `reviewed-no-guide-change` with a `reason` instead. Bump `reviewedOn`, `appVersion` and the `reviewed` footer in `hugo.toml` together.

For each release, review changed visible labels, rule shapes, audit prerequisites, scope language, data-deletion/restore behavior, billing copy, Repeat Shift time semantics, weekly review behavior, and callout event/guarantee semantics against these guides. Update the full-site reviewed date/commit only after that complete review. Add real screenshots only from a verified build and synthetic fixtures, with build/device provenance; do not publish generated app mockups as product captures. Help screenshots live in `assets/screenshots/`, are placed with the `screenshot` shortcode, and need a complete provenance entry in `data/screenshots.json` (app commit and version, iOS, device, appearance, text size, locale, synthetic fixture, source test and attachment, alt text); `scripts/check-screenshots.py` and the build enforce this. They are taken from the UI journeys' named `capture(...)` attachments, never from `assets/app-stores/concepts/`. When the freshness check flags a source mapped to a guide that shows a screenshot, re-capture it from the same journey.

No public guide exports this source map, root AGENTS.md, internal docs, private repository links, or code snapshots. Hosting URLs and screenshots in QA artifacts are website test data only.

V2 paycycle review (2026-10-16, release pending): `PayPeriodSchedule.swift` and `PayProfileSetupView.swift` add explicit twice-monthly calendar periods. Updated pay-profile and getting-started; reviewed pay-rules and changing-rules without further changes.

V2 follow-up review (2026-10-16, release pending): `AuditDetailView.swift`, `PaycheckResolutionView.swift`, `PaycheckResolution.swift` and `ReportSharingView.swift` inform audit-results and evidence-and-reports. Follow-up notes are local, revision-bound, and excluded from reports unless opted in.

Targeted native follow-up extension (October 19, 2026): a worker can associate a note with one
monetary comparison from the exact saved paycheck revision or keep it paycheck-level. The
comparison label is included only with the separate follow-up-history report opt-in. Old notes
remain paycheck-level. Updated audit-results, evidence-and-reports and backup guidance; no
employer receipt, correction or recovery is inferred. Full-site release-candidate review remains
pending.

V2 OCR evidence review (2026-10-16, release pending): `OCRFieldProvenanceView.swift`, `PaystubImportView.swift`, and `PaystubTextParser.swift` inform confirming-fields. Re-reviewed importing-paychecks and paystub-layouts; their steps and scope remain unchanged. Recognition scores do not establish correctness.

V2 agreement review (2026-10-16, release pending): local agreement import, saved candidate review, exact-file page citations, rule editor handoff and backup metadata were reviewed against getting-started, pay-profile, evidence-and-reports, privacy-and-deletion and backup-and-restore. Source metadata passed through existing ledger/history screens without changing expected-pay or work-entry instructions. No source rights, legal applicability or broad extraction-accuracy claim is made.

V2 benefits review (2026-10-16, release pending): reviewed the fund/period editor, immutable revisions, statement originals, exact calculation breakdown, report opt-ins and backup mapping against the new benefits guide and the affected backup, privacy, history and report guides. Employer contributions remain separate from wages, allowances and employee deductions; no fund eligibility or legal/project compliance is inferred. Existing Pro, Support, wage-report and work-entry instructions remain unchanged.


Native crew-draft candidate (October17,2026): `CrewRulesView.swift`, `CrewRuleFileIO.swift`,
`CrewRuleDraft.swift` and `CrewRuleWorkflowTests.swift` implement the proposed local exchange path.
Its internal behavior/evidence is recorded in `docs/adr/0023-native-crew-drafts-and-retained-adoption.md`.
Native App/runtime, Files-provider and visual acceptance is pending; no public crew instructions or
successful-release/transfer claim is added from SDK compilation. Review publication guidance after
those gates pass. Existing manual rule scopes, privacy/billing/support and benefits steps are unchanged.


October17 assessment-v4 candidate review: result/history/import/report/expected-pay guidance now
covers active legacy weekly re-review, retained frozen comparisons and Recorded verdict context.
Source and SDK checks do not prove native migration, rendering, PDF or VoiceOver behavior; no new
native screenshot was substituted for those missing receipts.


## October 24, 2026 screenshot refresh

Reviewed the actual 1.1.0 (15) first-shift, manual paystub review, scoped paycheck-result and default report-preparation screens using synthetic native-journey captures. The result image now shows “Possible difference: paystub is lower” and its gross-only limitations. Screenshot provenance records the actual source, device and runtime; these images do not establish App Store publication or physical-device acceptance. Crew-rule sharing remains explicitly unavailable in the 1.1.0 guide.

Targeted portable financial-state candidate review (October 22, 2026; release pending): reviewed
all 19 changed mapped sources individually, retaining their exact reviewed blobs/reasons in
`source-review.json`. Added canonical transfer inventory/writer, imported evidence/adoption and
backup-count mappings. Updated backup, history, profile, period, field review, audit, reports,
privacy, support, troubleshooting and supported limits. Portable export is password-required and
refuses the whole file when saved financial kinds cannot be represented; complete native backup
remains the fallback. Frozen source receipts are read-only and do not certify another engine or
legal coverage. Current-workspace rules and future defaults are separate; adoption's future-default
choice starts off. Imported pending weekly scope survives equal-gross native checks. No account,
sync, backend, physical-provider delivery or complete Android/web parity is claimed. Exact hourly
rate rendering, editor text-size cap removal, the wrapping Today work row and atomic StoreKit
billing-detail refresh were separately reviewed without claiming new commerce/accessibility proof.

The global October 4 full-site review date/version/footer remain the baseline because this is a
targeted candidate review, not a complete current-distribution walkthrough. Existing screenshots
predate the v3 copy and need real release-candidate recapture; no generated/relabelled image was
substituted. Native full gates, physical/VoiceOver, actual provider delivery and release acceptance
remain separate evidence.
