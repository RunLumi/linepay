import XCTest

@MainActor
final class PaydayJourneyTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        // Each journey seeds a fresh synthetic store from its launch environment. Terminate any
        // previous app process first so a suite run cannot reuse an earlier fixture session.
        app = XCUIApplication()
        app.terminate()
        _ = app.wait(for: .notRunning, timeout: 10)
        XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp").terminate()
        XCUIDevice.shared.press(.home)
        XCUIDevice.shared.appearance = .light
    }

    func testFirstPaydayThenNextWorkAndDelayedPaycheck() throws {
        launch(commerce: true)
        capture("01-welcome")
        tap("onboarding.set-up-pay")
        let rate = app.textFields["pay-profile.hourly-rate"]
        XCTAssertTrue(rate.waitForExistence(timeout: 10))
        rate.tap()
        rate.typeText("50")
        dismissKeyboard()
        capture("02-pay-basics")
        advanceSetupStep(to: "Step 2 of 4")
        capture("03-pay-period")
        advanceSetupStep(to: "Step 3 of 4")
        capture("04-optional-rules")
        advanceSetupStep(to: "Step 4 of 4")
        capture("05-confirm-rules")
        tapSetupSave()
        let addWork = app.buttons["activation.add-work"]
        scrollTo(addWork)
        XCTAssertTrue(addWork.waitForExistence(timeout: 10))
        capture("07-first-work")
        tap("activation.add-work")
        capture("09-add-work")
        tap("work.save")
        XCTAssertTrue(app.staticTexts["$400.00"].firstMatch.waitForExistence(timeout: 10))
        capture("08-today-work")
        app.terminate()
        launch(reset: false, commerce: true)
        XCTAssertTrue(app.staticTexts["$400.00"].firstMatch.waitForExistence(timeout: 10))
        capture("first-expected-pay-proof")
        tap("activation.continue")
        // Real StoreKit metadata is absent on an unconfigured simulator, so the onboarding offer
        // is normally skipped; if Apple did supply prices, leave it through the free route.
        if app.buttons["paywall.continue-free"].waitForExistence(timeout: 3) {
            tap("paywall.continue-free")
        }
        tab("Pay")
        capture("15-pay-ledger")
        tap("pay.finish-period")
        capture("30-finish-awaiting")
        tap("period.confirm-close")
        tab("Today")
        tap("today.add-work")
        tap("work.save")
        XCTAssertTrue(app.staticTexts["$400.00"].firstMatch.waitForExistence(timeout: 10))
        tab("History")
        capture("32-history-pending")
        tapContaining("Awaiting paycheck")
        capture("33-historical-period")
        tap("history.audit")
        confirmManualGross("400")
        capture("late-paycheck-result")
        XCTAssertTrue(
            app.staticTexts["No difference within compared items: gross total only"].firstMatch
                .waitForExistence(timeout: 10))
        capture("24-late-paycheck-matches")
        tab("Today")
        XCTAssertTrue(
            app.staticTexts["$400.00"].firstMatch.waitForExistence(timeout: 10),
            "Auditing A must not overwrite work in B")
        app.terminate()
        launch(reset: false, commerce: true)
        tab("Pay")
        tap("pay.check-paycheck")
        XCTAssertTrue(app.buttons["paywall.dismiss"].waitForExistence(timeout: 10))
        capture("35-second-audit-paywall")
        tap("paywall.dismiss")
        XCTAssertTrue(app.buttons["pay.check-paycheck"].waitForExistence(timeout: 10))
    }

    func testOnboardingEndsWithDismissibleTrialOffer() throws {
        launch(scenario: "profile", commerce: true, store: "trial")
        tap("activation.skip-work")
        XCTAssertTrue(app.staticTexts["paywall.trial-headline"].waitForExistence(timeout: 10))
        let purchase = app.buttons["paywall.purchase"].firstMatch
        XCTAssertEqual(purchase.label, "Start my 7-day free trial")
        XCTAssertTrue(app.descendants(matching: .any)["paywall.trial-timeline"].exists)
        XCTAssertTrue(app.buttons["paywall.continue-free"].isHittable)
        capture("40-onboarding-trial-offer")
        // The purchase controls stay pinned; scroll the plan fully above them before tapping.
        let monthly = app.buttons["paywall.monthly"].firstMatch
        XCTAssertTrue(monthly.waitForExistence(timeout: 10))
        scrollClearOfPinnedAction(monthly, pinned: purchase)
        monthly.tap()
        XCTAssertEqual(purchase.label, "Subscribe monthly")
        XCTAssertFalse(app.descendants(matching: .any)["paywall.trial-timeline"].exists)
        capture("41-onboarding-monthly-offer")
        tap("paywall.continue-free")
        let addWork = app.buttons["today.add-work"].firstMatch
        XCTAssertTrue(addWork.waitForExistence(timeout: 10))

        // The first real result is still followed by the offer, now with the worker's own number.
        tap("today.add-work")
        tap("work.save")
        tap("activation.continue")
        XCTAssertTrue(
            app.descendants(matching: .any)["paywall.your-result"].waitForExistence(timeout: 10))
        capture("42-first-result-trial-offer")
        tap("paywall.dismiss")
        XCTAssertTrue(addWork.waitForExistence(timeout: 10))
    }

    func testTrialOfferKeepsTermsAndFreeExitReachableAtLargestText() throws {
        launch(scenario: "work", commerce: true, store: "trial", largeText: true)
        tab("Settings")
        tap("settings.view-pro")
        XCTAssertTrue(app.staticTexts["paywall.trial-headline"].waitForExistence(timeout: 10))
        capture("43-trial-offer-largest-text")
        let free = app.buttons["paywall.continue-free"].firstMatch
        scrollTo(free)
        XCTAssertTrue(app.staticTexts["paywall.terms"].firstMatch.exists)
        capture("44-trial-terms-largest-text")
        XCTAssertTrue(free.isHittable)
        free.tap()
        XCTAssertTrue(app.buttons["settings.view-pro"].firstMatch.waitForExistence(timeout: 10))
    }

    func testUnresolvedPeriodClosesAndNextPeriodRemainsIndependent() throws {
        launch(scenario: "unresolved")
        tab("Pay")
        let finish = app.buttons["pay.finish-period"]
        scrollTo(finish)
        if !finish.waitForExistence(timeout: 10) {
            let alert = app.alerts.firstMatch
            let fixtureError = alert.exists ? alert.label : "no fixture error alert"
            XCTFail("Missing unresolved-period close action (fixture: \(fixtureError))")
        }
        tap("pay.finish-period")
        let reviewWarning = app.staticTexts["Calculation needs review"]
        scrollTo(reviewWarning)
        XCTAssertTrue(reviewWarning.waitForExistence(timeout: 10))
        let confirmClose = app.buttons["period.confirm-close"]
        scrollTo(confirmClose)
        XCTAssertTrue(confirmClose.waitForExistence(timeout: 10))
        XCTAssertTrue(confirmClose.isEnabled)
        confirmClose.tap()
        let closeSheet = app.navigationBars["Finish work period"].firstMatch
        let dismissed =
            closeSheet.waitForNonExistence(timeout: 10)
            || !app.buttons["period.confirm-close"].firstMatch.isHittable
        XCTAssertTrue(
            dismissed,
            "The close sheet did not dismiss before starting the next-period journey.")

        tab("Today")
        let addNextWork = app.buttons["today.add-work"]
        scrollTo(addNextWork)
        XCTAssertTrue(addNextWork.waitForExistence(timeout: 10))
        tap("today.add-work")
        tap("work.save")
        tab("History")
        let historyWarning = app.staticTexts["Calculation needs review"]
        scrollTo(historyWarning)
        XCTAssertTrue(historyWarning.waitForExistence(timeout: 10))

        app.terminate()
        launch(reset: false, scenario: "unresolved")
        tab("History")
        XCTAssertTrue(app.staticTexts["Calculation needs review"].waitForExistence(timeout: 10))
    }

    func testAuditVerdictsAndEvidenceRoutes() throws {
        for (scenario, verdict) in [
            ("matches", "No difference within compared items: gross total only"),
            ("shortfall", "Possible difference: paystub is lower"),
            ("overpayment", "Possible difference: paystub is higher"),
            ("review", "Needs review"),
            ("not-comparable", "Unable to verify"),
        ] {
            launch(scenario: scenario)
            tab("Pay")
            tap("View paycheck result")
            XCTAssertTrue(app.staticTexts[verdict].firstMatch.waitForExistence(timeout: 10))
            capture("audit-\(scenario)")
            if scenario == "review" {
                tapContaining("Regular pay")
                capture("28-comparison-evidence")
            }
            app.terminate()
        }
    }

    func testPaycheckFollowUpPersistsWithoutChangingVerdict() throws {
        followUpJourney(largeText: false)
    }

    func testPaycheckFollowUpAtLargestText() throws {
        followUpJourney(largeText: true)
    }

    private func followUpJourney(largeText: Bool) {
        launch(scenario: "shortfall", largeText: largeText)
        tab("Pay")
        tap("View paycheck result")
        XCTAssertTrue(
            app.staticTexts["Possible difference: paystub is lower"].firstMatch.waitForExistence(
                timeout: 10))
        tap("audit.follow-up")
        let findingPicker = app.descendants(matching: .any)
            .matching(identifier: "resolution.finding").firstMatch
        scrollTo(findingPicker)
        XCTAssertTrue(findingPicker.waitForExistence(timeout: 10))
        findingPicker.tap()
        let grossOption = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Gross pay")).firstMatch
        XCTAssertTrue(grossOption.waitForExistence(timeout: 10))
        grossOption.tap()
        let note = app.textFields["resolution.note"].firstMatch
        scrollTo(note)
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap()
        note.typeText("Synthetic payroll question reviewed")
        dismissKeyboard()
        tap("resolution.save")
        let saved = app.staticTexts["Synthetic payroll question reviewed"].firstMatch
        scrollTo(saved)
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        let scope = app.staticTexts["resolution.history-scope"].firstMatch
        scrollTo(scope)
        XCTAssertEqual(scope.label, "Comparison item: Gross pay")
        capture(largeText ? "v2-follow-up-largest-text" : "v2-follow-up")
        app.terminate()
        launch(reset: false, scenario: "shortfall", largeText: largeText)
        tab("Pay")
        tap("View paycheck result")
        XCTAssertTrue(
            app.staticTexts["Possible difference: paystub is lower"].firstMatch.waitForExistence(
                timeout: 10))
        tap("audit.follow-up")
        let restored = app.staticTexts["Synthetic payroll question reviewed"].firstMatch
        scrollTo(restored)
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        let restoredScope = app.staticTexts["resolution.history-scope"].firstMatch
        scrollTo(restoredScope)
        XCTAssertEqual(restoredScope.label, "Comparison item: Gross pay")
        capture("v2-follow-up-restored")
    }

    /// Captures the App Store set from the `store-week` sample paycheck
    /// (docs/design/app-stores/screenshots.md). Opt-in so CI time stays unchanged:
    /// `TEST_RUNNER_LINEPAY_STORE_CAPTURE=1 TEST_RUNNER_TZ=America/Chicago xcodebuild test ...`
    func testStoreScreenshotsFromSamplePaycheck() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["LINEPAY_STORE_CAPTURE"] == "1",
            "Store captures run only on request")
        launch(scenario: "store-week")
        tab("Pay")
        XCTAssertTrue(app.staticTexts["$3,016.00"].firstMatch.waitForExistence(timeout: 10))
        capture("store-01-expected-pay")
        tab("Settings")
        tapContaining("Pay profile")
        tapContaining("Edit and review rules")
        advanceSetupStep(to: "Step 3 of 4")
        capture("store-02-pay-rules")
        app.terminate()

        launch(scenario: "store-week")
        tapContaining("Aug 27")
        XCTAssertTrue(app.buttons["work.save"].waitForExistence(timeout: 10))
        capture("store-05-log-work")
        app.terminate()

        launch(scenario: "store-week-checked")
        tab("Pay")
        tap("View paycheck result")
        XCTAssertTrue(
            app.staticTexts["Possible difference: paystub is lower"].firstMatch.waitForExistence(
                timeout: 10))
        XCTAssertTrue(app.staticTexts["$116.00"].firstMatch.exists)
        capture("store-03-possible-difference")
        tapContaining("Double-time pay")
        capture("store-04-line-evidence")
        app.navigationBars.buttons.firstMatch.tap()
        tap("audit.correct")
        tap("paystub.correct-existing")
        XCTAssertTrue(app.textFields["paystub.inline.gross"].waitForExistence(timeout: 10))
        capture("store-06-paystub")
        app.terminate()

        launch(scenario: "store-week-archived")
        tab("Settings")
        tapContaining("Privacy and local data")
        capture("store-07-privacy")
        tab("History")
        capture("store-08-history-list")
        tapContaining("Aug 24")
        capture("store-08-history")
    }

    /// Captures the v3 "Paycheck Audit" App Store set (docs/release/app-store.md §5) from the same
    /// synthetic week. Opt-in: `TEST_RUNNER_LINEPAY_STORE_CAPTURE=v3 TEST_RUNNER_TZ=America/Chicago`.
    /// `store-week-sourced` is the `store-week-checked` result for a synthetic paystub that the real
    /// on-device OCR read first; `store-week-advanced` is a separate callout/per-diem fixture.
    func testV3StoreScreenshotsFromSamplePaycheck() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["LINEPAY_STORE_CAPTURE"] == "v3",
            "Store captures run only on request")

        // 1 Is Your Paycheck Correct? / 4 Find Possible Overtime Gaps / 5 Keep the Evidence
        launch(scenario: "store-week-sourced")
        tab("Pay")
        tap("pay.open-audit")
        XCTAssertTrue(app.staticTexts["$116.00"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.staticTexts["Possible difference: paystub is lower"].firstMatch.exists)
        capture("store-v3-01-paycheck-result")
        dragContent(upBy: 0.55)
        dragContent(upBy: 0.48)
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Double-time hours"))
                .firstMatch.waitForExistence(timeout: 5))
        capture("store-v3-04-line-differences")
        tapContaining("Double-time pay")
        XCTAssertTrue(app.navigationBars["Double-time pay"].waitForExistence(timeout: 10))
        capture("store-v3-05-line-evidence")
        if #available(iOS 26.0, *) {
            try auditVisibleEvidenceContrast("amounts")
            let scope = app.staticTexts["audit.line-scope"]
            for _ in 0..<10 {
                if scope.exists, scope.isHittable,
                    scope.frame.minY >= app.navigationBars.firstMatch.frame.maxY,
                    scope.frame.maxY <= app.tabBars.firstMatch.frame.minY
                {
                    break
                }
                dragContent(upBy: 0.15)
            }
            XCTAssertGreaterThanOrEqual(scope.frame.minY, app.navigationBars.firstMatch.frame.maxY)
            XCTAssertLessThanOrEqual(scope.frame.maxY, app.tabBars.firstMatch.frame.minY)
            try auditVisibleEvidenceContrast("scope-fully-visible")
        }
        tapContaining("Overtime")
        XCTAssertTrue(app.navigationBars["Why this amount?"].waitForExistence(timeout: 10))
        capture("store-v3-05-alt-why-this-amount")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        tap("audit.export")
        tap("report.preview")
        XCTAssertTrue(app.descendants(matching: .any)["report.pdf"].waitForExistence(timeout: 20))
        capture("store-v3-05-alt-report-preview")
        app.terminate()

        // 2 Track Hours. Know Expected Pay.
        launch(scenario: "store-week")
        XCTAssertTrue(app.staticTexts["$3,016.00"].firstMatch.waitForExistence(timeout: 10))
        capture("store-v3-02-today")
        tab("Pay")
        XCTAssertTrue(app.staticTexts["$3,016.00"].firstMatch.waitForExistence(timeout: 10))
        capture("store-v3-02-alt-pay-ledger")
        app.terminate()

        // 3 Scan. Review. Compare.
        launch(scenario: "store-week-scan")
        tab("Pay")
        tap("pay.check-paycheck")
        tap("paystub.resume")
        XCTAssertTrue(app.textFields["paystub.inline.gross"].waitForExistence(timeout: 10))
        capture("store-v3-03-scan-review")
        app.terminate()

        // 6 Built for Complex Pay, Too.
        launch(scenario: "store-week-advanced")
        tab("Pay")
        XCTAssertTrue(app.staticTexts["Expected per diem"].firstMatch.waitForExistence(timeout: 10))
        capture("store-v3-06-alt-advanced-ledger")
        tab("Settings")
        tap("Edit pay rules")
        advanceSetupStep(to: "Step 3 of 4")
        dragContent(upBy: 0.62)
        capture("store-v3-06-advanced-rules")
    }

    /// Localized v4 store captures. Opt-in: `LINEPAY_STORE_CAPTURE=v4 LINEPAY_STORE_LANG=de`.
    /// Navigation uses identifiers and tab positions only, so it works in every app language.
    func testV4LocalizedStoreScreenshots() throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(
            environment["LINEPAY_STORE_CAPTURE"] == "v4", "Store captures run only on request")
        let language = environment["LINEPAY_STORE_LANG"] ?? "en"
        let languageCode = language.split(separator: "-").first.map(String.init) ?? language
        let locale = languageCode + "_US"  // Fixture pay is USD; keep its currency, localize text.

        launch(scenario: "store-week-sourced", language: language, locale: locale)
        tabAt(1)
        tap("pay.open-audit")
        XCTAssertTrue(
            app.descendants(matching: .any)["audit.difference"].firstMatch
                .waitForExistence(timeout: 10))
        capture("store-v3-01-paycheck-result")
        dragContent(upBy: 0.55)
        dragContent(upBy: 0.48)
        let doubleTime = app.buttons["audit.line.doubleTimePay"].firstMatch
        XCTAssertTrue(doubleTime.waitForExistence(timeout: 5))
        capture("store-v3-04-line-differences")
        if !doubleTime.isHittable { scrollTo(doubleTime) }
        doubleTime.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["audit.line-scope"].firstMatch
                .waitForExistence(timeout: 10))
        capture("store-v3-05-line-evidence")
        app.terminate()

        launch(scenario: "store-week", language: language, locale: locale)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        settle()
        capture("store-v3-02-today")
        app.terminate()

        launch(scenario: "store-week-scan", language: language, locale: locale)
        tabAt(1)
        tap("pay.check-paycheck")
        tap("paystub.resume")
        XCTAssertTrue(app.textFields["paystub.inline.gross"].waitForExistence(timeout: 10))
        capture("store-v3-03-scan-review")
        app.terminate()

        launch(scenario: "store-week-advanced", language: language, locale: locale)
        tabAt(3)
        tap("settings.edit-rules")
        let next = app.buttons["pay-profile.continue"].firstMatch
        for _ in 0..<2 {
            XCTAssertTrue(next.waitForExistence(timeout: 8))
            scrollTo(next)
            next.tap()
        }
        settle()
        dragContent(upBy: 0.62)
        capture("store-v3-06-advanced-rules")
    }

    /// Paced walkthrough for App Store preview videos. The host records the Simulator screen; this test
    /// attaches wall-clock marks so the recording can be trimmed to exactly the scripted span.
    func testV4LocalizedAppPreviewWalkthrough() throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(
            environment["LINEPAY_STORE_CAPTURE"] == "preview",
            "Preview walkthroughs run only on request")
        let language = environment["LINEPAY_STORE_LANG"] ?? "en"
        let languageCode = language.split(separator: "-").first.map(String.init) ?? language
        launch(scenario: "store-week-sourced", language: language, locale: languageCode + "_US")
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        settle()
        let start = Date().timeIntervalSince1970
        hold(3.0)
        tabAt(1)
        hold(2.0)
        tap("pay.open-audit")
        XCTAssertTrue(
            app.descendants(matching: .any)["audit.difference"].firstMatch
                .waitForExistence(timeout: 10))
        hold(3.5)
        dragContent(upBy: 0.55)
        dragContent(upBy: 0.48)
        let doubleTime = app.buttons["audit.line.doubleTimePay"].firstMatch
        XCTAssertTrue(doubleTime.waitForExistence(timeout: 5))
        hold(2.5)
        if !doubleTime.isHittable { scrollTo(doubleTime) }
        doubleTime.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["audit.line-scope"].firstMatch
                .waitForExistence(timeout: 10))
        hold(3.5)
        let end = Date().timeIntervalSince1970
        let mark = XCTAttachment(string: "\(start) \(end)")
        mark.name = "preview-mark"
        mark.lifetime = .keepAlways
        add(mark)
    }

    private func hold(_ seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "hold")], timeout: seconds)
    }

    func testCurrentAuditCanOpenItsCorrectionWithoutLosingNavigation() throws {
        launch(scenario: "matches")
        tab("Pay")
        tap("pay.open-audit")
        tap("audit.correct")
        let correctExisting = app.buttons["paystub.correct-existing"]
        scrollTo(correctExisting)
        XCTAssertTrue(correctExisting.waitForExistence(timeout: 10))
        capture("correction-source-chooser")
        tap("paystub.correct-existing")
        let value = app.textFields["paystub.inline.gross"]
        XCTAssertTrue(value.waitForExistence(timeout: 10))
        XCTAssertEqual(value.value as? String, "550")
    }

    func testCancellingWorkSheetsNeverLeavesABlockingDraft() throws {
        launch(scenario: "work")
        // Untouched repeat: Cancel leaves nothing behind.
        tap("today.repeat-shift")
        XCTAssertTrue(app.buttons["repeat.save"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.buttons["repeat.save"].firstMatch.isEnabled,
            "Repeating today's shift must propose a free day, not open in conflict")
        tap("repeat.keep-draft")
        XCTAssertEqual(app.buttons["today.add-work"].firstMatch.label, "Add work")
        XCTAssertTrue(app.buttons["today.edit-work"].firstMatch.isEnabled)

        // Edited new entry: Cancel, then Discard changes, also leaves nothing behind.
        tap("today.add-work")
        XCTAssertTrue(
            app.buttons["work.save"].firstMatch.isEnabled,
            "A new entry must not open overlapping an already logged shift")
        let note = app.descendants(matching: .any).matching(identifier: "work.note").firstMatch
        scrollTo(note)
        note.tap()
        note.typeText("SAMPLE abandoned entry")
        dismissKeyboard()
        tap("work.cancel")
        let discard = app.buttons["Discard changes"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 10))
        capture("cancel-edited-work")
        discard.tap()
        // iOS runs a dialog's action after its dismissal animation; wait for the sheet to close.
        let closed = expectation(
            for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["work.save"])
        wait(for: [closed], timeout: 10)
        let addWork = app.buttons["today.add-work"].firstMatch
        let reset = expectation(
            for: NSPredicate(format: "label == %@", "Add work"), evaluatedWith: addWork)
        wait(for: [reset], timeout: 10)
        XCTAssertTrue(app.buttons["today.repeat-shift"].firstMatch.isEnabled)
    }

    func testDraftRecoveryAndUnsupportedRulePresentation() throws {
        launch(scenario: "work")
        tap("today.add-work")
        // Multiline TextField uses a different accessibility type across OS releases.
        let input = app.descendants(matching: .any).matching(identifier: "work.note").firstMatch
        scrollTo(input)
        input.tap()
        input.typeText("SAMPLE unfinished shift")
        dismissKeyboard()
        app.terminate()
        launch(reset: false)
        tap("today.add-work")
        let restored = app.descendants(matching: .any).matching(identifier: "work.note").firstMatch
        scrollTo(restored)
        XCTAssertTrue(String(describing: restored.value ?? "").contains("unfinished shift"))
        capture("draft-resumed")
        app.terminate()
        launch(scenario: "unsupported")
        tab("Settings")
        capture("unsupported-rule-settings")
    }

    func testLargeTextDarkSettingsAndRecovery() throws {
        XCUIDevice.shared.appearance = .dark
        launch(scenario: "review", largeText: true)
        capture("large-dark-today")
        tab("Pay")
        tap("View paycheck result")
        capture("large-dark-audit")
        tab("Settings")
        capture("37-settings")
        let about = app.buttons["settings.about"].firstMatch
        scrollTo(about)
        XCTAssertTrue(about.waitForExistence(timeout: 10))
        XCTAssertTrue(about.isHittable, "About navigation must remain reachable at large text")
        about.tap()
        XCTAssertTrue(app.navigationBars["About Paycheck Audit"].waitForExistence(timeout: 10))
        capture("45-about")
        let guide = app.descendants(matching: .any)
            .matching(identifier: "settings.user-guide").firstMatch
        scrollTo(guide)
        XCTAssertTrue(guide.waitForExistence(timeout: 10))
        XCTAssertTrue(guide.isHittable)
        tap("Privacy policy")
        capture("42-privacy")
        app.terminate()
        launch(scenario: "corrupt")
        XCTAssertTrue(app.buttons["recovery.retry"].waitForExistence(timeout: 10))
        capture("46-data-recovery")
        tap("recovery.retry")
        XCTAssertTrue(
            app.buttons["recovery.retry"].exists, "Unreadable data must not silently reset")
    }

    func testEditedWorkDraftResumesItsOriginalEntry() throws {
        launch(scenario: "work")
        tap("today.edit-work")
        let note = app.descendants(matching: .any).matching(identifier: "work.note").firstMatch
        scrollTo(note)
        note.tap()
        note.typeText(" unfinished correction")
        dismissKeyboard()
        app.terminate()
        launch(reset: false)
        tap("today.add-work")
        let resumed = app.descendants(matching: .any).matching(identifier: "work.note").firstMatch
        scrollTo(resumed)
        XCTAssertTrue(
            String(describing: resumed.value ?? "").contains("unfinished correction"),
            "Resumed note value: \(String(describing: resumed.value))")
        capture("edited-work-draft-resumed")
        tap("work.save")
        XCTAssertEqual(app.buttons.matching(identifier: "today.edit-work").count, 1)
        // The persisted-note and single-entry assertions above prove the draft resumed and was
        // saved. Avoid coupling this recovery journey to OS-specific amount grouping/formatting.
        XCTAssertTrue(app.buttons["today.edit-work"].exists)
        XCTAssertEqual(app.buttons["today.add-work"].label, "Add work")
    }

    func testAgreementImportCanStartBeforeEnteringARate() throws {
        launch()
        tap("onboarding.import-agreement")
        XCTAssertTrue(app.buttons["agreements.choose-pdf"].waitForExistence(timeout: 10))
        capture("v2-agreement-first-run")
    }

    func testAgreementReviewKeepsSourceAndRequiresExplicitActivation() throws {
        launch(scenario: "agreement")
        openAgreementReview()
        tap("agreement.candidate.baseRate")
        tap("agreement.candidate-source")
        XCTAssertTrue(app.staticTexts["agreement.original-checked"].waitForExistence(timeout: 15))
        capture("v2-agreement-original")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let rate = app.textFields["agreement.candidate-value"].firstMatch
        scrollTo(rate)
        XCTAssertTrue(rate.waitForExistence(timeout: 10))
        rate.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        rate.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "60.50")
        dismissKeyboard()
        tap("agreement.decision.confirmed")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        for kind in ["dailyOvertime", "effectiveStart", "mealPremium"] {
            tap("agreement.candidate.\(kind)")
            tap(
                kind == "mealPremium"
                    ? "agreement.decision.unresolved" : "agreement.decision.confirmed")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        for id in [
            "agreement.confirm-applicability", "agreement.confirm-currency",
            "agreement.confirm-no-end", "agreement.confirm-dates",
            "agreement.confirm-tier-replacement",
        ] {
            let control = app.switches[id].firstMatch
            scrollTo(control)
            XCTAssertTrue(control.waitForExistence(timeout: 10))
            // SwiftUI exposes the whole labelled row; the native switch ends before its
            // trailing padding. Target the switch, rather than that padding or the label.
            control.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            XCTAssertEqual(control.value as? String, "1", "Confirmation did not turn on: \(id)")
        }
        capture("v2-agreement-reviewed")
        tap("agreement.prepare-setup")
        let preparedRate = app.textFields["pay-profile.hourly-rate"].firstMatch
        XCTAssertTrue(preparedRate.waitForExistence(timeout: 10))
        XCTAssertEqual(preparedRate.value as? String, "60.50")
        capture("v2-agreement-prepared-draft")
        advanceSetupStep(to: "Step 2 of 4")
        advanceSetupStep(to: "Step 3 of 4")
        advanceSetupStep(to: "Step 4 of 4")
        tapSetupSave()
        tap("pay-profile.confirm-change")
        tab("Today")
        XCTAssertTrue(app.staticTexts["$550.00"].firstMatch.waitForExistence(timeout: 10))
        tab("Pay")
        tap("pay.finish-period")
        tap("period.confirm-close")
        tab("Today")
        tap("today.add-work")
        tap("work.save")
        XCTAssertTrue(app.staticTexts["$484.00"].firstMatch.waitForExistence(timeout: 10))
        capture("v2-agreement-confirmed-next-period")
    }

    func testAgreementCandidateAtLargestText() throws {
        launch(scenario: "agreement", largeText: true)
        openAgreementReview()
        tap("agreement.candidate.baseRate")
        tap("agreement.decision.unresolved")
        capture("v2-agreement-candidate-largest-text")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.terminate()
        launch(reset: false, scenario: "agreement", largeText: true)
        openAgreementReview()
        XCTAssertTrue(
            app.buttons["agreement.candidate.baseRate"].label.contains("Keep as unresolved"))
    }

    private func openAgreementReview() {
        tab("Settings")
        tap("settings.agreements")
        tap("agreements.document")
        let base = app.buttons["agreement.candidate.baseRate"]
        if !base.waitForExistence(timeout: 15) || !base.isHittable { scrollTo(base) }
        XCTAssertTrue(base.exists)
    }

    func testOCRConfidenceStaysAnUnconfirmedReadingWithSourceEvidence() throws {
        ocrConfidenceJourney(largeText: false)
    }

    func testOCRConfidenceAtLargestText() throws {
        ocrConfidenceJourney(largeText: true)
    }

    private func ocrConfidenceJourney(largeText: Bool) {
        launch(scenario: "ocr-confidence", largeText: largeText)
        tab("Pay")
        tap("pay.check-paycheck")
        tap("paystub.resume")
        let receipt = app.descendants(matching: .any)["paystub.ocr-provenance"].firstMatch
        scrollTo(receipt)
        XCTAssertTrue(receipt.waitForExistence(timeout: 10))
        let score = app.descendants(matching: .any)["paystub.ocr-confidence"].firstMatch
        scrollTo(score)
        XCTAssertTrue(score.waitForExistence(timeout: 10))
        scrollClearOfPinnedAction(score, pinned: app.buttons["paystub.audit"])
        XCTAssertTrue(score.label.contains("72%"), "Recognition score label: \(score.label)")
        capture("v2-ocr-confidence")
        tapAbovePinnedAction("paystub.view-original", pinned: "paystub.audit")
        XCTAssertTrue(app.navigationBars["Paystub evidence"].waitForExistence(timeout: 10))
        let crop = app.descendants(matching: .any)["evidence.source-crop"].firstMatch
        XCTAssertTrue(
            crop.waitForExistence(timeout: 15), "The original field crop must actually load")
        XCTAssertTrue(app.buttons["evidence.open-original"].exists)
        XCTAssertTrue(app.staticTexts["Recognized source text"].exists)
        capture("v2-ocr-original-field")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let audit = app.buttons["paystub.audit"].firstMatch
        scrollTo(audit)
        XCTAssertTrue(audit.waitForExistence(timeout: 10))
        XCTAssertFalse(audit.isEnabled, "An OCR score cannot confirm the dates or gross value")
    }

    func testInterruptedPaycheckReviewRetainsSourceAndCorrection() throws {
        launch(scenario: "intake")
        tab("Pay")
        tap("pay.check-paycheck")
        tap("paystub.resume")
        tap("paystub.view-original")
        capture("29-original-before-correction")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let value = app.textFields["paystub.inline.gross"]
        XCTAssertTrue(value.waitForExistence(timeout: 10))
        // The amount is right-aligned; put the cursor after the existing digits before deleting.
        value.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        value.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "549.50")
        dismissKeyboard()
        app.terminate()
        launch(reset: false)
        tab("Pay")
        tap("pay.check-paycheck")
        tap("paystub.resume")
        let restoredValue = app.textFields["paystub.inline.gross"]
        XCTAssertTrue(restoredValue.waitForExistence(timeout: 10))
        XCTAssertEqual(restoredValue.value as? String, "549.50")
        tap("paystub.view-original")
        capture("29-original-after-interruption")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        scrollTo(app.buttons["paystub.audit"])
        capture("23-partially-confirmed-review")
        XCTAssertFalse(
            app.buttons["paystub.audit"].isEnabled,
            "Unconfirmed dates must not become trusted because a draft survived restart")
    }

    private func launch(
        reset: Bool = true, scenario: String = "empty", commerce: Bool = false,
        store: String? = nil, largeText: Bool = false, language: String = "en",
        locale: String = "en_US"
    ) {
        app = XCUIApplication()
        app.launchArguments =
            ["--ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            + (reset ? ["--reset-ui-state"] : [])
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName",
            largeText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL",
        ]
        app.launchEnvironment["LINEPAY_UI_SCENARIO"] = scenario
        app.launchEnvironment["LINEPAY_COMMERCE_ENABLED"] = commerce ? "1" : "0"
        if let store { app.launchEnvironment["LINEPAY_UI_STORE"] = store }
        // Store captures pin the payroll timezone the storefront expects (run xcodebuild with
        // TEST_RUNNER_TZ=America/Chicago); otherwise the app keeps the host's timezone.
        if let timeZone = ProcessInfo.processInfo.environment["TZ"] {
            app.launchEnvironment["TZ"] = timeZone
        }
        app.terminate()
        _ = app.wait(for: .notRunning, timeout: 10)
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        XCTAssertGreaterThan(
            app.windows.firstMatch.frame.height, 600,
            "Supported iPhones must not use the legacy 320-by-480 launch window")
    }
    /// Selects a tab by position (0 Today, 1 Pay, 2 History, 3 Settings) for localized runs.
    private func tabAt(_ index: Int) {
        let element = app.tabBars.buttons.element(boundBy: index)
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        element.tap()
    }
    /// Lets entrance animations finish before a store capture.
    private func settle() {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: 1.5)
    }
    private func tab(_ label: String) {
        let element = app.tabBars.buttons[label]
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        element.tap()
    }
    private func tap(_ id: String) {
        let element = app.buttons[id].firstMatch
        if !element.waitForExistence(timeout: 8) || !element.isHittable {
            scrollTo(element)
        }
        XCTAssertTrue(element.exists, "Missing control \(id)")
        element.tap()
    }
    /// Pinned bottom actions overlap the end of a scrolling form, where an element can report
    /// itself hittable while the pinned control actually receives the tap. Drag in short steps
    /// until the element sits fully between the navigation bar and the pinned control.
    private func scrollClearOfPinnedAction(_ element: XCUIElement, pinned: XCUIElement) {
        let window = app.windows.element(boundBy: max(0, app.windows.count - 1))
        for _ in 0..<20 {
            guard element.exists, pinned.exists else { return }
            let limit = pinned.frame.minY - 8
            if element.frame.minY > 140, element.frame.maxY < limit { return }
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            let distance: CGFloat = element.frame.maxY >= limit ? -160 : 160
            start.press(
                forDuration: 0.05,
                thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)))
        }
    }
    private func tapAbovePinnedAction(_ id: String, pinned: String) {
        let element = app.buttons[id].firstMatch
        if !element.waitForExistence(timeout: 8) { scrollTo(element) }
        XCTAssertTrue(element.exists, "Missing control \(id)")
        scrollClearOfPinnedAction(element, pinned: app.buttons[pinned].firstMatch)
        element.tap()
    }
    private func tapContaining(_ text: String) {
        let element = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text))
            .firstMatch
        if !element.waitForExistence(timeout: 3) || !element.isHittable {
            let frontmostWindow = app.windows.element(boundBy: max(0, app.windows.count - 1))
            for _ in 0..<15 {
                if element.exists && element.isHittable { break }
                frontmostWindow.swipeDown()
            }
            if !element.exists || !element.isHittable { scrollTo(element) }
        }
        XCTAssertTrue(element.exists, "Missing row containing \(text)")
        element.tap()
    }
    private func advanceSetupStep(to expectedLabel: String) {
        let indicator = app.staticTexts["pay-profile.step-indicator"].firstMatch
        let next = app.buttons["pay-profile.continue"].firstMatch
        for _ in 0..<3 {
            if indicator.exists, indicator.label == expectedLabel { return }
            XCTAssertTrue(next.waitForExistence(timeout: 8))
            scrollTo(next)
            XCTAssertTrue(next.isHittable)
            next.tap()
            if indicator.waitForExistence(timeout: 5), indicator.label == expectedLabel { return }
        }
        XCTFail("Pay setup did not reach \(expectedLabel); current step: \(indicator.label)")
    }
    private func tapSetupSave() {
        let indicator = app.staticTexts["pay-profile.step-indicator"].firstMatch
        for _ in 0..<4 {
            if indicator.waitForExistence(timeout: 8), indicator.label == "Step 4 of 4" {
                tap("pay-profile.save")
                return
            }
            let next = app.buttons["pay-profile.continue"].firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 8))
            scrollTo(next)
            XCTAssertTrue(next.isHittable)
            next.tap()
        }
        XCTFail(
            "Pay setup did not expose the review save control; current step: \(indicator.label)"
        )
    }
    private func scrollTo(_ element: XCUIElement) {
        // Dense setup and review Forms can exceed fourteen viewport heights at supported
        // Dynamic Type sizes; keep the search bounded but long enough to reach the row.
        let frontmostWindow = app.windows.element(boundBy: max(0, app.windows.count - 1))
        for _ in 0..<30 {
            if element.exists && element.isHittable { return }
            frontmostWindow.swipeUp()
        }
    }
    /// A slow, momentum-free drag by a fixed fraction of the window, so captures frame the same rows.
    private func dragContent(upBy fraction: Double) {
        let window = app.windows.element(boundBy: max(0, app.windows.count - 1))
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).press(
            forDuration: 0.1,
            thenDragTo: window.coordinate(
                withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8 - fraction)),
            withVelocity: .slow, thenHoldForDuration: 0.6)
    }
    private func dismissKeyboard() {
        if app.buttons["keyboard.done"].firstMatch.exists {
            app.buttons["keyboard.done"].firstMatch.tap()
        }
    }
    private func confirmManualGross(_ amount: String) {
        tap("paystub.manual")
        capture("20-paystub-review")
        tap("paystub.confirm-dates")
        let value = app.textFields["paystub.inline.gross"]
        XCTAssertTrue(value.waitForExistence(timeout: 10))
        value.tap()
        value.typeText(amount)
        dismissKeyboard()
        capture("21-confirm-minimum-facts")
        let completeWork = app.descendants(matching: .any)
            .matching(identifier: "paystub.complete-work").firstMatch
        scrollTo(completeWork)
        scrollClearOfPinnedAction(completeWork, pinned: app.buttons["paystub.audit"].firstMatch)
        completeWork.tap()
        capture("confirmed-period-work")
        XCTAssertTrue(completeWork.isSelected)
        tapAbovePinnedAction("paystub.gross-basis.wagesOnly", pinned: "paystub.audit")
        XCTAssertEqual(app.buttons["paystub.audit"].label, "Compare with expected pay")
        tap("paystub.audit")
    }
    private func auditVisibleEvidenceContrast(_ state: String) throws {
        let top = app.navigationBars.firstMatch.frame.maxY
        let bottom = app.tabBars.firstMatch.frame.minY
        XCTAssertGreaterThan(bottom, top, "The evidence reading viewport must be present")
        let viewport = CGRect(
            x: 0, y: top, width: app.windows.firstMatch.frame.width, height: bottom - top)
        try app.performAccessibilityAudit(for: .contrast) { [self] issue in
            let details =
                "Evidence contrast \(state): \(issue.compactDescription) / \(issue.detailedDescription) / \(issue.element?.debugDescription ?? "unmapped")"
            print(details)
            let report = XCTAttachment(string: details)
            report.name = "evidence-contrast-\(state)"
            report.lifetime = .keepAlways
            add(report)
            if let element = issue.element,
                !app.navigationBars.descendants(matching: .any).allElementsBoundByIndex.contains(
                    element),
                !app.tabBars.descendants(matching: .any).allElementsBoundByIndex.contains(element),
                !viewport.contains(element.frame)
            {
                print(
                    "Evidence contrast outside reading viewport: \(element.frame), \(element.label)"
                )
                return true
            }
            return false
        }
    }

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }
}
