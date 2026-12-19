"""Architecture checks for first-party telemetry (docs/adr/0037-first-party-usage-telemetry.md).

Pay logic must not be able to reach telemetry, telemetry must not be able to read pay data, and only a
short allowlist of app files may touch the telemetry module. These are source-level checks so they run
in the plain `python3 -m unittest discover -s scripts/tests` gate without a simulator.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
IOS = ROOT / "apps/ios"
DOMAIN = IOS / "Packages/LinePayDomain"
TELEMETRY = IOS / "Packages/LinePayTelemetry"
APP_SOURCES = IOS / "App/Sources"

# App files allowed to import the telemetry module. Everything else, including every pay view and
# model, stays unaware of it.
APP_ALLOWLIST = {"LinePayApp.swift", "TelemetrySettings.swift"}

IMPORT = re.compile(r"^\s*(?:@testable\s+)?import\s+(\w+)", re.MULTILINE)


def swift_files(directory: Path):
    return sorted(path for path in directory.rglob("*.swift") if ".build" not in path.parts)


def imports(path: Path) -> set[str]:
    return set(IMPORT.findall(path.read_text()))


class IOSBoundaryTests(unittest.TestCase):
    def test_domain_package_cannot_depend_on_telemetry(self):
        manifest = (DOMAIN / "Package.swift").read_text()
        self.assertNotIn("Telemetry", manifest)
        self.assertNotIn(".package(", manifest, "the pay engine has no package dependencies")

    def test_domain_sources_have_no_network_or_telemetry(self):
        forbidden_imports = {"LinePayTelemetry", "Network", "CFNetwork", "StoreKit", "SwiftUI"}
        for path in swift_files(DOMAIN / "Sources"):
            self.assertFalse(imports(path) & forbidden_imports, path)
            text = path.read_text()
            for token in ("URLSession", "URLRequest", "LinePayTelemetry", "TelemetryController"):
                self.assertNotIn(token, text, f"{path.name} mentions {token}")

    def test_telemetry_package_cannot_see_pay_code(self):
        manifest = (TELEMETRY / "Package.swift").read_text()
        self.assertNotIn(".package(", manifest, "telemetry has no package dependencies")
        self.assertNotIn("LinePayDomain", manifest.replace("LinePayDomain or any pay logic", ""))
        forbidden = {"LinePayDomain", "SwiftData", "StoreKit", "Vision", "VisionKit", "SwiftUI"}
        for path in swift_files(TELEMETRY / "Sources"):
            self.assertFalse(imports(path) & forbidden, path)
            self.assertNotIn("LinePayDomain", path.read_text(), path.name)

    def test_only_allowlisted_app_files_import_telemetry(self):
        importing = {
            path.name for path in swift_files(APP_SOURCES) if "LinePayTelemetry" in imports(path)
        }
        self.assertEqual(importing, APP_ALLOWLIST)
        for name in sorted(path.name for path in swift_files(APP_SOURCES)):
            if name not in APP_ALLOWLIST:
                text = (APP_SOURCES / name).read_text()
                self.assertNotIn("TelemetryController", text, name)

    def test_only_the_app_targets_link_the_telemetry_package(self):
        project = (IOS / "project.yml").read_text()
        linking = []
        current = None
        for line in project.splitlines():
            target = re.fullmatch(r"  (LinePay\w*):", line)
            if target and not line.startswith("   "):
                current = target.group(1)
            if "package: LinePayTelemetry" in line:
                linking.append(current)
        self.assertEqual(sorted(linking), ["LinePay", "LinePayAppTests"])

    def test_event_vocabulary_is_exactly_the_documented_one(self):
        models = (TELEMETRY / "Sources/LinePayTelemetry/TelemetryModels.swift").read_text()
        names = set()
        for enum in ("TelemetryEventName", "TelemetryProperty"):
            body = re.search(rf"enum {enum}: String, Sendable \{{(.*?)\n\}}", models, re.DOTALL)
            self.assertIsNotNone(body, enum)
            names |= set(re.findall(r'case \w+ = "([a-z_]+)"', body.group(1)))
        self.assertEqual(
            names,
            {
                "first_open",
                "session_start",
                "session_end",
                "active_day",
                "telemetry_queue_loss",
                "duration_seconds",
                "dropped_count",
            },
        )

    def test_telemetry_has_no_general_track_api(self):
        for path in swift_files(TELEMETRY / "Sources"):
            text = path.read_text()
            self.assertNotRegex(text, r"func\s+track\s*\(", path.name)
            self.assertNotIn("advertisingIdentifier", text)
            self.assertNotIn("identifierForVendor", text)
            self.assertNotIn("ASIdentifierManager", text)

    def test_configuration_comes_only_from_the_four_info_keys(self):
        info = (IOS / "App/Info.plist").read_text()
        for key in (
            "LinePayTelemetryEndpoint",
            "LinePayTelemetryKey",
            "LinePayTelemetryKeyID",
            "LinePayTelemetryEnvironment",
        ):
            self.assertIn(f"<key>{key}</key>", info)
        for name, value in (("Debug", "development"), ("Release", "production")):
            text = (IOS / f"Config/{name}.xcconfig").read_text()
            self.assertIn(f"LINEPAY_TELEMETRY_ENVIRONMENT = {value}", text)

    def test_shared_wire_vector_matches_the_android_copy(self):
        shared = ROOT / "shared/contracts/telemetry/wire-vector-v1.json"
        android = ROOT / "apps/android/telemetry/src/test/resources/vector.json"
        self.assertEqual(shared.read_bytes(), android.read_bytes())

    def test_privacy_manifest_declares_exactly_the_collected_types(self):
        import plistlib

        manifest = plistlib.loads((IOS / "App/Resources/PrivacyInfo.xcprivacy").read_bytes())
        self.assertIs(manifest["NSPrivacyTracking"], False)
        self.assertEqual(manifest["NSPrivacyTrackingDomains"], [])
        collected = {
            item["NSPrivacyCollectedDataType"]: item for item in manifest["NSPrivacyCollectedDataTypes"]
        }
        self.assertEqual(
            set(collected),
            {
                "NSPrivacyCollectedDataTypeProductInteraction",
                "NSPrivacyCollectedDataTypeDeviceID",
            },
        )
        for item in collected.values():
            self.assertIs(item["NSPrivacyCollectedDataTypeLinked"], False)
            self.assertIs(item["NSPrivacyCollectedDataTypeTracking"], False)
            self.assertEqual(
                item["NSPrivacyCollectedDataTypePurposes"],
                ["NSPrivacyCollectedDataTypePurposeAnalytics"],
            )
        api = manifest["NSPrivacyAccessedAPITypes"]
        self.assertEqual(
            [(a["NSPrivacyAccessedAPIType"], a["NSPrivacyAccessedAPITypeReasons"]) for a in api],
            [("NSPrivacyAccessedAPICategoryUserDefaults", ["CA92.1"])],
        )


if __name__ == "__main__":
    unittest.main()
