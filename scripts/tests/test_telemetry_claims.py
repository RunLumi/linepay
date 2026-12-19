"""Pin the documented telemetry truth (ADR 0037) so the old absolute claims cannot return unnoticed.

These checks read documents only. The code boundary is enforced by test_telemetry_boundary.py.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ADR = "docs/adr/0037-first-party-usage-telemetry.md"


def text(path):
    return (ROOT / path).read_text(encoding="utf-8")


class TelemetryClaimsTests(unittest.TestCase):
    def test_decision_record_exists_and_is_indexed(self):
        self.assertTrue((ROOT / ADR).is_file())
        self.assertIn("0037-first-party-usage-telemetry", text("docs/adr/README.md"))

    def test_root_contract_allows_only_first_party_telemetry(self):
        rule = next(line for line in text("AGENTS.md").splitlines() if line.startswith("7. "))
        self.assertIn("ADR 0037", rule)
        self.assertIn("third-party analytics/tracking SDK", rule)
        self.assertIn("never pay data", rule)
        self.assertNotIn("without a deliberate architecture decision", rule)
        # Rule 6 still keeps analytics and network out of pay calculation.
        rule6 = next(line for line in text("AGENTS.md").splitlines() if line.startswith("6. "))
        self.assertIn("network, analytics", rule6)

    def test_ios_contract_names_the_module_boundary(self):
        self.assertIn("apps/ios/Packages/LinePayTelemetry", text("apps/ios/AGENTS.md"))

    def test_user_guide_tells_workers_what_is_sent_and_how_to_stop_it(self):
        page = text("user-guide/content/privacy-and-deletion.md")
        self.assertIn("Share anonymous usage statistics", page)
        self.assertIn("They never include your pay, hours", page)
        self.assertNotIn("or analytics SDK.", page)

    def test_store_label_guidance_matches_the_decision(self):
        guidance = text("docs/release/app-store.md")
        self.assertIn("Data Not Linked to You", guidance)
        self.assertIn("Usage Data (Product Interaction)", guidance)
        self.assertIn("Identifiers (Device ID)", guidance)
        checklist = text("docs/release/checklists/ios-before-first-testflight.md")
        self.assertIn("telemetry_config.py", checklist)
        self.assertIn("CA92.1", checklist)

    def test_release_procedure_injects_secrets_without_echoing_them(self):
        procedure = text("docs/release/api-and-testflight.md")
        for name in ("TELEMETRY_ENDPOINT", "TELEMETRY_KEY", "TELEMETRY_KID"):
            self.assertIn(name, procedure)
        self.assertIn("telemetry_config.py write", procedure)
        self.assertIn("telemetry_config.py verify", procedure)

    def test_privacy_design_copy_no_longer_promises_no_network(self):
        design = text("DESIGN.md")
        self.assertIn("never write “no network”", design)
        self.assertIn("ADR 0037", design)

    def test_legal_register_reopens_the_privacy_label(self):
        legal = text("docs/legal/README.md")
        self.assertIn("ADR 0037", legal)
        self.assertIn("Data Not Linked to You", legal)

    def test_adr_states_the_boundaries(self):
        adr = text(ADR)
        for phrase in ("first_open", "telemetry_queue_loss", "There is no general `track` call",
                       "Never sent", "ADR 0013", "2 production pairs"):
            self.assertIn(phrase, adr)


if __name__ == "__main__":
    unittest.main()
