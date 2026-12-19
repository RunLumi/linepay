import importlib.util
import plistlib
import stat
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "telemetry_config.py"
spec = importlib.util.spec_from_file_location("telemetry_config", SCRIPT)
config = importlib.util.module_from_spec(spec)
sys.modules["telemetry_config"] = config
spec.loader.exec_module(config)

# Published test key from the telemetry service's wire vector. Not a real ingestion key.
KEY = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"


class EndpointTests(unittest.TestCase):
    def test_accepts_base_url_bare_host_and_ingest_url(self):
        for value in (
            "https://telemetry.runlumi.app",
            "https://telemetry.runlumi.app/",
            "telemetry.runlumi.app",
            "https://telemetry.runlumi.app/v1/ingest",
            " HTTPS://Telemetry.RunLumi.app ",
        ):
            self.assertEqual(config.normalize_endpoint(value), "telemetry.runlumi.app", value)

    def test_rejects_unsafe_endpoints_without_echoing_them(self):
        for value in (
            "",
            "http://telemetry.runlumi.app",
            "https://user:pw@telemetry.runlumi.app",
            "https://telemetry.runlumi.app:8443",
            "https://telemetry.runlumi.app/other",
            "https://telemetry.runlumi.app?x=1",
            "https://localhost",
            "$(LINEPAY_TELEMETRY_ENDPOINT)",
        ):
            with self.assertRaises(config.ConfigError) as caught:
                config.normalize_endpoint(value)
            if value.strip():
                self.assertNotIn(value, str(caught.exception))


class KeyTests(unittest.TestCase):
    def test_key_must_be_32_bytes_of_base64url(self):
        self.assertEqual(config.normalize_key(KEY), KEY)
        self.assertEqual(config.normalize_key(KEY + "="), KEY)
        for value in ("", "AAEC", KEY + "A", "$(KEY)", "not base64!"):
            with self.assertRaises(config.ConfigError):
                config.normalize_key(value)

    def test_standard_base64_is_converted(self):
        standard = "+/" + KEY[2:]
        self.assertEqual(config.normalize_key(standard), "-_" + KEY[2:])

    def test_key_id(self):
        self.assertEqual(config.normalize_kid(" v1 "), "v1")
        for value in ("", "has space", "a" * 33, "bad/slash"):
            with self.assertRaises(config.ConfigError):
                config.normalize_kid(value)


class WriteTests(unittest.TestCase):
    def test_write_creates_private_xcconfig_with_bare_host(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "Telemetry.local.xcconfig"
            config.write(
                {
                    "TELEMETRY_ENDPOINT": "https://telemetry.runlumi.app",
                    "TELEMETRY_KEY": KEY,
                    "TELEMETRY_KID": "v1",
                },
                destination,
            )
            text = destination.read_text()
            self.assertIn("LINEPAY_TELEMETRY_ENDPOINT = telemetry.runlumi.app\n", text)
            self.assertNotIn("//", text.replace("// Written by", ""))
            self.assertEqual(stat.S_IMODE(destination.stat().st_mode), 0o600)
            self.assertTrue(config.is_configured(destination))

    def test_write_refuses_missing_variables_and_names_only_the_variable(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(config.ConfigError) as caught:
                config.write({"TELEMETRY_ENDPOINT": "x.example.com"}, Path(directory) / "x")
            self.assertIn("TELEMETRY_KEY", str(caught.exception))

    def test_unconfigured_file_is_not_configured(self):
        self.assertFalse(config.is_configured(Path("/nonexistent/Telemetry.local.xcconfig")))

    def test_local_file_is_gitignored(self):
        ignore = (Path(config.ROOT) / ".gitignore").read_text()
        self.assertIn("apps/ios/Config/Telemetry.local.xcconfig", ignore)


class VerifyTests(unittest.TestCase):
    def bundle(self, **overrides):
        info = {
            "LinePayTelemetryEndpoint": "telemetry.runlumi.app",
            "LinePayTelemetryKey": KEY,
            "LinePayTelemetryKeyID": "v1",
            "LinePayTelemetryEnvironment": "production",
        }
        info.update(overrides)
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        (Path(directory.name) / "Info.plist").write_bytes(plistlib.dumps(info))
        return Path(directory.name)

    def test_complete_production_bundle_passes(self):
        self.assertEqual(config.verify(self.bundle()), [])

    def test_unexpanded_or_empty_values_fail(self):
        for value in ("", "$(LINEPAY_TELEMETRY_KEY_ID)"):
            problems = config.verify(self.bundle(LinePayTelemetryKeyID=value))
            self.assertTrue(problems, value)

    def test_development_environment_fails_a_release_check(self):
        self.assertTrue(config.verify(self.bundle(LinePayTelemetryEnvironment="development")))

    def test_problems_never_contain_values(self):
        problems = config.verify(self.bundle(LinePayTelemetryKey="short-secret-value"))
        self.assertTrue(problems)
        self.assertFalse(any("short-secret-value" in problem for problem in problems))


if __name__ == "__main__":
    unittest.main()
