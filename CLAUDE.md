# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

Zen Blocks: a relaxing block-placement puzzle for Android. Drag pieces from a
tray of three onto an 8x8 board; full rows and columns clear. **There is no
game over**: every piece offered always has somewhere to go. A level is a set
number of pieces placed: 50, 100 or 200 (Short, Medium, Long in Settings, default Medium; best score and fastest time are kept per length), and then the level ends on the next move that clears a line (`GameState.isFinishing`; the generator then always offers a clearing piece if one exists); a short skippable breathing pause follows (one slow breath, Settings can turn it off), then the level-complete card shows the time it took and asks whether to stop or play a little more (two equal-sized buttons, Stop for now first in a calm blue, Play a little more in the accent). Changing the level length restarts a level in progress. The app opens on a quiet welcome screen (logo, name, the tagline "No winning. No losing. Just blocks.", Begin/Continue, a settings icon, a soft low singing-bowl chime unless sound is off); "Begin" after a finished level starts a fresh one (only a level in progress says Continue); stopping returns there with one of 10 goodbye messages (never the same twice in a row) and a Close app button. CI scripts tap through it by its button text (`store_scenes.py bounds ... text=Begin|Continue`). The level number is never shown; levels cleared, lines, blocks and play time are kept as local stats (Settings > Stats). No ads, no
internet permission. Every 3 cleared levels the scene changes (`game/Scene.kt`: dawn
motes, rain, forest fireflies, snow, night stars, drawn by `ui/SceneView.kt`);
within a scene the background drifts between its colours (1% of the cycle per
cleared line, 25% per new level). A fixed colour chosen in Settings turns
scenes off. Line clears play the next note of a wandering pentatonic tune
(`game/Melody.kt`), with a harmony note for multi-line clears. Three sound sets: Warm wood, Soft chimes, Singing bowls (default when no choice is saved).

- Package: `com.gooseco.zenblocks`, Android app under `android/`, iOS app under `ios/` (see `ios/README.md`)
- AGP 9.5.3 with built-in Kotlin 2.4.21, Gradle 9.9.3, compileSdk 37, targetSdk 36, minSdk 24
- Views + one custom `GameView` (Canvas), no Compose

## Code map (`android/app/src/main/java/com/gooseco/zenblocks/`)

- `game/` pure Kotlin, no Android imports (unit-testable on the JVM):
  - `Shape.kt` piece catalogue (`Shapes.all`; ids are saved, so only append)
  - `Board.kt` grid, placement, line clears, preview of clears
  - `PieceGenerator.kt` deals sets that fit, weighted towards multi-line clears (whenever any shape can clear a line, a set always includes one that clears the most lines possible, see `BigClearTest`); `replacementFor` swaps a piece that no longer fits
  - `GameState.kt` tray, level (`piecesPerLevel`: 50/100/200), scoring, combo, level time; calls `ensurePlayable()` after every move
  - `GameSave.kt` hand-written save string (no reflection, so no R8 keep rules)
  - `BackgroundCycle.kt` the fixed background colours and how far the drift moves per line / level
  - `Scene.kt` the scenes, their colours and ambient effect, one per 3 cleared levels
  - `Melody.kt` the tune line clears play
- `ui/GameView.kt` drawing, drag and drop, all in-game animations (clock-driven in `onDraw`)
- `ui/GlowView.kt` the breathing glow behind the progress bar: soft from 90% full, much stronger once all pieces are placed (`isFinishing`); the bar itself shifts from `progress_start` to `accent` as the level fills (`MainActivity.updateHud`)
- `audio/SoundFx.kt` SoundPool, one `SoundSet` loaded at a time; sounds in `res/raw` (`wood_`, `chime_`, `bowl_`) come from `tools/make_sounds.py`
- `settings/Prefs.kt` settings, background phase, saved game, stats
- `MainActivity.kt` HUD, level clock, background, level-complete card, settings, saving

## iOS (`ios/`)

A native port (SwiftUI screens, UIKit `GameView`/`SceneView`) of the same game,
bundle ID `com.gooseco.zenblocks`, iOS 17+. `ios/ZenBlocks/Game/` mirrors the
Android `game/` package file for file (Android's `Scene` is `ZenScene`) and
uses the same save format; `App/GameController.swift` is the `MainActivity`
counterpart. When changing game rules, text or behaviour, change both apps.
The Xcode project uses folder-synced groups (no per-file entries). Cloud
sessions can't build iOS: the `iOS build check` workflow runs the tests on a
Mac simulator and prints screenshots as `SHOT <name> <base64 jpeg>` log lines.
`iOS App Store screenshots` commits the store set to `ios/screenshots/` (see
`ios/README.md`); keep its `-ZBStore` scenes in step with `store_scenes.py`.
Paul archives and uploads from Xcode himself; keep `MARKETING_VERSION` equal to
Android's `versionName`.

App Review demo video (standard for every iOS app, answers Guideline 2.1):
`ios/ZenBlocksUITests/ReviewDemoUITests.swift` (ReviewDemo scheme only)
starts on the Home Screen, taps the icon, Begin, drags two lines that clear
the bottom row, a square, then opens Settings. The
`.github/scripts/app_review_demo.sh` hook saves an empty board with the tray
`7:0,3:2,9:4`; the test reads the board and slot positions from `GameView`'s
Debug-only accessibility value. `bash .github/scripts/record_ios_review_demo.sh`
(with `.github/app.env` or `IOS_PROJECT` and `IOS_BUNDLE_ID` set) records it on
the newest iPhone Pro Max simulator to `ios/review-demo.mp4` (gitignored) and
checks H.264, 20 to 35 s, under 100 MB. `iOS review demo video` does the same
in CI on `v*` tags and attaches it as an artifact. Answers to Apple's standard
review questions are in `ios/app-review-notes.txt`.

The never-lose guarantee is tested in `app/src/test/.../NeverLoseTest.kt`
(random and worst-possible players over many levels), and on iOS in
`ios/ZenBlocksTests/NeverLoseTests.swift`. Keep both passing.

## Build and test

```bash
cd android
./gradlew testDebugUnitTest      # unit tests (Robolectric available)
./gradlew bundleRelease          # R8 release bundle
```

Cloud sessions can't reach dl.google.com, so verify Android builds with the
`Android build check` workflow. `Release launch check` runs the R8 build on an
emulator, plays some moves, and uploads screenshots.

## Releases

See `.github/PLAY_RELEASE_SETUP.md`. Bump `versionCode`/`versionName` in
`android/app/build.gradle.kts` before each release. Never commit keys or
keystores. `Test APK` publishes an installable build as the "Test build"
pre-release on every push to main or a claude/ branch. It is a separate app
(`-PtestBuild=true`: `com.gooseco.zenblocks.test`, "Zen Blocks Test") signed
with a test key cached in Actions, so it installs next to the Play version.

Regenerate the icon/feature graphic with `python3 tools/make_icon.py android/app/src/main/res android/play`
and the sounds with `python3 tools/make_sounds.py <out-dir>` then convert to OGG (see the script header).
