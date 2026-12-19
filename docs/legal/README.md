# Legal-risk remediation: controls, evidence and ownership

This is the implementation companion to the dated [legal review](../legal.md), not a customer contract, counsel opinion or release approval. Every original finding has its own issue. **A merged engineering safeguard does not close an external factual or professional-review gap.**

The shipping architecture remains local-first, no LinePaycheck account/backend, manual user-directed Files/iCloud backup, and native Apple commerce. Bundle ID remains `com.streamentry.linepay`. The release-control policy was written for US-only, manual release; since October 3, 2026 the app is sold in the U.S., Canada and Vietnam (see the October 4 status below); neither policy is a statement that all US wage laws are implemented.

**Status (October 25, 2026): worldwide distribution.** The owner explicitly requested availability in all countries. App Store Connect now reports all 175 current territories **AVAILABLE**; both existing Pro subscription plans have all 175 territories enabled and existing prices verified. [The dated receipt](../release/evidence/worldwide-availability-2026-10-25.md) records the exact source/build and readbacks. This activates the new-territory review trigger under #33; market review remains follow-up work. Distribution authorization is not counsel clearance or proof of local payroll-law coverage, and no blanket legal-risk acceptance is asserted. The October 5 US/CA/VN decisions below remain historical.

**V2 candidate encryption declaration review (October 17, 2026), pending release:** optional password-protected manual backups now call Apple OS CommonCrypto/CryptoKit. This triggers #32 review; the 1.0.5 declaration below is not new-version approval. [ADR 0015](../adr/0015-password-protected-manual-backups.md) records the format, limits, sources and engineering classification. The existing non-exempt-encryption flag remains NO for OS-only cryptography; no App Store questionnaire or declaration has been written or approved by the inventory update.

**Dated 2026-12-19, telemetry decision:** the owner chose first-party anonymous usage statistics on by default with a Settings switch ([ADR 0037](../adr/0037-first-party-usage-telemetry.md)). It reopens #22 (App Privacy) and #32 (new data flow) for the next build: change the App Store Connect label to Data Not Linked to You (Usage Data: Product Interaction; Identifiers: Device ID; not used to track) and complete the Google Play Data safety form (App activity: App interactions; Device or other IDs; collected, not shared, encrypted in transit) before submitting a build with configured telemetry. The Data Not Collected statements below are historical for 1.0.5. This is an engineering decision record, not an owner-reviewed label change; no store console was changed by this repository.

**V2 candidate privacy review (October 16, 2026), pending release:** local activity and manual diagnostics add no collector. The new voice-work draft requests microphone/speech permissions and processes temporary audio through on-device Speech only, with capability guards and no server fallback. This is a new permission/data-flow review trigger for #22; the 1.0.5 owner declaration below is not v2 approval. [ADR 0014](../adr/0014-on-device-voice-work-drafts.md) records the implementation and remaining physical-device/network evidence. The resource inventory records only the reviewed purpose-string changes; no App Store privacy response or legal issue has been changed or closed by that hash update.

**Status (October 5, 2026): owner decisions.** The owner confirmed the following in the working session on October 5, 2026. Each issue is closed with a comment that quotes the decision; any listed trigger reopens it.

