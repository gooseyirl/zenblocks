#!/usr/bin/env bash
# Zen Blocks' Play Store shots need drags on the board, so it takes them here
# (sourced by store_screenshots.sh, with open_scene/load_scene, view_bounds
# and shot). Output names match android/play/screenshots/phone/.
DENSITY=$(adb shell wm density | awk '/Physical/ {print $3}' | tr -d '\r')
SCALE=$(python3 -c "print($DENSITY / 160)")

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

adb logcat -d -b crash | tee crash.txt
