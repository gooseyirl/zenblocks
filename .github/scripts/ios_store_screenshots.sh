#!/usr/bin/env bash
# Takes the App Store screenshots in the iOS Simulator, from the Debug build
# (launch argument -ZBStore <scene> stages the same scenes as the Play Store
# shots, see GameController.runStoreScene and store_scenes.py).
# Output: ios/screenshots/iphone/NN-name.png (6.9" or 6.7" iPhone portrait)
#     and ios/screenshots/ipad/NN-name.png   (13" iPad portrait), RGB, no alpha.
# Needs: APP (path to ZenBlocks.app for the simulator), PY (python with Pillow).
set -euo pipefail
BUNDLE=com.gooseco.zenblocks
SCENES="01-drag:drag 02-clear:clear 03-twilight:twilight 04-level-complete:complete 05-settings:settings"
mkdir -p work

RUNTIME=$(xcrun simctl list runtimes -j | "$PY" -c '
import json, re, sys
rs = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]]
print(max(rs, key=lambda r: [int(x) for x in re.findall(r"\d+", r["version"])])["identifier"])')
echo "Runtime: $RUNTIME"

# Device types to try, newest first: the largest iPhones, then the 13" iPads.
candidates() {
  xcrun simctl list devicetypes -j | "$PY" -c '
import json, re, sys
kind = sys.argv[1]
types = json.load(sys.stdin)["devicetypes"]
pats = [r"iPhone \d+ Pro Max", r"iPhone \d+ Plus"] if kind == "iphone" else [r"iPad Pro 13-inch \(M\d+\)", r"iPad Pro \(12\.9-inch\).*"]
for pat in pats:
    hit = [t for t in types if re.fullmatch(pat, t["name"])]
    hit.sort(key=lambda t: [int(x) for x in re.findall(r"\d+", t["name"])], reverse=True)
    for t in hit:
        print(t["identifier"] + "|" + t["name"])
' "$1"
}

for kind in iphone ipad; do
  done_kind=0
  while IFS='|' read -r -u 3 TYPE NAME; do
    echo "== $kind: trying $NAME"
    UDID=$(xcrun simctl create "ZB store $NAME" "$TYPE" "$RUNTIME" 2>/dev/null) || { echo "   not available on $RUNTIME"; continue; }
    # One booted simulator at a time, so "booted" means this one.
    xcrun simctl shutdown all >/dev/null 2>&1 || true
    xcrun simctl boot "$UDID"
    xcrun simctl bootstatus "$UDID" -b >/dev/null
    xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularMode active --cellularBars 4
    xcrun simctl install booted "$APP"
    rm -rf "work/$kind"; mkdir -p "work/$kind"
    # Let the status bar override and the first launch settle.
    xcrun simctl launch booted "$BUNDLE" -ZBStore settings >/dev/null; sleep 5
    for pair in $SCENES; do
      file=${pair%%:*}; scene=${pair#*:}
      xcrun simctl terminate booted "$BUNDLE" 2>/dev/null || true
      xcrun simctl launch booted "$BUNDLE" -ZBStore "$scene" >/dev/null
      sleep 6
      xcrun simctl io booted screenshot --type=png "work/$kind/$file.png" 2>/dev/null
    done
    xcrun simctl terminate booted "$BUNDLE" 2>/dev/null || true
    if "$PY" .github/scripts/ios_store_check.py "$kind" "work/$kind" "ios/screenshots/$kind" "$NAME"; then
      done_kind=1
    fi
    xcrun simctl shutdown "$UDID" || true
    xcrun simctl delete "$UDID" || true
    [ "$done_kind" = 1 ] && break
  done 3< <(candidates "$kind")
  [ "$done_kind" = 1 ] || { echo "::error::No simulator gave an App Store size for $kind"; exit 1; }
done
