#!/usr/bin/env bash
# Zen Blocks' review demo hook (run by record_ios_review_demo.sh after
# install): an empty board and a known tray (5-wide line, 3-wide line,
# 2x2 square), so ReviewDemoUITests can clear the bottom row in two moves.
set -euo pipefail
board=$(printf '.%.0s' $(seq 64))
xcrun simctl spawn "$UDID" defaults write "$IOS_BUNDLE_ID" game "v4|1|0|0|0|0|0|0|$board|7:0,3:2,9:4|0|100||0"
