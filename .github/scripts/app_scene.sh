#!/usr/bin/env bash
# Zen Blocks opens its scenes by writing a saved game into the debug build's
# SharedPreferences (store_scenes.py, run-as) and tapping Begin / Continue,
# rather than with --es demo. Sourced by android_scenes.sh.
SCENES=.github/scripts/store_scenes.py
mkdir -p work

open_scene() {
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
    dismiss_anr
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

# Older name, used by app_store_shots.sh.
load_scene() { open_scene "$@"; }
