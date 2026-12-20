# Zen Blocks for iOS

A native SwiftUI + UIKit port of the Android app: the same game, pieces,
never-lose generator, scoring, scenes, sounds and screens. Bundle ID
`com.gooseco.zenblocks`, iOS 17 and later, iPhone and iPad.

## Run it

Open `ios/ZenBlocks.xcodeproj` in Xcode 16 or later, pick a simulator or your
phone, and press Run. Signing is automatic with the GooseCo team
(`RG72PZGLF9`). The project uses folder-synced groups, so new files dropped
into `ZenBlocks/` or `ZenBlocksTests/` are picked up without editing the
project.

## Upload to App Store Connect

1. Once: in App Store Connect, add a new app with bundle ID
   `com.gooseco.zenblocks` (Xcode can register the ID when you first archive).
2. Bump `MARKETING_VERSION` (same as Android's `versionName`) and
   `CURRENT_PROJECT_VERSION` (build number) in the ZenBlocks target.
3. Choose "Any iOS Device", then Product > Archive, then Distribute App.

## Layout (`ios/ZenBlocks/`)

- `Game/` plain Swift ports of the Android `game/` package (no UIKit). The save
  string is the same format as Android's (`GameSave`). The Android `Scene` is
  `ZenScene` here, as SwiftUI already has a `Scene`.
- `UI/GameView.swift` the board, drag and drop and all in-game animations
  (UIKit, Core Graphics, display link only while something moves).
  `UI/SceneView.swift` the ambient scene effects. The rest of `UI/` is SwiftUI.
- `App/GameController.swift` what `MainActivity` does on Android: HUD, level
  clock, background, level card, breathing pause, welcome, settings, saving.
- `Audio/SoundFx.swift` AVAudioEngine with varispeed voices, so clears play
  the pentatonic tune. `Sounds/` are the Android sounds as AAC
  (`ffmpeg -i X.ogg -ac 1 -ar 44100 -c:a aac -b:a 128k X.m4a`).
- App icon and welcome logo: `python3 tools/make_ios_icon.py ios/ZenBlocks/Assets.xcassets`.

Differences from Android: iOS apps may not close themselves, so after
"Stop for now" the goodbye screen has no "Close app" button; the next time the
app comes back from the background it shows the welcome screen again. The
ambience is off when Reduce Motion is on.

## Checks

The `iOS build check` workflow runs on a Mac for every push that touches
`ios/`: unit tests on a simulator (including the never-lose test), a Release
build for devices, and screenshots of the main screens. Debug builds accept
`-ZBDemo welcome|play|complete|breath|settings` (plus `-ZBMoves n`,
`-ZBScene n`) to open straight on a screen with a demo game.

## App Store screenshots

`iOS App Store screenshots` (`ios-store-screenshots.yml`, run by hand or on a
push to a claude/ branch that changes it or its scripts) shoots the same five
scenes as the Play Store set on a 6.9" iPhone Pro Max and a 13" iPad Pro, with
a clean status bar (9:41, full battery), checks the sizes, flattens any alpha
and commits the PNGs to `ios/screenshots/iphone/` and `ios/screenshots/ipad/`.
Debug builds stage the scenes with `-ZBStore drag|clear|twilight|complete|settings`
(boards from `.github/scripts/store_scenes.py`, in `GameController.runStoreScene`).

## Upload from GitHub (no Mac needed)

`.github/workflows/ios-app-store.yml` ("iOS App Store upload", run by hand)
archives, signs with automatic signing via an App Store Connect API key
(Admin role) and uploads. Secrets: `APPSTORE_KEY_ID`, `APPSTORE_ISSUER_ID`,
`APPSTORE_KEY_P8`. Its `version` input must match the version in App Store
Connect; the build number is the run number.
