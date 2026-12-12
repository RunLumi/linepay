"""Offline checks only: a fake Play edits client; no Google account changes."""

import importlib.util
import io
import json
from pathlib import Path
import sys
import tempfile
import types
import unittest
from argparse import Namespace
from contextlib import redirect_stdout

spec = importlib.util.spec_from_file_location("play_api", Path(__file__).parents[1] / "play-api.py")
api = importlib.util.module_from_spec(spec)
spec.loader.exec_module(api)

# upload() imports MediaFileUpload lazily; give it a stand-in so no Google library is needed.
fake_http = types.ModuleType("googleapiclient.http")
fake_http.MediaFileUpload = lambda path, **kwargs: ("media", path)
sys.modules.setdefault("googleapiclient", types.ModuleType("googleapiclient"))
sys.modules["googleapiclient.http"] = fake_http


class Call:
    def __init__(self, result):
        self.result = result

    def execute(self):
        return self.result


class FakeEdits:
    """Records Play edit calls; tracks live in `self.tracks_state`."""

    def __init__(self, tracks=None, bundle_version=3):
        self.tracks_state = tracks or {}
        self.bundle_version = bundle_version
        self.log = []
        self.listings_state = {}

    def insert(self, **kw):
        self.log.append("insert")
        return Call({"id": "e1"})

    def delete(self, **kw):
        self.log.append("delete")
        return Call({})

    def commit(self, **kw):
        self.log.append("commit")
        return Call({"id": "e1"})

    def tracks(self):
        outer = self

        class Tracks:
            def get(self, track, **kw):
                return Call({"track": track, "releases": outer.tracks_state.get(track, [])})

            def update(self, track, body, **kw):
                outer.log.append(("update", track))
                outer.tracks_state[track] = body["releases"]
                return Call(body)

        return Tracks()

    def bundles(self):
        outer = self

        class Bundles:
            def upload(self, **kw):
                outer.log.append("upload")
                return Call({"versionCode": outer.bundle_version, "sha256": "x"})

        return Bundles()

    def deobfuscationfiles(self):
        outer = self

        class Files:
            def upload(self, apkVersionCode, deobfuscationFileType, **kw):
                outer.log.append(("mapping", apkVersionCode, deobfuscationFileType))
                return Call({})

        return Files()

    def images(self):
        outer = self

        class Images:
            def list(self, **kw):
                return Call({"images": []})

            def deleteall(self, language, imageType, **kw):
                outer.log.append(("deleteall", language, imageType))
                return Call({})

            def upload(self, language, imageType, **kw):
                outer.log.append(("image", language, imageType))
                return Call({"image": {"sha256": "x"}})

        return Images()

    def listings(self):
        outer = self

        class Listings:
            def list(self, **kw):
                return Call({"listings": [{"language": "en-US"}]})

            def patch(self, language, body, **kw):
                outer.log.append(("patch", language))
                outer.listings_state[language] = body
                return Call(body)

            def update(self, language, body, **kw):
                outer.log.append(("update", language))
                outer.listings_state[language] = body
                return Call(body)

        return Listings()


def run(fn, edits, **args):
    with redirect_stdout(io.StringIO()):
        fn(edits, Namespace(**args))


COMPLETED_V2 = {"name": "1.0.1 (2)", "status": "completed", "versionCodes": ["2"]}


