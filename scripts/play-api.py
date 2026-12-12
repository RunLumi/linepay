#!/usr/bin/env python3
"""Google Play Developer API client for com.streamentry.linepay.android.

Reads by default. Every write needs --allow-write and the owner's authorization for
that exact action. Uploads are staged as draft releases; sending a draft to review is
a separate `send` command. Never prints the service-account key or access tokens.

Needs google-api-python-client and google-auth, plus LINEPAY_PLAY_SERVICE_ACCOUNT_JSON
pointing at an existing service-account key stored outside this repository.
"""

import argparse
import json
import os
import sys
from pathlib import Path

PACKAGE = "com.streamentry.linepay.android"
SCOPE = "https://www.googleapis.com/auth/androidpublisher"
TRACKS = {"internal", "alpha", "beta", "production"}
LISTING_FIELDS = {"title": 30, "shortDescription": 80, "fullDescription": 4000}
ICON_SIZE = 512
RELEASE_NAME_MAX = 50


def client():
    key = os.environ.get("LINEPAY_PLAY_SERVICE_ACCOUNT_JSON")
    if not key or not Path(key).is_file():
        raise SystemExit("Set LINEPAY_PLAY_SERVICE_ACCOUNT_JSON to an existing service-account key file.")
    from google.oauth2 import service_account
    from googleapiclient.discovery import build

    creds = service_account.Credentials.from_service_account_file(key, scopes=[SCOPE])
    return build("androidpublisher", "v3", credentials=creds, cache_discovery=False).edits()


class Edit:
    """One Play edit: committed only when `commit()` is called, deleted otherwise."""

    def __init__(self, edits):
        self.edits = edits
        self.id = edits.insert(packageName=PACKAGE, body={}).execute()["id"]
        self.committed = False

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        if not self.committed:
            self.edits.delete(packageName=PACKAGE, editId=self.id).execute()
        return False

    def commit(self):
        result = self.edits.commit(packageName=PACKAGE, editId=self.id).execute()
        self.committed = True
        return result["id"]


def require_write(args):
    if not args.allow_write:
        raise SystemExit("Writes need --allow-write and the owner's authorization for this exact action.")


def summarize(track):
    return [
        {k: r.get(k) for k in ("name", "status", "versionCodes", "userFraction") if r.get(k) is not None}
        for r in track.get("releases", [])
    ]


def cmd_status(edits, args):
    with Edit(edits) as e:
        for name in sorted(TRACKS):
            track = edits.tracks().get(packageName=PACKAGE, editId=e.id, track=name).execute()
            print(name, json.dumps(summarize(track), ensure_ascii=False))


def cmd_upload(edits, args):
    require_write(args)
    if len(args.name) > RELEASE_NAME_MAX:
        raise SystemExit(f"Release name is over Play's {RELEASE_NAME_MAX}-character limit.")
    notes = Path(args.notes_file).read_text(encoding="utf-8").strip()
    from googleapiclient.http import MediaFileUpload

    with Edit(edits) as e:
        bundle = edits.bundles().upload(
            packageName=PACKAGE, editId=e.id,
            media_body=MediaFileUpload(args.aab, mimetype="application/octet-stream", resumable=True),
        ).execute()
        print("uploaded", json.dumps(bundle))
        if bundle["versionCode"] != args.version_code:
            raise SystemExit(f"Bundle versionCode {bundle['versionCode']} != expected {args.version_code}.")
        if args.mapping:
            edits.deobfuscationfiles().upload(
                packageName=PACKAGE, editId=e.id, apkVersionCode=args.version_code,
                deobfuscationFileType="proguard",
                media_body=MediaFileUpload(args.mapping, mimetype="application/octet-stream", resumable=True),
            ).execute()
            print("uploaded R8 mapping for versionCode", args.version_code)
        track = edits.tracks().get(packageName=PACKAGE, editId=e.id, track=args.track).execute()
        kept = [r for r in track.get("releases", []) if r.get("status") != "draft"]
        draft = {
            "name": args.name, "versionCodes": [str(args.version_code)], "status": "draft",
            "releaseNotes": [{"language": args.language, "text": notes}],
        }
        edits.tracks().update(
            packageName=PACKAGE, editId=e.id, track=args.track,
            body={"track": args.track, "releases": kept + [draft]},
        ).execute()
        print("committed draft edit", e.commit())


