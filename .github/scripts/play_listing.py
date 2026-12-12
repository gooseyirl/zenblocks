#!/usr/bin/env python3
"""Uploads the Play Store listing from the repo: title, short and full
description, icon, feature graphic and phone screenshots.

Usage: play_listing.py PACKAGE PLAY_DIR [--check]
PLAY_DIR holds listing/<language>/{title,short_description,full_description}.txt,
ic_launcher_512.png, feature_graphic.png and screenshots/phone/*.png.
--check only validates the files against Play's limits (no upload, no key).
Reads the service account key from $PLAY_SERVICE_ACCOUNT_JSON.
"""
import glob
import json
import os
import struct
import sys

API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
UPLOAD = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications"
LIMITS = {"title": 30, "short_description": 80, "full_description": 4000}


def png_size(path):
    with open(path, "rb") as f:
        head = f.read(24)
    if head[:8] != b"\x89PNG\r\n\x1a\n":
        sys.exit(f"{path} is not a PNG")
    return struct.unpack(">II", head[16:24])


def read_listing(play_dir):
    listings = {}
    for lang_dir in sorted(glob.glob(os.path.join(play_dir, "listing", "*"))):
        lang = os.path.basename(lang_dir)
        texts = {}
        for name, limit in LIMITS.items():
            text = open(os.path.join(lang_dir, f"{name}.txt"), encoding="utf-8").read().strip()
            if not text or len(text) > limit:
                sys.exit(f"{lang}/{name}.txt must be 1-{limit} characters, is {len(text)}")
            texts[name] = text
        listings[lang] = texts
    if not listings:
        sys.exit(f"No listings under {play_dir}/listing")
    return listings


def read_images(play_dir):
    icon = os.path.join(play_dir, "ic_launcher_512.png")
    feature = os.path.join(play_dir, "feature_graphic.png")
    shots = sorted(glob.glob(os.path.join(play_dir, "screenshots", "phone", "*.png")))
    if png_size(icon) != (512, 512):
        sys.exit("Icon must be 512x512")
    if png_size(feature) != (1024, 500):
        sys.exit("Feature graphic must be 1024x500")
    if not 2 <= len(shots) <= 8:
        sys.exit(f"Need 2-8 phone screenshots, found {len(shots)}")
    for s in shots:
        w, h = png_size(s)
        if min(w, h) < 320 or max(w, h) > 3840 or max(w, h) > 2 * min(w, h):
            sys.exit(f"{s} is {w}x{h}: sides must be 320-3840 px and at most 2:1")
    return {"icon": [icon], "featureGraphic": [feature], "phoneScreenshots": shots}


def check(resp):
    if not resp.ok:
        sys.exit(f"Play API error {resp.status_code}: {resp.text}")
    return resp.json() if resp.text else {}


def main():
    package, play_dir = sys.argv[1], sys.argv[2]
    listings = read_listing(play_dir)
    images = read_images(play_dir)
    print(f"Listing OK: {', '.join(listings)}; {len(images['phoneScreenshots'])} screenshots.")
    if "--check" in sys.argv:
        return

    from google.auth.transport.requests import AuthorizedSession
    from google.oauth2 import service_account

    creds = service_account.Credentials.from_service_account_info(
        json.loads(os.environ["PLAY_SERVICE_ACCOUNT_JSON"]),
        scopes=["https://www.googleapis.com/auth/androidpublisher"],
    )
    session = AuthorizedSession(creds)
    edit = check(session.post(f"{API}/{package}/edits"))["id"]
    base = f"{API}/{package}/edits/{edit}"
    upload_base = f"{UPLOAD}/{package}/edits/{edit}"

    for lang, t in listings.items():
        check(session.put(f"{base}/listings/{lang}", json={
            "language": lang,
            "title": t["title"],
            "shortDescription": t["short_description"],
            "fullDescription": t["full_description"],
        }))
        print(f"{lang}: text updated")
        for image_type, files in images.items():
            check(session.delete(f"{base}/listings/{lang}/{image_type}"))
            for path in files:
                with open(path, "rb") as f:
                    check(session.post(
                        f"{upload_base}/listings/{lang}/{image_type}?uploadType=media",
                        data=f.read(), headers={"Content-Type": "image/png"},
                    ))
            print(f"{lang}: {image_type} x{len(files)} uploaded")

    check(session.post(f"{base}:commit"))
    print("Store listing committed. Changes to a published app go to Google for review.")


if __name__ == "__main__":
    main()
