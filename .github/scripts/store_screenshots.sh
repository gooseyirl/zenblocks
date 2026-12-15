#!/usr/bin/env bash
# Takes the Play Store phone screenshots on the emulator, from the debug build
# (identical to release, but debuggable so scenes can be loaded with run-as).
# Output: android/play/screenshots/phone/NN-name.png at 1080x1920 (9:16).
set -eu
PKG=com.gooseco.zenblocks
OUT=android/play/screenshots/phone
SCENES=.github/scripts/store_scenes.py
mkdir -p "$OUT" work

adb install -r app-debug.apk
# 9:16 so Play accepts them (it rejects screens longer than 2:1).
adb shell wm size 1080x1920
DENSITY=$(adb shell wm density | awk '/Physical/ {print $3}' | tr -d '\r')
SCALE=$(python3 -c "print($DENSITY / 160)")

# Tidy status bar: fixed clock, full battery, no notifications.
adb shell settings put global sysui_demo_allowed 1
adb shell am broadcast -a com.android.systemui.demo -e command enter >/dev/null
adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 0930 >/dev/null
adb shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false >/dev/null
adb shell am broadcast -a com.android.systemui.demo -e command network -e wifi show -e level 4 -e mobile hide >/dev/null
adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false >/dev/null

shot() {
  adb exec-out screencap -p > "$OUT/$1.png"
  python3 - "$OUT/$1.png" "work/$1.jpg" <<'PY' && echo "SHOT $1 $(base64 -w0 "work/$1.jpg")"
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
print("size", im.size, file=sys.stderr)
im.thumbnail((400, 900))
im.save(sys.argv[2], quality=70)
PY
}

load_scene() {
  adb shell am force-stop "$PKG"
  python3 "$SCENES" prefs "$1" work/prefs.xml
  adb push work/prefs.xml /data/local/tmp/zb.xml >/dev/null
  adb shell chmod 644 /data/local/tmp/zb.xml
  adb shell run-as "$PKG" mkdir -p shared_prefs
  adb shell run-as "$PKG" cp /data/local/tmp/zb.xml shared_prefs/zenblocks.xml
  adb shell am start -W -n "$PKG/.MainActivity" >/dev/null
  sleep 4
  # The app opens on the welcome screen: tap Begin / Continue.
  read -r L T R B < <(view_bounds "text=Begin|Continue")
  adb shell input tap $(( (L + R) / 2 )) $(( (T + B) / 2 ))
  sleep 2
}

view_bounds() {
  # uiautomator sometimes dumps before the window is ready (or a system
  # dialog is on top), so try a few times.
  for attempt in 1 2 3 4 5; do
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    adb pull /sdcard/ui.xml work/ui.xml >/dev/null 2>&1 || true
    if python3 "$SCENES" bounds work/ui.xml "$1" 2>/dev/null; then return 0; fi
    sleep 3
  done
  echo "Window when the lookup failed:" >&2
  grep -o 'package="[^"]*"' work/ui.xml | sort | uniq -c >&2 || true
  grep -o 'text="[^"]\+"' work/ui.xml >&2 || true
  adb logcat -d -b crash >&2 || true
  adb logcat -d -s ActivityManager:E AndroidRuntime:E | tail -40 >&2 || true
  python3 "$SCENES" bounds work/ui.xml "$1"
}

# Not for the store: the welcome screen, to check it (deleted again).
adb shell am force-stop "$PKG"
adb shell am start -W -n "$PKG/.MainActivity" >/dev/null
sleep 6
shot x-welcome
rm -f "$OUT/x-welcome.png"

# 1 + 2: dragging a piece that will clear a row and a column, then the clear.
load_scene drag
GV=$(view_bounds "Game board*")
read -r X0 Y0 X1 Y1 < <(python3 "$SCENES" drag "$GV" "$SCALE" 0 3 1 5 2)
adb shell input motionevent DOWN "$X0" "$Y0"
for i in 1 2 3 4 5 6 7 8; do
  adb shell input motionevent MOVE $(( X0 + (X1 - X0) * i / 8 )) $(( Y0 + (Y1 - Y0) * i / 8 ))
done
# Hold the piece a little off its landing spot, so both the lifted piece and
# its landing preview show.
adb shell input motionevent MOVE $(( X1 + 48 )) $(( Y1 - 44 ))
sleep 1
shot 01-drag
adb shell input motionevent MOVE "$X1" "$Y1"
adb shell input motionevent UP "$X1" "$Y1"
sleep 0.25
shot 02-clear

# The emulator starts with animations off. Turn the animator back on from here,
# so the scene's ambient layer (night stars) and the breathing pause show.
adb shell settings put global animator_duration_scale 1

# 3: calm board, night scene.
load_scene twilight
shot 03-twilight

# 4: level complete card.
load_scene complete
GV=$(view_bounds "Game board*")
read -r X0 Y0 X1 Y1 < <(python3 "$SCENES" drag "$GV" "$SCALE" 0 1 1 7 7)
adb shell input motionevent DOWN "$X0" "$Y0"
for i in 1 2 3 4 5 6; do
  adb shell input motionevent MOVE $(( X0 + (X1 - X0) * i / 6 )) $(( Y0 + (Y1 - Y0) * i / 6 ))
done
adb shell input motionevent UP "$X1" "$Y1"
# The breathing pause comes first (not for the store), then a tap skips to the card.
sleep 4
shot x-breath
rm -f "$OUT/x-breath.png"
adb shell input tap 540 960
sleep 2
shot 04-level-complete

# Not for the store: the progress bar glowing while the level waits for a clear.
load_scene finishing
sleep 2
shot x-finishing
rm -f "$OUT/x-finishing.png"

# 5: settings (sound styles, background).
load_scene settings
read -r L T R B < <(view_bounds "Settings")
adb shell input tap $(( (L + R) / 2 )) $(( (T + B) / 2 ))
sleep 1.5
shot 05-settings

adb shell am broadcast -a com.android.systemui.demo -e command exit >/dev/null
adb shell wm size reset
adb logcat -d -b crash | tee crash.txt
