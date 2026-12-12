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
            edits.listings().patch(packageName=PACKAGE, editId=e.id, language=language, body=fields).execute()
            print("staged listing", language, sorted(fields))
        print("committed listing edit", e.commit())


def check_icon(path):
    """Play requires a 512 x 512 PNG for the store icon."""
    data = Path(path).read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit("Store icon must be a PNG.")
    width, height = int.from_bytes(data[16:20], "big"), int.from_bytes(data[20:24], "big")
    if (width, height) != (ICON_SIZE, ICON_SIZE):
        raise SystemExit(f"Store icon must be {ICON_SIZE}x{ICON_SIZE}; got {width}x{height}.")


def cmd_icon(edits, args):
    """Read the store icon per language, or replace it with --set PNG."""
    with Edit(edits) as e:
        languages = [item["language"] for item in edits.listings().list(packageName=PACKAGE, editId=e.id).execute().get("listings", [])]
        if args.set is None:
            for language in languages:
                images = edits.images().list(packageName=PACKAGE, editId=e.id, language=language, imageType="icon").execute()
                print(language, json.dumps([{k: i.get(k) for k in ("id", "sha256")} for i in images.get("images", [])]))
            return
        require_write(args)
        check_icon(args.set)
        from googleapiclient.http import MediaFileUpload

        for language in languages:
            edits.images().deleteall(packageName=PACKAGE, editId=e.id, language=language, imageType="icon").execute()
            uploaded = edits.images().upload(
                packageName=PACKAGE, editId=e.id, language=language, imageType="icon",
                media_body=MediaFileUpload(args.set, mimetype="image/png"),
            ).execute()
            print("staged icon", language, uploaded["image"].get("sha256"))
        print("committed icon edit", e.commit())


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
    args = parser.parse_args()
    {"status": cmd_status, "upload": cmd_upload, "send": cmd_send, "listing": cmd_listing, "icon": cmd_icon}[args.command](client(), args)


if __name__ == "__main__":
    sys.exit(main())