class PlayAPITests(unittest.TestCase):
    def notes(self):
        handle = tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False)
        handle.write("Notes")
        handle.close()
        return handle.name

    def test_writes_need_allow_write(self):
        with self.assertRaises(SystemExit):
            run(api.cmd_send, FakeEdits(), allow_write=False, version_code=3, track="production")

    def test_upload_stages_draft_and_keeps_live_release(self):
        edits = FakeEdits({"production": [COMPLETED_V2, {"status": "draft"}]})
        run(api.cmd_upload, edits, allow_write=True, aab="a.aab", version_code=3, name="1.1.0 (3)",
            notes_file=self.notes(), language="en-US", track="production", mapping="mapping.txt")
        self.assertIn(("mapping", 3, "proguard"), edits.log)
        releases = edits.tracks_state["production"]
        self.assertEqual(releases[0], COMPLETED_V2)
        self.assertEqual(releases[1]["status"], "draft")
        self.assertEqual(releases[1]["versionCodes"], ["3"])
        self.assertEqual(len(releases), 2, "stale console drafts are dropped")
        self.assertIn("commit", edits.log)

    def test_upload_rejects_long_release_name(self):
        with self.assertRaises(SystemExit):
            run(api.cmd_upload, FakeEdits(), allow_write=True, aab="a.aab", version_code=3, name="x" * 51,
                notes_file=self.notes(), language="en-US", track="production", mapping=None)

    def test_upload_wrong_version_discards_edit(self):
        edits = FakeEdits(bundle_version=2)
        with self.assertRaises(SystemExit):
            run(api.cmd_upload, edits, allow_write=True, aab="a.aab", version_code=3, name="1.1.0 (3)",
                notes_file=self.notes(), language="en-US", track="production", mapping="mapping.txt")
        self.assertNotIn("commit", edits.log)
        self.assertFalse(any(isinstance(item, tuple) and item[0] == "mapping" for item in edits.log))
        self.assertEqual(edits.log[-1], "delete")

    def test_send_makes_draft_the_single_completed_release(self):
        draft = {"name": "1.1.0 (3)", "status": "draft", "versionCodes": ["3"]}
        edits = FakeEdits({"production": [COMPLETED_V2, draft]})
        run(api.cmd_send, edits, allow_write=True, version_code=3, track="production")
        self.assertEqual(edits.tracks_state["production"], [{**draft, "status": "completed"}])

    def test_send_refuses_without_matching_draft(self):
        edits = FakeEdits({"production": [COMPLETED_V2]})
        with self.assertRaises(SystemExit):
            run(api.cmd_send, edits, allow_write=True, version_code=3, track="production")
        self.assertNotIn("commit", edits.log)

    def test_listing_rejects_over_limit_and_unknown_fields(self):
        for fields in ({"title": "x" * 31}, {"video": "https://example.com"}):
            path = Path(tempfile.mkdtemp()) / "listing.json"
            path.write_text(json.dumps({"en-US": fields}))
            edits = FakeEdits()
            with self.subTest(fields=list(fields)), self.assertRaises(SystemExit):
                run(api.cmd_listing, edits, allow_write=True, set_file=str(path))
            self.assertNotIn("commit", edits.log)

    def test_listing_patch_commits(self):
        path = Path(tempfile.mkdtemp()) / "listing.json"
        path.write_text(json.dumps({"en-US": {"shortDescription": "Check your paycheck."}}))
        edits = FakeEdits()
        run(api.cmd_listing, edits, allow_write=True, set_file=str(path))
        self.assertEqual(edits.listings_state["en-US"], {"shortDescription": "Check your paycheck."})
        self.assertIn("commit", edits.log)


    def png(self, size, height=None):
        import struct
        import zlib
        height = height or size
        row = b"\x00" + b"\x00\x80\x80" * size
        def chunk(kind, data):
            return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
        data = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, height, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(row * height)) + chunk(b"IEND", b""))
        path = Path(tempfile.mkdtemp()) / f"image-{size}x{height}.png"
        path.write_bytes(data)
        return str(path)

    def test_icon_replaces_every_language_and_commits(self):
        edits = FakeEdits()
        run(api.cmd_icon, edits, allow_write=True, set=self.png(512))
        self.assertIn(("deleteall", "en-US", "icon"), edits.log)
        self.assertIn(("image", "en-US", "icon"), edits.log)
        self.assertIn("commit", edits.log)

    def test_icon_rejects_wrong_size_and_non_png(self):
        bad = Path(tempfile.mkdtemp()) / "icon.jpg"
        bad.write_bytes(b"not a png")
        for path in (self.png(256), str(bad)):
            edits = FakeEdits()
            with self.subTest(path=path), self.assertRaises(SystemExit):
                run(api.cmd_icon, edits, allow_write=True, set=path)
            self.assertNotIn("commit", edits.log)
            self.assertNotIn(("image", "en-US", "icon"), edits.log)

    def test_icon_write_needs_allow_write(self):
        with self.assertRaises(SystemExit):
            run(api.cmd_icon, FakeEdits(), allow_write=False, set=self.png(512))


    def test_screenshots_replace_in_order_and_commit(self):
        edits = FakeEdits()
        shots = [self.png(540, 960), self.png(540, 960), self.png(540, 960)]
        run(api.cmd_images, edits, allow_write=True, type="phoneScreenshots", set=shots)
        self.assertIn(("deleteall", "en-US", "phoneScreenshots"), edits.log)
        self.assertEqual(3, edits.log.count(("image", "en-US", "phoneScreenshots")))
        self.assertIn("commit", edits.log)

    def test_feature_graphic_needs_exact_size(self):
        edits = FakeEdits()
        run(api.cmd_images, edits, allow_write=True, type="featureGraphic", set=[self.png(1024, 500)])
        self.assertIn("commit", edits.log)
        refused = FakeEdits()
        with self.assertRaises(SystemExit):
            run(api.cmd_images, refused, allow_write=True, type="featureGraphic", set=[self.png(1024, 512)])
        self.assertNotIn("commit", refused.log)

    def test_screenshots_refuse_bad_ratio_or_count(self):
        for shots in ([self.png(400, 900), self.png(400, 900)], [self.png(540, 960)]):
            edits = FakeEdits()
            with self.subTest(count=len(shots)), self.assertRaises(SystemExit):
                run(api.cmd_images, edits, allow_write=True, type="phoneScreenshots", set=shots)
            self.assertNotIn("commit", edits.log)
            self.assertNotIn(("deleteall", "en-US", "phoneScreenshots"), edits.log)


    def listing_file(self, changes):
        path = Path(tempfile.mkdtemp()) / "listings.json"
        path.write_text(json.dumps(changes), encoding="utf-8")
        return str(path)

    def test_listing_patches_existing_and_adds_new_languages(self):
        edits = FakeEdits()
        full = {"title": "Paycheck Audit", "shortDescription": "Kurz", "fullDescription": "Lang"}
        run(api.cmd_listing, edits, allow_write=True,
            set_file=self.listing_file({"en-US": {"title": "Paycheck Audit"}, "de-DE": full}))
        self.assertIn(("patch", "en-US"), edits.log)
        self.assertIn(("update", "de-DE"), edits.log)
        self.assertEqual("de-DE", edits.listings_state["de-DE"]["language"])
        self.assertIn("commit", edits.log)

    def test_new_language_needs_every_field_before_anything_is_staged(self):
        edits = FakeEdits()
        with self.assertRaises(SystemExit):
            run(api.cmd_listing, edits, allow_write=True,
                set_file=self.listing_file({"en-US": {"title": "Paycheck Audit"}, "fr-FR": {"title": "Paycheck Audit"}}))
        self.assertNotIn("commit", edits.log)


    def test_set_dir_replaces_only_named_languages(self):
        root = Path(tempfile.mkdtemp())
        (root / "en-US").mkdir()
        for name in ("01.png", "02.png"):
            Path(self.png(540, 960)).rename(root / "en-US" / name)
        edits = FakeEdits()
        run(api.cmd_images, edits, allow_write=True, type="phoneScreenshots", set=None, set_dir=str(root))
        self.assertEqual(2, edits.log.count(("image", "en-US", "phoneScreenshots")))
        self.assertIn("commit", edits.log)

    def test_set_dir_refuses_a_language_without_a_listing(self):
        root = Path(tempfile.mkdtemp())
        (root / "xx-XX").mkdir()
        for name in ("01.png", "02.png"):
            Path(self.png(540, 960)).rename(root / "xx-XX" / name)
        edits = FakeEdits()
        with self.assertRaises(SystemExit):
            run(api.cmd_images, edits, allow_write=True, type="phoneScreenshots", set=None, set_dir=str(root))
        self.assertNotIn("commit", edits.log)
        self.assertFalse(any(entry[0] == "deleteall" for entry in edits.log if isinstance(entry, tuple)))


if __name__ == "__main__":
    unittest.main()
