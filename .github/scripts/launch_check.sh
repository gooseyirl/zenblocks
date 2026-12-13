#!/usr/bin/env bash
# Installs the release APK, opens it, drags pieces from the tray onto the
# board for a while, and records any crash. Screenshots go to screenshots/.
set -u
PKG=com.gooseco.zenblocks
mkdir -p screenshots
shot() {
  adb exec-out screencap -p > "screenshots/$1.png" || return 0
  # Also print a small JPEG into the log, so the screenshots can be looked at
  # from places that can read logs but not download artifacts.
  python3 - "screenshots/$1.png" "screenshots/$1.jpg" <<'PY' && echo "SHOT $1 $(base64 -w0 "screenshots/$1.jpg")"
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
im.thumbnail((400, 900))
im.save(sys.argv[2], quality=70)
PY
}
check() {
  echo "----- crash buffer ($1) -----"
  adb logcat -d -b crash | tee -a crash.txt
  if adb shell pidof "$PKG" >/dev/null; then echo "RESULT $1: running"; else echo "RESULT $1: NOT RUNNING"; fi
}

adb install -r new.apk
adb logcat -c
adb shell am start -W -n "$PKG/.MainActivity" || true
sleep 12
# The ad consent form may cover the game in some regions; back out of it.
shot launch
check launch

# Past the welcome screen (Begin / Continue).
start_game() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml ui.xml >/dev/null 2>&1 || true
  if B=$(python3 .github/scripts/store_scenes.py bounds ui.xml "text=Begin|Continue"); then
    read -r L T R BT <<< "$B"
    adb shell input tap $(( (L + R) / 2 )) $(( (T + BT) / 2 ))
    sleep 2
  else
    echo "No Begin/Continue button found"
  fi
}
start_game
shot game

# Screen size, to aim drags at the tray (bottom) and the board (middle).
read -r W H < <(adb shell wm size | awk -F'[ x]' '/Physical/ {print $3, $4}')
echo "Screen ${W}x${H}"
for round in $(seq 1 12); do
  for slot in 0 1 2; do
    sx=$(( W * (2 * slot + 1) / 6 ))
    sy=$(( H * 82 / 100 ))
    ex=$(( W * (15 + (round * 37 + slot * 23) % 70) / 100 ))
    ey=$(( H * (40 + (round * 13 + slot * 29) % 30) / 100 ))
    adb shell input swipe "$sx" "$sy" "$ex" "$ey" 450
    sleep 0.6
  done
  [ "$round" = 2 ] && shot after-a-few-moves
done
sleep 2
shot after-playing
check after-playing

# Rotate mid-game and back.
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1
sleep 3
shot landscape
adb shell settings put system user_rotation 0
sleep 2
check rotation

# Relaunch: the saved game must load.
adb shell am force-stop "$PKG"
adb shell am start -W -n "$PKG/.MainActivity" || true
sleep 6
start_game
shot relaunch
check relaunch
