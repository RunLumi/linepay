package com.streamentry.linepay.android

import android.app.Activity
import android.app.Application
import android.os.Build
import android.os.Bundle
import com.streamentry.linepay.telemetry.ForegroundTracker
import java.util.Locale

/**
 * Starts first-party anonymous usage statistics (ADR 0037) and nothing else. It forwards only
 * "the app came to the front" and "the app left the front". Pay data and screens are never read here.
 */
class LinePaycheckApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        val controller = AppTelemetry.install(
            TelemetryInputs(
                endpoint = BuildConfig.TELEMETRY_ENDPOINT,
                key = BuildConfig.TELEMETRY_KEY,
                keyId = BuildConfig.TELEMETRY_KID,
                environment = BuildConfig.TELEMETRY_ENVIRONMENT,
                applicationId = BuildConfig.APPLICATION_ID,
                versionName = BuildConfig.VERSION_NAME,
                osRelease = Build.VERSION.RELEASE,
                sdkInt = Build.VERSION.SDK_INT,
                smallestScreenWidthDp = resources.configuration.smallestScreenWidthDp,
                languageTag = Locale.getDefault().language,
                instrumented = isInstrumentationHarnessPresent(),
            ),
            filesRoot = noBackupFilesDir,
        )
        controller.start()
        val tracker = ForegroundTracker(controller::onForeground, controller::onBackground)
        registerActivityLifecycleCallbacks(object : ActivityLifecycleCallbacks {
            override fun onActivityStarted(activity: Activity) = tracker.activityStarted()
            override fun onActivityStopped(activity: Activity) = tracker.activityStopped(activity.isChangingConfigurations)
            override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = Unit
            override fun onActivityResumed(activity: Activity) = Unit
            override fun onActivityPaused(activity: Activity) = Unit
            override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
            override fun onActivityDestroyed(activity: Activity) = Unit
        })
    }

    /** The AndroidX test monitor is only in the process when the synthetic-device test APK runs. */
    private fun isInstrumentationHarnessPresent(): Boolean = try {
        Class.forName("androidx.test.platform.app.InstrumentationRegistry")
        true
    } catch (_: ClassNotFoundException) {
        false
    }
}
