# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

Zen Blocks: a relaxing block-placement puzzle for Android. Drag pieces from a
tray of three onto an 8x8 board; full rows and columns clear. **There is no
game over**: every piece offered always has somewhere to go. A level is 100
pieces placed. An interstitial ad shows after every 5th level, never more often.

- Package: `com.gooseco.zenblocks`, app under `android/`
- AGP 9.5.3 with built-in Kotlin 2.4.21, Gradle 9.9.3, compileSdk 37, targetSdk 36, minSdk 24
- Views + one custom `GameView` (Canvas), no Compose

## Code map (`android/app/src/main/java/com/gooseco/zenblocks/`)

- `game/` pure Kotlin, no Android imports (unit-testable on the JVM):
  - `Shape.kt` piece catalogue (`Shapes.all`; ids are saved, so only append)
  - `Board.kt` grid, placement, line clears, preview of clears
  - `PieceGenerator.kt` deals sets that fit; `replacementFor` swaps a piece that no longer fits
  - `GameState.kt` tray, level (100 pieces), scoring, combo; calls `ensurePlayable()` after every move
  - `GameSave.kt` hand-written save string (no reflection, so no R8 keep rules)
  - `AdPacing.kt` ad every 5 levels
- `ui/GameView.kt` drawing, drag and drop, all in-game animations (clock-driven in `onDraw`)
- `audio/SoundFx.kt` SoundPool; sounds in `res/raw` come from `tools/make_sounds.py`
- `ads/` UMP consent (`AdsConsent`) and the interstitial (`LevelAds`)
- `MainActivity.kt` HUD, level-complete card, settings, saving

The never-lose guarantee is tested in `app/src/test/.../NeverLoseTest.kt`
(random and worst-possible players over many levels). Keep it passing.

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
`android/app/build.gradle.kts` before each release. AdMob IDs come from the
`ADMOB_APP_ID` and `ADMOB_INTERSTITIAL_UNIT_ID` secrets (test IDs otherwise).
Never commit keys or keystores.

Regenerate the icon/feature graphic with `python3 tools/make_icon.py android/app/src/main/res android/play`
and the sounds with `python3 tools/make_sounds.py <out-dir>` then convert to OGG (see the script header).