- **#13, release path.** The **per-release waiver is the standing path**. Each release gets a receipt in `docs/release/evidence/` with the source commit, build, IPA SHA-256 and App Store Connect readbacks, and the owner's go-ahead in the session is the authorization. The `asc-api.py` preflight remains available and unchanged. Switching back to the preflight, or a release without a receipt, reopens #13.
- **#16, publisher and contact.** Cloudjet Solutions Pte. Ltd. is the publisher; it matches the App Store seller name read through the API. `lineman-privacy@runlumi.app` is monitored, and a test message reached it. A change of entity or inbox reopens #16.
- **#26, agreement packs.** No pack ships in 1.0.x; see the §7 non-applicability record. Adding a pack reopens #26.
- **#27, store assets and claims.** The owner approved the 1.0.5 screenshot set: real captures, `assets/store/`. Claims are mapped in [`claim-register.md`](claim-register.md). New screenshots or claims follow that register and its tests.
- **#30, audience.** The app is for adult working lineworkers and is not directed to children. The 4+ rating with no content descriptors, the Finance category and US/CA/VN distribution are correct (API readback, October 5). Child-directed marketing or a new audience reopens #30.
- **#17, privacy copy.** Closed on the evidence in the claim register. Store description, promotional text, screenshots, website and in-app copy were reviewed; no other store surfaces or ads exist.
- **#22, App Privacy.** The owner reviewed App Store Connect › App Privacy: **Data Not Collected**, correct for 1.0.5 (historical; superseded for builds with telemetry by the 2026-12-19 decision above). The app has no runtime SDKs, no tracking, an empty `PrivacyInfo.xcprivacy` (no collected data types, no tracking domains) and no required-reason API calls (source scan, October 5). A new SDK, data flow, required-reason API or backend reopens #22. `inventory.json` and the guardrails flag dependency and resource changes.
- **#23, support handling.** Only the owner reads `lineman-privacy@runlumi.app`. Support emails that contain pay details are deleted once the request is resolved. Users are never asked for SSNs, bank details, employer credentials or full backups, which matches the support SOP in §5. Adding staff, a helpdesk vendor or a retention change reopens #23.
- **#32, declarations and credentials.** The owner confirmed the declarations for 1.0.5: encryption-exempt (`ITSAppUsesNonExemptEncryption = NO`), `DOES_NOT_USE_THIRD_PARTY_CONTENT`, 4+ with no descriptors, and availability in the U.S., Canada and Vietnam. The App Store Connect API key (team App Manager) exists only in the owner's private backup and on the owner's Mac, never in Git, CI or issues. Adding encryption, CloudKit, tracking or a runtime SDK, or moving the key anywhere else, reopens #32.
- **#33, Canada and Vietnam.** The owner **accepts the risk** of selling in Canada and Vietnam without a formal market review (privacy and consumer law, GST/HST and VAT, French for Quebec, support). Any of these reopens #33 and triggers the review: the first complaint, dispute or regulator contact from either market; a French-language request; a new territory; or the annual check on October 5, 2027. Currency support is still not payroll or legal localization.

**Status (October 4, 2026):** LinePaycheck 1.0.1 and 1.0.3 shipped to the U.S. App Store; 1.0.4 (9) is in App Review and 1.0.5 (10) is in TestFlight. Release receipts with commit, IPA SHA-256 and App Store Connect readbacks are in [`docs/release/evidence/`](../release/evidence/). Three owner decisions changed the baseline this ledger assumed:

