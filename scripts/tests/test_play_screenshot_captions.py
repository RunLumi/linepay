import importlib.util
import json
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
CAPTIONS = ROOT / "assets/store/source/android/1.1.1/locales"
LOCALES = ROOT / "assets/store/metadata/android/1.1.1/locales.json"


class PlayScreenshotCaptionTests(unittest.TestCase):
    """Every listing language has complete, checked screenshot captions and a recorded export."""

    def test_every_listing_language_has_checked_captions(self):
        spec = importlib.util.spec_from_file_location("check_captions", CAPTIONS / "check_captions.py")
        checker = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(checker)
        codes = [c for c in json.loads(LOCALES.read_text(encoding="utf-8")) if not c.startswith("_")]
        for code in codes:
            with self.subTest(code=code):
                self.assertEqual([], checker.problems(CAPTIONS / f"{code}.json"))

    def test_every_language_export_is_recorded(self):
        recorded = json.loads((CAPTIONS.parent / "localized-exports-sha256.json").read_text(encoding="utf-8"))
        codes = [c for c in json.loads(LOCALES.read_text(encoding="utf-8")) if not c.startswith("_")]
        self.assertEqual(sorted(codes), sorted(recorded))
        for code in codes:
            frames = [f["id"] + ".png" for f in json.loads((CAPTIONS / f"{code}.json").read_text(encoding="utf-8"))["frames"]]
            self.assertEqual(sorted(frames), sorted(recorded[code]), code)


if __name__ == "__main__":
    unittest.main()
