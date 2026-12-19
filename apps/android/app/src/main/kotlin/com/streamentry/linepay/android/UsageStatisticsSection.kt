package com.streamentry.linepay.android

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag

internal const val USAGE_STATISTICS_NOTE =
    "App opens and how long you use the app, sent to our own server. Never your pay, hours, employer or documents. Not linked to you."
internal const val USAGE_STATISTICS_UNAVAILABLE = "This build does not send usage statistics."

/**
 * The on-by-default switch for first-party anonymous usage statistics (ADR 0037). Turning it off applies at
 * once: sending stops and the unsent queue and the random install ID are erased. In a build without
 * telemetry configuration the switch is off and disabled.
 */
@Composable
fun UsageStatisticsSection() {
    val controller = remember { AppTelemetry.controller() }
    var sharing by remember { mutableStateOf(controller.isEnabled) }
    SectionHeading("Usage statistics")
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text("Share anonymous usage statistics", modifier = Modifier.weight(1f))
        Switch(
            checked = sharing,
            enabled = controller.isAvailable,
            onCheckedChange = { value ->
                controller.setEnabled(value)
                sharing = controller.isEnabled
            },
            modifier = Modifier.testTag("settings.share-usage-statistics"),
        )
    }
    Text(if (controller.isAvailable) USAGE_STATISTICS_NOTE else USAGE_STATISTICS_UNAVAILABLE)
}
