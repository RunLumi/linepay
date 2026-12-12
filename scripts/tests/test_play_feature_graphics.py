import json
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/store/source/android/1.1.1"
METADATA = ROOT / "assets/store/metadata/android/1.1.1"
COMPOSER = ROOT / "scripts/compose-play-feature-graphic.swift"


def listing_codes():
    return sorted(c for c in json.loads((METADATA / "locales.json").read_text(encoding="utf-8")) if not c.startswith("_"))


class PlayFeatureGraphicTests(unittest.TestCase):
    """Every translated listing has the inputs for a localized feature graphic and a recorded export."""

    def test_composer_inputs_exist_for_every_language(self):
        self.assertTrue(COMPOSER.is_file())
        for code in listing_codes():
            with self.subTest(code=code):
                frames = json.loads((SOURCE / "locales" / f"{code}.json").read_text(encoding="utf-8"))["frames"]
                first = [f for f in frames if f["id"] == "01-paycheck-check"]
                self.assertEqual(1, len(first))
                self.assertTrue(first[0]["headline"].strip() and first[0]["caption"].strip())
                title = json.loads((METADATA / f"{code}.json").read_text(encoding="utf-8"))["title"]
                self.assertTrue(title.startswith("Paycheck Audit"), title)

    def test_every_language_export_is_recorded(self):
        recorded = json.loads((SOURCE / "localized-feature-graphics-sha256.json").read_text(encoding="utf-8"))
        self.assertEqual(listing_codes(), sorted(recorded))
        for code, digest in recorded.items():
            self.assertRegex(digest, r"^[0-9a-f]{64}$", code)


if __name__ == "__main__":
    unittest.main()
