import importlib.util
import json
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
FOLDER = ROOT / "assets/store/metadata/android/1.1.1"


def load_validator():
    spec = importlib.util.spec_from_file_location("validate_listing", FOLDER / "validate_listing.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class PlayListingTranslationTests(unittest.TestCase):
    """Every translated Play listing stays within Play's limits and the brief's guardrails."""

    def test_every_language_has_a_valid_listing(self):
        validator = load_validator()
        codes = [code for code in json.loads((FOLDER / "locales.json").read_text(encoding="utf-8"))
                 if not code.startswith("_")]
        for code in codes:
            with self.subTest(code=code):
                path = FOLDER / f"{code}.json"
                self.assertTrue(path.is_file(), f"{code}.json is missing")
                self.assertEqual([], validator.problems(path))

    def test_reused_titles_match_the_ios_listing(self):
        locales = json.loads((FOLDER / "locales.json").read_text(encoding="utf-8"))
        for code, ios in locales.items():
            if code.startswith("_") or ios is None:
                continue
            with self.subTest(code=code):
                ios_name = json.loads((ROOT / f"assets/store/metadata/ios/1.2.0/{ios}.json")
                                      .read_text(encoding="utf-8"))["name"]
                title = json.loads((FOLDER / f"{code}.json").read_text(encoding="utf-8"))["title"]
                self.assertEqual(ios_name, title)


if __name__ == "__main__":
    unittest.main()
