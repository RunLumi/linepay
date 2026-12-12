package com.streamentry.linepay.android

import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Captures Play Store screenshots from the real app with synthetic data only.
 * Skipped unless the runner argument `storeScreenshots=true` is passed, so CI never runs it.
 * Captures land in /data/local/tmp/store-*.png for `adb pull`.
 */
@RunWith(AndroidJUnit4::class)
class StoreScreenshotsTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun captureSyntheticStoreScreens() {
        assumeTrue(InstrumentationRegistry.getArguments().getString("storeScreenshots") == "true")
        compose.activity.runOnUiThread { compose.activity.resetLocalStateForUiTest() }
        compose.waitForIdle()

        var state = AndroidLocalState(profile = AndroidRuleProfile(
            hourlyRate = "27.50", dailyOvertimeAfterHours = "8", dailyOvertimeMultiplier = "1.5",
            cycleStartDate = "2026-12-07", payrollTimeZone = "America/Chicago", rulesReviewedByWorker = true))
        val shifts = listOf(
            Triple("2026-12-07 06:00", "2026-12-07 16:30", "Storm restoration, Route 9"),
            Triple("2026-12-08 07:00", "2026-12-08 17:00", "Pole replacement"),
            Triple("2026-12-09 06:30", "2026-12-09 15:00", "Crew support"),
            Triple("2026-12-10 07:00", "2026-12-10 18:00", "Callout: feeder outage"),
            Triple("2026-12-11 07:00", "2026-12-11 15:30", "Line inspection"),
        )
        for ((start, end, note) in shifts) {
            state = LinePaycheckRepository.addWork(state, start, end, "${start.take(10)} 12:00", "${start.take(10)} 12:30", note)
        }
        LocalStateStore(compose.activity.filesDir).save(state)
        compose.activityRule.scenario.recreate()
        compose.waitForIdle()

        capture("store-01-today.png")

        compose.onNodeWithTag("nav.pay").performClick()
        compose.waitForIdle()
        capture("store-02-pay.png")

        compose.onNodeWithTag("pay.record-check").performScrollTo().performClick()
        enter("check.period-start", "2026-12-07"); enter("check.period-end", "2026-12-13")
        enter("check.currency", "USD"); enter("check.gross", "1265.00")
        compose.onNodeWithTag("check.show-lines").performScrollTo().performClick()
        compose.onNodeWithTag("check.layout.FULL_RATE_BUCKETS").performScrollTo().performClick()
        compose.onNodeWithTag("check.hours-basis.ACTUAL_WORK").performScrollTo().performClick()
        enter("check.line.regular-pay", "1100.00")
        enter("check.line.overtime-pay", "165.00")
        compose.onNodeWithTag("check.complete-lines").performScrollTo().performClick()
        compose.onNodeWithTag("check.confirm-period").performScrollTo().performClick()
        compose.onNodeWithTag("check.complete-work").performScrollTo().performClick()
        compose.onNodeWithTag("check.rules-reviewed").performScrollTo().performClick()
        compose.onNodeWithTag("check.save").performScrollTo().performClick()
        compose.waitForIdle()
        capture("store-03-check-result.png")

        val check = LocalStateStore(compose.activity.filesDir).load().checks.first()
        compose.onNodeWithTag("nav.history").performClick()
        compose.waitForIdle()
        capture("store-04-history.png")
        if (compose.onAllNodesWithTag("history.check.${check.id}.comparison.OVERTIME_PAY").fetchSemanticsNodes().isEmpty()) {
            compose.onNodeWithTag("history.check.${check.id}.lines").performScrollTo().performClick()
        }
        compose.onNodeWithTag("history.check.${check.id}.comparison.OVERTIME_PAY").performScrollTo()
        compose.waitForIdle()
        capture("store-05-lines.png")

        compose.onNodeWithTag("nav.settings").performClick()
        compose.waitForIdle()
        capture("store-06-settings.png")
    }

    private fun enter(tag: String, value: String) {
        compose.onNodeWithTag(tag).performScrollTo().performTextClearance()
        compose.onNodeWithTag(tag).performTextInput(value)
    }

    private fun capture(filename: String) {
        android.os.SystemClock.sleep(600)
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        automation.executeShellCommand("screencap -p /data/local/tmp/$filename").use { descriptor ->
            java.io.FileInputStream(descriptor.fileDescriptor).use { it.readBytes() }
        }
    }
}
