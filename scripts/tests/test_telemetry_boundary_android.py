"""Pay logic must never reach the Android usage-statistics module (ADR 0037, AGENTS.md rule 6)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
ANDROID = ROOT / "apps/android"
APP_SOURCES = ANDROID / "app/src/main/kotlin/com/streamentry/linepay/android"

# The only :app files that may name the telemetry package. Everything else, including every
# pay, backup, storage and Compose screen file, stays ignorant of it.
APP_ALLOWLIST = {
    "AppTelemetry.kt",
    "LinePaycheckApplication.kt",
}


def kotlin_files(directory: Path):
    return sorted(directory.rglob("*.kt"))


def text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


class AndroidTelemetryBoundaryTests(unittest.TestCase):
    def test_pay_modules_do_not_depend_on_telemetry(self):
        for module in ("domain", "backup"):
            build = text(ANDROID / module / "build.gradle.kts")
            self.assertNotIn("telemetry", build.lower(), f":{module} must not depend on :telemetry")

    def test_only_the_app_module_depends_on_telemetry(self):
        for build in sorted(ANDROID.glob("*/build.gradle.kts")):
            declares = re.search(r'project\(":telemetry"\)', text(build)) is not None
            self.assertEqual(declares, build.parent.name == "app", f"{build.parent.name} dependency on :telemetry")
        self.assertIn('include(":telemetry")', text(ANDROID / "settings.gradle.kts"))

    def test_telemetry_module_does_not_import_pay_backup_or_app_code(self):
        sources = kotlin_files(ANDROID / "telemetry/src")
        self.assertTrue(sources)
        for path in sources:
            imports = "\n".join(line for line in text(path).splitlines() if line.startswith(("import ", "package ")))
            for forbidden in ("com.streamentry.linepay.domain", "com.streamentry.linepay.backup", "com.streamentry.linepay.android"):
                self.assertNotIn(forbidden, imports, f"{path.name} must not import {forbidden}")

    def test_pay_and_backup_sources_have_no_network_or_telemetry_references(self):
        for module in ("domain", "backup"):
            for path in kotlin_files(ANDROID / module / "src/main"):
                body = text(path)
                for forbidden in ("java.net", "android.net", "HttpURLConnection", "javax.net", "linepay.telemetry", "TelemetryClient"):
                    self.assertNotIn(forbidden, body, f"{path.name} must not reference {forbidden}")

    def test_only_allowlisted_app_files_name_the_telemetry_package(self):
        users = {
            path.name
            for path in kotlin_files(APP_SOURCES)
            if "com.streamentry.linepay.telemetry" in text(path)
        }
        self.assertEqual(users, APP_ALLOWLIST)

    def test_app_pay_and_storage_files_never_open_network_connections(self):
        for path in kotlin_files(APP_SOURCES):
            body = text(path)
            # android.net.Uri is a document handle, not a connection, so it stays allowed.
            for forbidden in ("java.net", "HttpURLConnection", "android.net.http", "android.net.Network", "android.net.Connectivity", "okhttp"):
                self.assertNotIn(forbidden, body, f"{path.name} must not reference {forbidden}")

    def test_manifest_adds_only_the_internet_permission_and_keeps_backup_and_cleartext_off(self):
        manifest = text(ANDROID / "app/src/main/AndroidManifest.xml")
        permissions = re.findall(r'<uses-permission android:name="([^"]+)"', manifest)
        self.assertEqual(permissions, ["android.permission.INTERNET"])
        self.assertIn('android:allowBackup="false"', manifest)
        self.assertNotIn("usesCleartextTraffic", manifest)

    def test_telemetry_event_vocabulary_is_closed(self):
        models = text(ANDROID / "telemetry/src/main/kotlin/com/streamentry/linepay/telemetry/TelemetryModels.kt")
        names = set(re.findall(r'const val [A-Z_]+ = "([a-z_]+)"', models))
        self.assertEqual(
            names,
            {"first_open", "session_start", "session_end", "active_day", "telemetry_queue_loss", "duration_seconds", "dropped_count"},
        )
        client = text(ANDROID / "telemetry/src/main/kotlin/com/streamentry/linepay/telemetry/TelemetryClient.kt")
        self.assertNotRegex(client, r"fun track\(")

    def test_release_script_requires_the_telemetry_variables(self):
        script = text(ROOT / "scripts/build-android-release.sh")
        for name in ("TELEMETRY_ENDPOINT", "TELEMETRY_KEY", "TELEMETRY_KID", "LINEPAY_ALLOW_UNCONFIGURED_TELEMETRY"):
            self.assertIn(name, script)
        self.assertNotRegex(script, r"echo[^\n]*\$\{?TELEMETRY_(KEY|ENDPOINT|KID)")


if __name__ == "__main__":
    unittest.main()