def cmd_send(edits, args):
    """Turn the draft for --version-code into the track's single completed release."""
    require_write(args)
    with Edit(edits) as e:
        track = edits.tracks().get(packageName=PACKAGE, editId=e.id, track=args.track).execute()
        drafts = [r for r in track.get("releases", [])
                  if r.get("versionCodes") == [str(args.version_code)] and r.get("status") == "draft"]
        if len(drafts) != 1:
            raise SystemExit(f"Expected one draft for versionCode {args.version_code}; found {summarize(track)}.")
        release = {**drafts[0], "status": "completed"}
        edits.tracks().update(
            packageName=PACKAGE, editId=e.id, track=args.track,
            body={"track": args.track, "releases": [release]},
        ).execute()
        print("committed send edit", e.commit())
    cmd_status(edits, args)


def cmd_listing(edits, args):
    with Edit(edits) as e:
        if args.set_file is None:
            for item in edits.listings().list(packageName=PACKAGE, editId=e.id).execute().get("listings", []):
                print(json.dumps(item, ensure_ascii=False))
            return
        require_write(args)
        changes = json.loads(Path(args.set_file).read_text(encoding="utf-8"))
        for language, fields in changes.items():
            for field, value in fields.items():
                limit = LISTING_FIELDS.get(field)
                if limit is None or len(value) > limit:
                    raise SystemExit(f"{language}.{field}: unknown field or over {limit} characters.")
        existing = {item["language"] for item in edits.listings().list(packageName=PACKAGE, editId=e.id).execute().get("listings", [])}
        for language, fields in changes.items():
            if language in existing:
                edits.listings().patch(packageName=PACKAGE, editId=e.id, language=language, body=fields).execute()
                print("staged listing", language, sorted(fields))
                continue
            # patch only edits an existing language; a new language is created with update,
            # which needs at least the title and both descriptions.
            missing = sorted(set(LISTING_FIELDS) - set(fields))
            if missing:
                raise SystemExit(f"{language}: a new listing language needs {missing}.")
            edits.listings().update(packageName=PACKAGE, editId=e.id, language=language, body={**fields, "language": language}).execute()
            print("added listing", language)
        print("committed listing edit", e.commit())


# Play's store-image rules: exact sizes for the icon and feature graphic, and for screenshots
# 320-3840 px per side, at most 2:1, 2-8 images.
IMAGE_RULES = {
    "icon": {"exact": (ICON_SIZE, ICON_SIZE), "count": (1, 1), "formats": ("png",)},
    "featureGraphic": {"exact": (1024, 500), "count": (1, 1), "formats": ("png", "jpeg")},
    "phoneScreenshots": {"exact": None, "count": (2, 8), "formats": ("png", "jpeg")},
}


def image_size(path):
    """Return (format, width, height) for a PNG or baseline/progressive JPEG."""
    data = Path(path).read_bytes()
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return "png", int.from_bytes(data[16:20], "big"), int.from_bytes(data[20:24], "big")
    if data[:2] == b"\xff\xd8":
        i = 2
        while i + 9 < len(data):
            if data[i] != 0xFF:
                break
            marker, length = data[i + 1], int.from_bytes(data[i + 2:i + 4], "big")
            if marker in (0xC0, 0xC1, 0xC2):
                return "jpeg", int.from_bytes(data[i + 7:i + 9], "big"), int.from_bytes(data[i + 5:i + 7], "big")
            i += 2 + length
    raise SystemExit(f"{path}: store images must be PNG or JPEG.")


def check_images(image_type, paths):
    rule = IMAGE_RULES[image_type]
    low, high = rule["count"]
    if not low <= len(paths) <= high:
        raise SystemExit(f"{image_type} needs {low}-{high} image(s); got {len(paths)}.")
    for path in paths:
        kind, width, height = image_size(path)
        if kind not in rule["formats"]:
            raise SystemExit(f"{path}: {image_type} must be {' or '.join(rule['formats']).upper()}.")
        if rule["exact"] and (width, height) != rule["exact"]:
            raise SystemExit(f"{path}: {image_type} must be {rule['exact'][0]}x{rule['exact'][1]}; got {width}x{height}.")
        if not rule["exact"] and (min(width, height) < 320 or max(width, height) > 3840 or max(width, height) > 2 * min(width, height)):
            raise SystemExit(f"{path}: screenshots need 320-3840 px per side and at most 2:1; got {width}x{height}.")