- **Markets (#33).** On October 3, 2026 the owner extended sales from the U.S. to **Canada and Vietnam**, with equalized prices and the annual seven-day trial in all three storefronts (see [pricing §11](../product/pricing.md)). This is the "new territory" trigger #33 describes. On October 5 the owner accepted the risk of selling there without the market review; the reopen triggers are recorded under the October 5 status.
- **Release-evidence gate (#13, #32).** 1.0.2 to 1.0.4 were submitted with the owner's explicit waiver of the `asc-api.py` evidence bundle; the waiver and the exact binaries are recorded in each release record. The gate itself is unchanged.
- **Storefront facts now verified (#16, #18).** Live `/support`, `/privacy` and `/terms` describe the shipping app and name the operator (Cloudjet Solutions Pte. Ltd.) and contact; both subscriptions are `APPROVED` with live prices and introductory offers read back through the API; the local StoreKit lifecycle suite passes on the self-hosted runner. A real eligible/ineligible purchase on a device is still unverified.

Engineering work for every LEGAL issue is merged; each open issue now waits on an owner, counsel or physical-device action and is labelled `owner-action`.

**Status (September 9, 2026):** The legal engineering line is merged into `origin/main` at `c2d422017740fc83d27a8c9a52ad3cb55520ef2c`. The relevant integration receipts are PR #57 (`79c5ed4a067276bd7c4388653e80ef1f98f44e7c`), PR #77 (`9a599f24b69df8d32ab3c6d976bdb2d3d92eca9b`), PR #78 (`6734e773755358ad2d240b83df7d22cebede5c82`), PR #79 (`3af21e9c11c9fdb9133499c8e7d7d5e4cebd5b8e`), PR #80 (`297e4a417da4dcd51df219a5752f211746f82fc6`), PR #81 (`431abfe6d3d8936817191cc77c00ea5766e1c57a`), PR #82 (`89293885d4fce8451a3bce86fda6447c768bedd2`), PR #83 (`3128ea33469a2d2218dccdbe75a10a5a8c56159c`), PR #84 (`8201c19e060fd19893a4a5de5f4c27b295ad8e3b`), and PR #86 (`c2d422017740fc83d27a8c9a52ad3cb55520ef2c`). PR #82 completes the safe later paycheck-review route for a closed period whose expected pay remains unresolved: confirmed facts are retained as explicitly `notComparable`, with no invented amount or reconciliation. PR #84/#86 harden iOS 18.5 UI evidence: the full two-test legal UI sequence passes locally after fixture-process isolation, Files-app teardown, scope-menu retries, and virtualization-safe lookups. The post-merge full run `34271113219` executed all portable/native work but failed only the pre-PR #86 suite-sequencing scope journey; its failure is the evidence addressed by PR #86. Offline controls and Pages pass. Hosted-account billing/spending-limit failures remain tracked separately in #37. These receipts do not constitute storefront, counsel, publisher, physical-device, provider, or external-ownership approval.

## 1. Work register

Engineering changes are reviewed in [PR #34](https://github.com/streamentry/linepay/pull/34), [PR #57](https://github.com/streamentry/linepay/pull/57), and the subsequent native/CI integration PRs [#77–#82](https://github.com/streamentry/linepay/pulls?q=is%3Apr+is%3Amerged+77..82). Read the dated receipts before treating native changes as verified or merged. Each row below is an implementation/closure map, **not a claim that all checkboxes on the issue are complete**.

| Finding / issue | Repository control or fix | Evidence still required to close the original issue |
|---|---|---|
| [LEGAL-01 / #13](https://github.com/streamentry/linepay/issues/13) | Source/build-bound release preflight; API submission guard | Actual selected Apple binary, review/release mode, storefront and owner authorization |
| [LEGAL-02 / #14](https://github.com/streamentry/linepay/issues/14) | Shared supported/unsupported disclosure in setup, results, About and PDFs; regression cases | Native acceptance and worker comprehension; expert scope review for agreement claims |
| [LEGAL-03 / #15](https://github.com/streamentry/linepay/issues/15) | Exhaustive three-scope consent with frozen-zone date and correction preview | Passing native tests and rendered confirmation states |
| [LEGAL-04 / #16](https://github.com/streamentry/linepay/issues/16) | Required policy/support snapshots and publisher/contact fields | Real live pages, exact legal entity and monitored contact verification |
| [LEGAL-05 / #17](https://github.com/streamentry/linepay/issues/17) | Correct current reusable privacy copy; CI scans active copy, not historical audits | Website, App Store assets, advertisements and support copy review |
| [LEGAL-06 / #18](https://github.com/streamentry/linepay/issues/18) | Product IDs/statuses bound to release; free audit separate from trial | Actual eligible/ineligible storefront transactions and continuing saved-record access |
| [LEGAL-07 / #19](https://github.com/streamentry/linepay/issues/19) | Commerce responsibility matrix below; attributable release review | Counsel/account-holder review of actual platform and applicable state obligations |
| [LEGAL-08 / #20](https://github.com/streamentry/linepay/issues/20) | Minimized default PDF, explicit source-detail opt-in, exact-byte preview/share and cleanup controls | Native PDF/text, preview, cancellation and recipient-flow checks |
| [LEGAL-09 / #21](https://github.com/streamentry/linepay/issues/21) | Scoped temporary-file deletion; sharing lifetime checks; threat decisions below | Two real devices/iCloud/provider failures and actual protection behavior |
| [LEGAL-10 / #22](https://github.com/streamentry/linepay/issues/22) | Hashed resources/dependency inventory; source-bound privacy review | Built privacy report, actual website/support/vendor flows and owner declaration |
| [LEGAL-11 / #23](https://github.com/streamentry/linepay/issues/23) | Minimum-data support procedure and issue template; safer bundled wording | Adopted owner, monitored system, access controls and actual retention settings |
| [LEGAL-12 / #24](https://github.com/streamentry/linepay/issues/24) | Mandatory brand review evidence; preserve installed identity | Actual trademark clearance and founder residual-risk decision |
| [LEGAL-13 / #25](https://github.com/streamentry/linepay/issues/25) | Dependency/asset fingerprint and chain-of-title checklist | Actual contributor agreements, current asset provenance and distribution-license review |
| [LEGAL-14 / #26](https://github.com/streamentry/linepay/issues/26) | Pack rights/coverage gate; no-pack non-applicability must be reasoned and reviewed | Rights, payroll scope and reviewer evidence for each shipped named pack |
| [LEGAL-15 / #27](https://github.com/streamentry/linepay/issues/27) | Current claims table and build-bound actual screenshot checks | Store-selected captures and substantiation/permission for public claims/testimonials |
| [LEGAL-16 / #28](https://github.com/streamentry/linepay/issues/28) | Standard EULA retained; separate terms-review evidence | Actual publisher/consumer-counsel review, not invented clauses or approvals |
| [LEGAL-17 / #29](https://github.com/streamentry/linepay/issues/29) | Non-adjudicative results/reports, deadline warning and support boundaries | Native/export checks and adopted support/marketing practice |
| [LEGAL-18 / #30](https://github.com/streamentry/linepay/issues/30) | Safe-use and minimum-sharing wording; no blanket employer-permission or DOB demand | Audience, store rating and actual marketing alignment |
| [LEGAL-19 / #31](https://github.com/streamentry/linepay/issues/31) | Changed-flow UI acceptance tests and precise evidence matrix | Physical VoiceOver, focus, largest-text and field-use evidence for advertised features |
| [LEGAL-20 / #32](https://github.com/streamentry/linepay/issues/32) | Owner-controlled request/body approvals before authenticated writes | Actual compliance declarations and credential-custody review |
| [LEGAL-21 / #33](https://github.com/streamentry/linepay/issues/33) | Scope-change triggers, current inventory and market gate | Approved actual market/processing map and operating decisions |

Do not add `Closes #13`–`#33` wholesale to a PR. Close an issue only when its own acceptance evidence exists; otherwise comment with the implemented control, test receipt and remaining owner action. Do not call an infrastructure failure a passing test or lower the test bar to get a merge.

### Acceptance evidence ledger

This is the durable issue-to-evidence register. `Pending` means the original issue stays open.

| Issue | Remaining acceptance | Responsible role | Regression / fix evidence | Native / UI evidence | Merge state | External blocker |
|---|---|---|---|---|---|---|
| #13 | **Closed Oct 5, 2026**: per-release waiver with receipt is the standing path (owner decision) | Release owner | PR #35 release guards | Local tooling only | PR #35 merged | Apple readback and owner authorization |
| #14 | Native disclosure and comprehension | Product + qualified reviewer | `LegalRegressionTests`; PR #34/#57 and current `main` | Exact-head native receipt `34263817878` covers legal regressions; comprehension remains unverified | PR #57 and follow-ups merged | Worker and expert review |
| #15 | Three scopes, dates, cancellation, large text | iOS owner | `LegalConsentAndReportTests`, `NoOpenPeriodRuleTests`; PR #34/#57 | Exact-head targeted-native receipt `34263817878`; broad iOS receipt still separate | PR #57 and follow-ups merged | Rendered/user acceptance |
| #16 | **Closed Oct 5, 2026**: live pages verified; owner confirmed entity and monitored inbox | Publisher | Release snapshot guards | Not applicable | Controls merged | Publisher facts and live support test |
| #17 | **Closed Oct 5, 2026**: store, website, in-app and support copy reviewed (`claim-register.md`) | Publisher | Copy scanner | Not applicable | Controls merged | Actual store/ads/support inventory |
| #18 | Live purchase lifecycle and saved-record access | Commerce owner | StoreKit lifecycle tests | Simulator is not storefront proof | Controls merged | App Store products and sandbox transactions |
| #19 | Applicable consumer obligations | Publisher + counsel | Responsibility matrix | Not applicable | Controls merged | Attributable legal review |
| #20 | PDF, preview, native share and receiver handoff | iOS owner | `LegalRegressionTests`, `ReportShareSessionTests`, `ReportTransferTests`; PR #34/#57 | Exact-head targeted-native receipt `34263817878`; receiver/provider behavior remains unverified | PR #57 and follow-ups merged | Receiver/provider acceptance |
| #21 | Two-device/provider/protection behavior | Security owner | Temporary-export and share-session tests; PR #34 | Simulator evidence only | PR #34 merged | Physical devices and iCloud/provider failures |
| #22 | **Closed Oct 5, 2026**: owner reviewed the Data Not Collected label for 1.0.5; **reopen for the first telemetry build (ADR 0037, Dec 19, 2026)** | Privacy owner | Inventory/hash guards | Local manifest validation only | Controls merged | Actual vendor/web/support review and signoff |
| #23 | **Closed Oct 5, 2026**: owner-only inbox; pay-detail emails deleted when resolved | Support owner | Support procedure checks | Not applicable | Controls merged | Monitored channel, access and retention settings |
| #24 | Trademark clearance and residual-risk decision | Founder + qualified counsel | Brand evidence gate | Not applicable | Controls merged | Search, recommendation and founder decision |
| #25 | Chain of title and distribution licenses | Publisher | Provenance/dependency inventory | Not applicable | Controls merged | Agreements, asset ownership and license review |
| #26 | **Closed Oct 5, 2026**: no packs ship in 1.0.x (§7 record, owner confirmed) | Content owner | Pack gate | Not applicable | Controls merged | Per-pack evidence or reviewed non-applicability |
| #27 | **Closed Oct 5, 2026**: real 1.0.5 captures owner-approved; claims registered | Marketing + release owner | Screenshot/claims gate; `test_store_screenshots.py` | `testStoreScreenshotsFromSamplePaycheck` captures (PR #109) | Controls merged | Store-selected captures and permissions |
| #28 | Publisher/consumer terms approval | Publisher + counsel | Terms evidence gate | Not applicable | Controls merged | Attributable approval |
| #29 | Native wording plus adopted support/marketing practice | Product + support owner | Legal report/UI regressions; PR #34/#57 | Exact-head targeted-native receipt `34263817878`; operational adoption remains unverified | Controls merged | Operational adoption |
| #30 | **Closed Oct 5, 2026**: owner confirmed adult-worker audience and 4+ rating | Product owner | Legal UI regressions; PR #34/#57 | Exact-head targeted-native receipt `34263817878`; store/marketing alignment remains unverified | Controls merged | Store rating and marketing alignment |
| #31 | Focus, VoiceOver, text sizes and device evidence | Accessibility QA | `LegalJourneyTests`; PR #34/#57/#84/#86 | iOS 18.5 full two-test legal UI sequence passes after PR #86; physical VoiceOver/device acceptance remains open | Controls merged through PR #86 | Physical VoiceOver/device acceptance |
| #32 | **Closed Oct 5, 2026**: owner confirmed 1.0.5 declarations and key custody | Release owner | Authenticated-write guards | Not applicable | Controls merged | Binary-specific declarations and owner review |
| #33 | **Closed Oct 5, 2026**: owner accepted CA/VN risk; reopen triggers recorded | Founder + qualified advisers | Scope-change guards | Not applicable | Controls merged | Entity, location, tax/privacy/commercial decisions |
| #37 | Hosted jobs execute and retain artifacts | GitHub account owner | Earlier hosted attempts failed before steps; authorized self-hosted targeted-native run `34263817878` passed; full run `34271113219` executed and retained artifacts but failed the pre-PR #86 scope-sequencing journey | Focused artifacts are inspectable; PR #86 fixes the observed suite failure and needs a fresh full run | Open | Repair hosted account Billing/Plans or rerun the exact post-PR #86 head on the authorized runner, then retain full artifacts |

## 2. Development checks versus release approval

```bash
# Safe, offline ordinary-CI checks. No secrets, Apple account or approvals required.
python3 -m unittest discover -s scripts/tests -v
python3 scripts/legal_guardrails.py check

# Explicit inventory update AFTER reviewing changed resources/dependencies.
python3 scripts/legal_guardrails.py inventory > /tmp/reviewed-inventory.json
# Review its diff against docs/legal/inventory.json; do not auto-approve it in CI.

# External evidence is private, retained outside Git; use the exact clean candidate checkout.
python3 scripts/legal_guardrails.py release --stage submission --evidence /private/release/evidence.json
python3 scripts/legal_guardrails.py release --stage distribution --evidence /private/release/evidence.json
```

The preflight requires a full source SHA, clean checkout, actual IPA hash/embedded bundle-version-build identity, selected Apple build, recent storefront readback, manual release, US territory scope, both existing subscription products, live policy/support snapshots, actual build-bound screenshots, and review evidence for all 21 findings. Distribution requires approved products; submission accepts their documented pre-approval states. The controlling submission still needs appropriate product attachment and owner review.

All approval records must identify a reviewer, rationale, timezone-qualified date, source SHA and retained evidence with checksums. The release and individual source re-attestations are at most seven days old; storefront/page readbacks are at most 24 hours old. These are **internal freshness policies**, not statutory deadlines. Source changes invalidate approvals. Underlying long-lived legal advice can be referenced by a new attributable applicability review; do not invent a fresh counsel opinion.

Start from `release-evidence.template.json`, which is intentionally non-approving and cannot pass. Relative artifact paths are resolved inside its external evidence folder; traversal, absolute paths, symlinks, missing files, altered checksums, unknown findings and malformed fields fail closed. The IPA's identity is read from its embedded Info.plist, not merely the filename.

**What this cannot prove:** a JSON reviewer name is not an authenticated signature; a checksum is not proof of author, legal correctness or screenshot truth. The owner must check source-to-build provenance, actual account readbacks, counsel scope and evidence authenticity. The program enforces consistency and missing-evidence barriers, not legal clearance. A future signing/attestation service is not required for this small app.

### App Store Connect write boundary

`scripts/asc-api.py` stays GET-first. `--allow-write` alone is insufficient for other writes: provide `--release-evidence`, including `authorized_request` with exact method, path and SHA-256 of the reviewed JSON payload bytes. Unknown write endpoints default to the gate. Release requests require distribution evidence. Duplicate JSON fields are rejected before credentials/network access.

One narrow safety exception is an explicitly authorized PATCH of a single existing `appStoreVersions/<id>` whose entire payload changes only `releaseType` to `MANUAL`. This can prevent automatic release without pretending the product is already ready. It does not authorize submission, publishing, changing any other field, or using another endpoint. GET remains available. Other withdrawal workflows need the account holder's appropriate Apple workflow; do not broaden the exception by guesswork.

No request is made by the preflight itself. No release credentials, private keys, worker records, signed contracts or actual approval bundles belong in Git, tests or CI artifacts. An agent must still have the user's authorization for the specific external action.

## 3. Current approved engineering language (not an external publication receipt)

| Purpose | Allowed formulation / boundary |
|---|---|
| Privacy | Private by default. Calculations and paystub processing happen on your device. You choose whether to export or back up your records. No paycheck uploads to a LinePaycheck server. Anonymous usage statistics (app opens and how long you use the app; never pay, hours, employer or documents) go to our own server unless you turn them off in Settings. |
| Calculation | Expected pay from the supported rules and work facts the worker confirms. Do not imply full statutory weekly-overtime/regular-rate or every-CBA coverage. |
| Match | Only the stated gross basis and confirmed components were compared. A match is not certification of every legal entitlement. |
| Difference | Possible difference to review. Never automatically relabel it as recovered money or employer liability. |
| Rules | Worker-entered, referenced, or scoped/reviewed as actually evidenced. A source URL alone does not mean official/verified/endorsed. |
| Free and Pro | First complete comparable audit is free without enrolling in recurring billing. Existing records remain readable/exportable after Pro ends. |
| Trial | Eligible annual users receive the actual StoreKit introductory offer. Monthly is immediately paid. No eligible-offer claim while metadata is unknown. |
| Backup | Manual, user-directed Files/iCloud snapshot. Includes retained originals. Not password-encrypted by LinePaycheck; checksum detects damage, not authorship. |
| Sharing | Default report omits optional identity/source text but still contains sensitive amounts/dates/rules and is not anonymous. Preview the exact copy. |
| Screenshots | Actual release-candidate captures, consistent synthetic facts; concepts remain labelled concepts. |
| Accessibility | Name the exact supported feature/build/device evidence. No blanket ADA/fully-accessible/all-screens claim from code coverage. |

The active-copy scanner is deliberately narrow: app Swift strings and current pricing/marketing/store documents, including known canonical replacements. Historical audits, third-party quotations and legal problem examples are not silently rewritten. It catches common overclaims; it is not a language-understanding or advertising-law certification. New copy surfaces must be added to the review scope.

## 4. Commerce responsibility and operating record

| Topic | Platform control to verify | Publisher responsibility/evidence |
|---|---|---|
| Purchase/offer | Apple product metadata, eligibility and purchase confirmation | Correct in-app full price/frequency/trial wording; do not invent eligibility |
| Consent/receipt | Apple transaction/receipt/acknowledgement mechanisms | Verify what records the actual distribution arrangement supplies and what applicable law still requires |
| Renewal/price change | Apple's actual notice and subscription flows | Counsel-reviewed allocation of any residual notice/retention duties; no unsupported promise Apple handles everything |
| Cancel/restore/refund | Apple subscription settings, restore and refund process | Reachable routes without LinePaycheck login; accurate support explanations; never guarantee every refund outcome |
| Expiry/catalog failure | Verified current entitlement and unavailable-store behavior | Continue access to saved work, audits and exports; test independent of product-catalog success |

Keep seven-day annual intro-trial eligibility separate from first-audit sampling. Do not add email collection, a billing backend or a local-notification substitute without establishing a need. Use the primary sources in `docs/legal.md`; do not revive the vacated 2024 FTC rule as a binding nationwide requirement. Actual applicability and platform allocation remain counsel/account-holder work.

## 5. Minimum-data support and incident procedure

Before accepting real support records, the publisher must name the monitored channel, accountable owner, permitted staff/vendors, access controls and retention/deletion schedule. This document specifies the required procedure; it does not claim those external systems are configured.

1. Start with app/build version, relevant screen, steps, rule version, payroll timezone, and synthetic values. Never request a full backup, original paystub, SSN, bank details, employer credentials, coworkers' information or operational secrets by default.
2. Preserve the worker's original local data. Explain that support cannot retrieve records never sent from their device. Do not recommend destructive reset as the first response to a data problem.
3. If sensitive material is strictly necessary, first agree a minimum-data handling route with the privacy owner, actual access/retention controls and the worker. Voluntary sending alone is not that process. Do not paste it into GitHub, CI, advertising tools or coding-agent prompts.
4. For accidentally received sensitive material, restrict access, stop forwarding, notify the responsible owner, determine lawful retention/hold/deletion needs, and record the disposition without copying the data into the engineering issue.
5. For a suspected wrong amount or privacy leak, retain synthetic reproduction and the affected source/build mapping; correct the implementation and claims, add regression tests and use the release gate. Assess notification/remedy obligations with the appropriate advisers. Do not announce universal safety from a passing test.
6. Support explains inputs and calculations, not a worker's definitive legal entitlement. The app does not extend filing/grievance deadlines. Never automatically send accusations or legal demands to an employer.

Retention must be adopted in the real receiving system and communicated accurately. A proposed short retention period is not evidence of deletion. Do not erase the worker's own evidence or external provider backups while cleaning publisher-owned diagnostic copies.

## 6. Data-security decisions and acceptance

A default minimized report excludes original pages, notes and optional source identity. Including source details requires affirmative selection and a new preview. Preparing another version invalidates the old share permission. A fingerprint binds sharing to the prepared bytes; it is only an integrity check. Cleanup must not remove a file while a system activity is using it or follow a symlink to original evidence. Failed cleanup disables the stale share action and offers retry; deleting app-owned data never claims to delete provider copies or cancel billing.

Retained wage records use the existing local protection architecture. After-first-unlock protection is not an app lock on every screen lock. New Face ID requirements, blanket backup exclusion or password encryption are not silently introduced here. Shared-device, app-switcher, file-provider and lost-device behavior still require an explicit threat decision and device tests. Do not promise forensic flash erasure, anonymous reports, authenticated backups or guaranteed upload completion.

| Acceptance area | Required actual receipt |
|---|---|
| Three rule scopes | Small and large text, frozen timezone/date, correction amounts, cancel and failed save |
| Matched and differing audits | Visible scope before interpreting a result; supported/not-supported disclosure and unchanged saved verdict |
| PDF | Extracted text free of default-private sentinel fields; opted-in copy labelled; current/history/revision routes |
| Preview/share | Correct file, option-change invalidation, failed load/export/cleanup, cancellation and activity completion |
| Backup | Two real devices with the same chosen Drive, completed upload/download/restore, missing/locked provider, replacement consent |
| Accessibility | VoiceOver labels/order/focus/errors, largest text, contrast/appearance, reachable cancellation and commerce controls |
| Commerce | Local StoreKit scenarios plus separately recorded actual eligible/ineligible storefront behavior |

Source inspection and view-body tests are useful but do not satisfy physical-device rows. Capture synthetic data only.

## 7. Ownership, licenses, assets and agreement packs

`inventory.json` records mechanical hashes of Xcode dependency declarations, resolved packages, Info.plist and shipped resource inputs. It is not ownership approval. Changed inputs fail the ordinary check until reviewed; source changes also invalidate release attestations.

Current reviewed remote package: ViewInspector at `f110d97d84f7a3a2fe89b897d63c814c538f695e`, test-target-only, MIT (copyright 2019 Alexey), as recorded from its pinned upstream LICENSE in the legal review. Preserve applicable upstream notices in development copies. Verify what is actually distributed; do not claim a test-only package ships in the app or add a runtime attribution service merely for appearance.

The founder must retain a private chain of title for code contributors, current logo inputs, generated/copied assets and any licensed material. User selection of a logo is not proof of ownership. A private proprietary repo does not need an unrequested open-source license. Do not invent assignments or exclusivity over third-party content.

Trademark clearance covers LinePaycheck/LinePay variants, icon and related uses in actual territories. It needs a real professional recommendation and founder decision, not domain availability or this document. Preserve the installed bundle ID unless its migration is explicitly authorized.

Before a named agreement pack ships, require rights/legal basis, employer/local/classification applicability, effective dates/amendments, covered/excluded provisions, reviewer and version-change process. Public availability is not permission to copy all protected expression. A no-pack launch can use a reasoned reviewed non-applicability record. Synthetic tests must never silently become official rates.

**Non-applicability record, 1.0.x (October 5, 2026, #26).** No named agreement pack, preset or rate table ships. Shipped resources are only `Assets.xcassets`, `Localizable.xcstrings` and `PrivacyInfo.xcprivacy`. The app and domain sources name no union, local, employer or agreement. Every rule value is entered by the worker, and the store and test fixtures are labelled synthetic. `inventory.json` hashes `apps/ios/App/Resources/**/*`, so any added resource fails `legal_guardrails.py check` until reviewed. Adding a pack reopens LEGAL-14 and needs the rights, scope and reviewer fields above first.

## 8. Change triggers and external approval

Re-evaluate the corresponding issues before adding territories, payroll-law coverage, named packs, accounts/cloud sync, third-party analytics/ad-tech or any telemetry beyond ADR 0037, support vendors, new runtime SDKs/encryption, employer processing, credit/fund movement, legal representation or child-directed marketing. Currency conversion alone does not localize payroll law. Never send wage/union/paystub/discrepancy data as advertising events.

The founder/account holder owns the actual entity, operating-location, tax/settlement, support and compliance declarations. Consumer counsel reviews EULA/supplements and mandatory remedies; no blanket no-refund, unreviewed arbitration or access-to-records waiver is added here. Scope of GDPR/PDPA/CCPA and other regimes follows the actual facts, not a guessed company suffix. Insurance can be considered with a broker; no policy purchase or claim of coverage is made.

Known external limitations must remain visible: live App Store readback, published-site verification, exact publisher/contacts, real support adoption, trademark/ownership/counsel approvals and physical-device tests. Neither this file nor GitHub issue closure may impersonate that evidence.
