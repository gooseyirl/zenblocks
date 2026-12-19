"""Draws the iOS app icon (1024x1024, no transparency: iOS rounds the corners
itself) and the welcome-screen logo, from the same art as the Android icon.

Usage: python3 tools/make_ios_icon.py ios/ZenBlocks/Assets.xcassets
"""
import os, sys

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, "make_icon.py")).read()
# Only the drawing functions: the Android script writes files when run.
art = src.split("res, extra = sys.argv[1], sys.argv[2]")[0]
ns = {}
exec(compile(art, "make_icon.py", "exec"), ns)

assets = sys.argv[1]
icon = ns["background"](1024)
icon.alpha_composite(ns["foreground"](1024, 1.25))
icon.convert("RGB").save(os.path.join(assets, "AppIcon.appiconset", "AppIcon-1024.png"))
for scale in (1, 2, 3):
    suffix = "" if scale == 1 else f"@{scale}x"
    ns["foreground"](120 * scale, 1.25).save(os.path.join(assets, "WelcomeLogo.imageset", f"WelcomeLogo{suffix}.png"))