def replace_images(edits, args, image_type, paths, per_language=None):
    """Read store images per language, or replace them and commit.

    `paths` go to every listing language. `per_language` ({language: [paths]}) replaces only the
    languages it names; every other language keeps its images.
    """
    with Edit(edits) as e:
        languages = [item["language"] for item in edits.listings().list(packageName=PACKAGE, editId=e.id).execute().get("listings", [])]
        if per_language is not None:
            require_write(args)
            unknown = sorted(set(per_language) - set(languages))
            if unknown:
                raise SystemExit(f"no listing for {unknown}; add the listing language first.")
            for language in sorted(per_language):
                check_images(image_type, per_language[language])
            from googleapiclient.http import MediaFileUpload

            for language in sorted(per_language):
                edits.images().deleteall(packageName=PACKAGE, editId=e.id, language=language, imageType=image_type).execute()
                for path in per_language[language]:
                    kind, _, _ = image_size(path)
                    edits.images().upload(
                        packageName=PACKAGE, editId=e.id, language=language, imageType=image_type,
                        media_body=MediaFileUpload(path, mimetype=f"image/{kind}"),
                    ).execute()
                print("staged", image_type, language, len(per_language[language]))
            print(f"committed {image_type} edit", e.commit())
            return
        if not paths:
            for language in languages:
                images = edits.images().list(packageName=PACKAGE, editId=e.id, language=language, imageType=image_type).execute()
                print(language, image_type, json.dumps([{k: i.get(k) for k in ("id", "sha256")} for i in images.get("images", [])]))
            return
        require_write(args)
        check_images(image_type, paths)
        from googleapiclient.http import MediaFileUpload

        for language in languages:
            edits.images().deleteall(packageName=PACKAGE, editId=e.id, language=language, imageType=image_type).execute()
            for path in paths:
                kind, _, _ = image_size(path)
                uploaded = edits.images().upload(
                    packageName=PACKAGE, editId=e.id, language=language, imageType=image_type,
                    media_body=MediaFileUpload(path, mimetype=f"image/{kind}"),
                ).execute()
                print("staged", image_type, language, uploaded["image"].get("sha256"))
        print(f"committed {image_type} edit", e.commit())


def cmd_icon(edits, args):
    """Read the store icon, or replace it with --set PNG."""
    replace_images(edits, args, "icon", [args.set] if args.set else [])


def cmd_images(edits, args):
    """Read or replace the feature graphic or phone screenshots, in the order given.

    --set-dir DIR takes DIR/<language>/ folders and replaces only those languages, each with its
    own images in file-name order.
    """
    if getattr(args, "set_dir", None):
        if args.set:
            raise SystemExit("use --set or --set-dir, not both.")
        root = Path(args.set_dir)
        per_language = {folder.name: [str(p) for p in sorted(folder.iterdir()) if p.suffix.lower() in (".png", ".jpg", ".jpeg")]
                        for folder in sorted(root.iterdir()) if folder.is_dir()}
        if not per_language:
            raise SystemExit(f"{root} has no language folders.")
        replace_images(edits, args, args.type, [], per_language)
        return
    replace_images(edits, args, args.type, args.set or [])

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--allow-write", action="store_true")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("status", help="Read every track's releases.")
    up = sub.add_parser("upload", help="Upload an AAB and stage it as a draft release.")
    up.add_argument("--aab", required=True)
    up.add_argument("--version-code", type=int, required=True)
    up.add_argument("--name", required=True)
    up.add_argument("--notes-file", required=True)
    up.add_argument("--mapping", help="R8 mapping.txt, so Play can deobfuscate crash reports.")
    up.add_argument("--language", default="en-US")
    up.add_argument("--track", choices=sorted(TRACKS), default="production")
    send = sub.add_parser("send", help="Send a staged draft release for review.")
    send.add_argument("--version-code", type=int, required=True)
    send.add_argument("--track", choices=sorted(TRACKS), default="production")
    listing = sub.add_parser("listing", help="Read listings, or patch them from a JSON file.")
    listing.add_argument("--set-file", help='JSON like {"en-US": {"shortDescription": "..."}}')
    icon = sub.add_parser("icon", help="Read the store icon, or replace it with a 512x512 PNG.")
    icon.add_argument("--set", help="512x512 PNG to use as the store icon in every listing language.")
    images = sub.add_parser("images", help="Read or replace the feature graphic or phone screenshots.")
    images.add_argument("--type", required=True, choices=["featureGraphic", "phoneScreenshots"])
    images.add_argument("--set", nargs="+", help="Image file(s) to use, in display order, in every listing language.")
    images.add_argument("--set-dir", help="Folder of <language>/ subfolders; replaces only those languages.")
    args = parser.parse_args()
    {"status": cmd_status, "upload": cmd_upload, "send": cmd_send, "listing": cmd_listing, "icon": cmd_icon, "images": cmd_images}[args.command](client(), args)


if __name__ == "__main__":
    sys.exit(main())
