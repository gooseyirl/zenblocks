import SwiftUI
import UIKit

/** How strongly the progress bar glows. */
enum GlowLevel {
    case off, soft, full
}

/**
 * Runs the game: the HUD, level clock, background and scenes, the
 * level-complete card, the breathing pause, the welcome screen, settings and
 * saving. The iOS counterpart of the Android MainActivity. The board itself
 * is the UIKit GameView, the ambience the SceneView; everything else is
 * SwiftUI, driven by the published state here.
 */
final class GameController: ObservableObject, GameViewListener {

    static let breathInSeconds = 4.0
    static let breathOutSeconds = 5.0
    static let welcomePrompt = "No winning. No losing.\nJust blocks."

    static let goodbyes = [
        "See you next time.",
        "Good place to pause. See you soon.",
        "Take care — come back whenever you need a quiet moment.",
        "The board will be here whenever you're ready.",
        "Enjoy the rest of your day.",
        "Thanks for taking a quiet moment here.",
        "Step away feeling a little lighter.",
        "Nice and unhurried. Until next time.",
        "Here whenever you want to unwind again.",
        "Go gently. See you soon.",
    ]

    let prefs: Prefs
    let sounds: SoundFx
    let gameView = GameView()
    let sceneView = SceneView()
    private(set) var game: GameState

    // ---- HUD ----
    @Published private(set) var score = 0
    @Published private(set) var best = 0
    @Published private(set) var placed = 0
    @Published private(set) var piecesPerLevel = GameState.defaultLevelLength
    @Published private(set) var finishing = false
    @Published private(set) var glow = GlowLevel.off

    // ---- Background ----
    @Published private(set) var backgroundTop: UInt32 = BackgroundCycle.colors[0]

    // ---- Screens ----
    @Published private(set) var contentVisible = false
    @Published private(set) var welcomeShowing = true
    @Published private(set) var welcomeMessage = GameController.welcomePrompt
    /** nil after a goodbye: iOS apps don't close themselves, so the goodbye simply stays. */
    @Published private(set) var welcomeButton: String? = "Begin"
    /** Changes each time the welcome screen is shown, so its parts drift in again. */
    @Published private(set) var welcomeID = 0
    @Published private(set) var welcomeIsGoodbye = false

    @Published private(set) var levelCompleteShowing = false
    @Published private(set) var levelCompleteStats = ""
    @Published private(set) var levelCompleteTime = ""
    @Published private(set) var levelCompleteAnimate = false

    @Published private(set) var breathing = false
    @Published private(set) var breathText = "Breathe in"
    @Published private(set) var breathScale: CGFloat = 0.5

    @Published var settingsShowing = false

    // ---- Settings, mirrored for the settings sheet ----
    @Published private(set) var soundOn: Bool
    @Published private(set) var hapticsOn: Bool
    @Published private(set) var breathingOn: Bool
    @Published private(set) var soundSet: SoundFx.SoundSet
    @Published private(set) var backgroundStatic: Int
    @Published private(set) var levelLength: Int

    /** When the play-time clock last started (system uptime), or 0 while paused. */
    private var clockStart: TimeInterval = 0
    /** Play time not yet added to Prefs.statPlayMs; written with each save. */
    private var pendingPlayMs: Int64 = 0

    private var shownPhase = 0.0
    private var backgroundTween: Tween?
    /** The scene showing, and the one it is fading from (sceneMix 0 = old, 1 = new). */
    private var scene = ZenScene.dawn
    private var previousScene = ZenScene.dawn
    private var sceneMix = 1.0
    private var sceneTween: Tween?
    private var breathToken = 0
    private var demo = false

    private let numbers: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f
    }()

    init() {
        let prefs = Prefs()
        self.prefs = prefs
        soundOn = prefs.soundOn
        hapticsOn = prefs.hapticsOn
        breathingOn = prefs.breathingOn
        soundSet = SoundFx.SoundSet.byIndex(prefs.soundSet)
        backgroundStatic = prefs.backgroundStatic
        levelLength = prefs.levelLength
        sounds = SoundFx(set: SoundFx.SoundSet.byIndex(prefs.soundSet))
        sounds.enabled = prefs.soundOn
        game = GameSave.decode(prefs.savedGame) ?? GameState.newGame(length: prefs.levelLength)

        shownPhase = prefs.backgroundPhase
        scene = ZenScene.forLevels(prefs.statLevels)
        previousScene = scene
        sceneView.setAmbient(prefs.backgroundStatic >= 0 ? nil : scene.ambient, fade: false)
        applyBackground()

        gameView.listener = self
        gameView.game = game
        if !prefs.hasStats { prefs.statLevels = game.level - 1 + (game.isLevelComplete ? 1 : 0) }
        updateHud()

        #if DEBUG
        if let name = UserDefaults.standard.string(forKey: "ZBStore") {
            runStoreScene(name)
            return
        }
        if let mode = UserDefaults.standard.string(forKey: "ZBDemo") {
            runDemo(mode)
            return
        }
        #endif
        showWelcome(goodbye: nil)
    }

    private func number(_ n: Int) -> String {
        numbers.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    private func number(_ n: Int64) -> String {
        numbers.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    // ---------------------------------------------------------------- lifecycle

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            // The level clock only runs while the game itself is on screen.
            clockStart = welcomeShowing ? 0 : ProcessInfo.processInfo.systemUptime
        case .background:
            stopClock()
            save()
            // After a goodbye the player has stopped: next time, the welcome screen greets them again.
            if welcomeIsGoodbye { showWelcome(goodbye: nil) }
        default:
            stopClock()
            save()
        }
    }

    /** Adds the time since the clock started to the level, and restarts it. */
    private func tickClock() {
        if clockStart == 0 || demo { return }
        let now = ProcessInfo.processInfo.systemUptime
        let ms = Int64((now - clockStart) * 1000)
        if !game.isLevelComplete { pendingPlayMs += ms }
        game.addPlayTime(ms)
        clockStart = now
    }

    private func stopClock() {
        tickClock()
        clockStart = 0
    }

    private func startClock() {
        clockStart = ProcessInfo.processInfo.systemUptime
    }

    private func save() {
        if demo { return }
        prefs.savedGame = GameSave.encode(game)
        if pendingPlayMs > 0 {
            prefs.statPlayMs += pendingPlayMs
            pendingPlayMs = 0
        }
    }

    // ---------------------------------------------------------------- GameViewListener

    func onPickUp() {
        sounds.pickUp()
    }

    func onDropBack() {
        sounds.dropBack()
    }

    func onBeforeMove() {
        // Count the time up to this move, so the last piece's time is in the level's total.
        tickClock()
    }

    func onMove(_ result: MoveResult) {
        prefs.statBlocks += 1
        let lines = result.placement.lines
        if lines > 0 { prefs.statLines += Int64(lines) }
        if result.levelComplete { prefs.statLevels += 1 }
        sounds.place()
        haptic(.light, 0.8)
        if lines > 0 {
            sounds.clear(lines: lines)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.haptic(.soft, 1) }
            shiftBackground(by: Double(lines) * BackgroundCycle.stepPerLine, seconds: 0.9)
        }
        if result.boardCleared { sounds.boardClear() }
        updateHud()
        // Save after every move: the app can be closed at any moment.
        save()
        if result.levelComplete {
            sounds.levelComplete()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                if self.prefs.breathingOn && !self.demo { self.showBreath() } else { self.showLevelComplete(animate: true) }
            }
        }
    }

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: CGFloat) {
        guard prefs.hapticsOn else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
    }

    // ---------------------------------------------------------------- background

    /** Moves the shifting background on by "by" of its cycle, easing over seconds. */
    private func shiftBackground(by: Double, seconds: Double) {
        let target = BackgroundCycle.advance(prefs.backgroundPhase, by: by)
        prefs.backgroundPhase = target
        if prefs.backgroundStatic >= 0 { return }
        let from = shownPhase
        var distance = target - from
        if distance < 0 { distance += 1 } // always travel forwards round the cycle
        backgroundTween?.cancel()
        let tween = Tween(duration: seconds, ease: { Ease.decelerate($0) }) { [weak self] f in
            guard let self else { return }
            self.shownPhase = BackgroundCycle.advance(from, by: distance * f)
            self.applyBackground()
        }
        backgroundTween = tween
        tween.start()
    }

    /** The top colour the background is showing right now. */
    private func currentBackgroundColor() -> UInt32 {
        let fixed = prefs.backgroundStatic
        if BackgroundCycle.colors.indices.contains(fixed) { return BackgroundCycle.colors[fixed] }
        let now = scene.colorAt(shownPhase)
        return sceneMix >= 1 ? now : BackgroundCycle.blend(previousScene.colorAt(shownPhase), now, sceneMix)
    }

    /** Moves to the scene for the levels cleared so far, fading colour and ambience across. */
    private func updateScene() {
        let next = ZenScene.forLevels(prefs.statLevels)
        if next == scene { return }
        previousScene = scene
        scene = next
        if prefs.backgroundStatic >= 0 { return }
        sceneView.setAmbient(next.ambient)
        sceneTween?.cancel()
        let tween = Tween(duration: 2.5, ease: Ease.accelerateDecelerate) { [weak self] f in
            self?.sceneMix = f
            self?.applyBackground()
        }
        sceneTween = tween
        tween.start()
    }

    private func applyBackground() {
        let top = currentBackgroundColor()
        if top != backgroundTop { backgroundTop = top }
        gameView.setSurfaceColor(top)
    }

    // ---------------------------------------------------------------- HUD and levels

    var scoreText: String { number(score) }
    var bestText: String { number(max(best, score)) }

    var progressText: String {
        finishing ? "Clear a line to finish the level" : "\(min(placed, piecesPerLevel)) / \(piecesPerLevel) pieces"
    }

    var progressFraction: Double {
        Double(min(placed, piecesPerLevel)) / Double(max(piecesPerLevel, 1))
    }

    private func updateHud() {
        score = game.levelScore
        best = game.bestLevelScore
        placed = game.placedInLevel
        piecesPerLevel = game.piecesPerLevel
        finishing = game.isFinishing
        let filled = progressFraction
        glow = game.isFinishing ? .full : (!game.isLevelComplete && filled >= 0.9 ? .soft : .off)
    }

    /** A level in progress starts again fresh at the new length; a finished one uses it for the next level. */
    private func onLevelLengthChanged() {
        let length = prefs.levelLength
        if length != game.piecesPerLevel && !game.isLevelComplete {
            game.restartLevel(length)
            clockStart = welcomeShowing ? 0 : ProcessInfo.processInfo.systemUptime
            save()
            gameView.onNewLevel()
        }
        updateHud()
    }

    func showLevelComplete(animate: Bool) {
        guard game.isLevelComplete else { return }
        levelCompleteStats = "\(number(game.levelScore)) points · \(game.linesInLevel) lines cleared"
        levelCompleteTime = "Time \(Self.formatTime(game.levelTimeMs))"
        levelCompleteAnimate = animate
        withAnimation(.easeOut(duration: animate ? 0.3 : 0)) { levelCompleteShowing = true }
    }

    // ---------------------------------------------------------------- breathing pause

    /**
     * One slow breath between the level's end and the level card: the circle
     * grows as you breathe in and shrinks as you breathe out. Tap to skip.
     */
    private func showBreath() {
        guard game.isLevelComplete, !breathing else { return }
        breathToken += 1
        let token = breathToken
        breathScale = 0.5
        breathText = "Breathe in"
        withAnimation(.easeInOut(duration: 0.6)) { breathing = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            guard self.breathing, self.breathToken == token else { return }
            withAnimation(.easeInOut(duration: Self.breathInSeconds)) { self.breathScale = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4 + Self.breathInSeconds) {
            guard self.breathing, self.breathToken == token else { return }
            withAnimation(.easeInOut(duration: 0.5)) { self.breathText = "and out" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                guard self.breathing, self.breathToken == token else { return }
                withAnimation(.easeInOut(duration: Self.breathOutSeconds)) { self.breathScale = 0.5 }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.breathOutSeconds) {
                    guard self.breathToken == token else { return }
                    self.endBreath()
                }
            }
        }
    }

    func endBreath() {
        guard breathing else { return }
        breathToken += 1
        withAnimation(.easeInOut(duration: 0.4)) { breathing = false }
        showLevelComplete(animate: true)
    }

    /** The player stops after a level: back to the calm opening screen, with a goodbye. */
    func stopPlaying() {
        let last = prefs.lastGoodbye
        let n = Self.goodbyes.count
        var pick = Int.random(in: 0..<n)
        if Self.goodbyes.indices.contains(last) {
            pick = Int.random(in: 0..<(n - 1))
            if pick >= last { pick += 1 }
        }
        prefs.lastGoodbye = pick
        showWelcome(goodbye: Self.goodbyes[pick])
    }

    // ---------------------------------------------------------------- welcome

    /**
     * The quiet opening screen: logo, name, a gentle question and one button.
     * With goodbye it is the closing screen instead: just the message.
     */
    private func showWelcome(goodbye: String?) {
        stopClock()
        save()
        // Continue only for a level in progress. A finished level was already
        // wrapped up, so the button starts a fresh one.
        let hasGame = game.placedInLevel > 0 && !game.isLevelComplete
        welcomeIsGoodbye = goodbye != nil
        welcomeMessage = goodbye ?? GameController.welcomePrompt
        welcomeButton = goodbye != nil ? nil : (hasGame ? "Continue" : "Begin")
        welcomeID += 1
        withAnimation(.easeInOut(duration: 0.5)) {
            welcomeShowing = true
            contentVisible = false
            levelCompleteShowing = false
        }
        if goodbye == nil { sounds.welcome() }
    }

    func beginFromWelcome() {
        guard welcomeShowing, !welcomeIsGoodbye else { return }
        withAnimation(.easeInOut(duration: 0.5)) {
            welcomeShowing = false
            contentVisible = true
        }
        startClock()
        if game.isLevelComplete { nextLevel() }
    }

    func nextLevel() {
        guard game.isLevelComplete else { return }
        game.startNextLevel(prefs.levelLength)
        save()
        startClock()
        withAnimation(.easeOut(duration: 0.22)) { levelCompleteShowing = false }
        // A clear change of colour for the new level, and every few levels a new scene.
        updateScene()
        shiftBackground(by: BackgroundCycle.stepPerLevel, seconds: 1.6)
        gameView.onNewLevel()
        updateHud()
    }

    // ---------------------------------------------------------------- settings

    static let backgroundLabels = ["Changing scenes", "Dusk", "Ocean", "Lagoon", "Moss", "Sandstone", "Twilight"]

    /** The settings sheet's colour: a deeper shade of whatever the background is showing. */
    var settingsSurface: UInt32 { Palette.blend(backgroundTop, Palette.black, 0.28) }

    func setSound(_ on: Bool) {
        prefs.soundOn = on
        sounds.enabled = on
        soundOn = on
    }

    func setHaptics(_ on: Bool) {
        prefs.hapticsOn = on
        hapticsOn = on
        if on { haptic(.light, 1) }
    }

    func setBreathing(_ on: Bool) {
        prefs.breathingOn = on
        breathingOn = on
    }

    /** Tapping a sound style plays it, so the sets are easy to compare. */
    func chooseSoundSet(_ set: SoundFx.SoundSet) {
        prefs.soundSet = set.rawValue
        sounds.changeSet(set)
        soundSet = set
    }

    /** 0 is changing scenes; 1... are the fixed colours. */
    func chooseBackground(_ index: Int) {
        prefs.backgroundStatic = index - 1
        backgroundStatic = index - 1
        shownPhase = prefs.backgroundPhase
        sceneView.setAmbient(index == 0 ? scene.ambient : nil)
        applyBackground()
    }

    func chooseLength(_ length: Int) {
        prefs.levelLength = length
        levelLength = prefs.levelLength
        onLevelLengthChanged()
    }

    var canRestart: Bool { !game.isLevelComplete }

    func restartLevel() {
        guard !game.isLevelComplete else { return }
        game.restartLevel(prefs.levelLength)
        if !welcomeShowing { startClock() }
        save()
        gameView.onNewLevel()
        updateHud()
    }

    /** The local stats, as label and value pairs. */
    func stats() -> [(String, String)] {
        tickClock()
        save()
        return [
            ("Time played", Self.formatDuration(prefs.statPlayMs)),
            ("Levels cleared", number(prefs.statLevels)),
            ("Lines completed", number(prefs.statLines)),
            ("Blocks placed", number(prefs.statBlocks)),
        ]
    }

    /** "2 h 15 min", "40 min" or "Under a minute". */
    static func formatDuration(_ ms: Int64) -> String {
        let minutes = ms / 60_000
        if minutes >= 60 { return "\(minutes / 60) h \(minutes % 60) min" }
        if minutes >= 1 { return "\(minutes) min" }
        return "Under a minute"
    }

    /** 4:32, or 1:02:10 for an hour or more. */
    static func formatTime(_ ms: Int64) -> String {
        let total = ms / 1000
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    // ---------------------------------------------------------------- screenshots

    #if DEBUG
    /**
     * For CI screenshots: launch with `-ZBDemo play|complete|breath|settings|welcome`
     * (and optionally `-ZBMoves n`, `-ZBScene n`) to open straight on that
     * screen with a game played by a seeded random player. Nothing is saved.
     */
    /**
     * App Store screenshots: launch with `-ZBStore drag|clear|twilight|complete|settings`.
     * The same scenes as the Play Store shots (.github/scripts/store_scenes.py):
     * exact boards and trays, then the same move a player would make.
     */
    private func runStoreScene(_ name: String) {
        struct StoreScene {
            var levels: Int
            var phase: Double
            var board: [String]
            var save: (String) -> String
        }
        // v4|level|placed|levelScore|total|combo|movesSinceClear|lines|board|tray|levelTimeMs|length|records|complete
        func v4(_ level: Int, _ placed: Int, _ score: Int, _ total: Int, _ lines: Int, tray: String,
                time: Int, best: Int, fastest: Int) -> (String) -> String {
            return { board in "v4|\(level)|\(placed)|\(score)|\(total)|0|0|\(lines)|\(board)|\(tray)|\(time)|100|100:\(best):\(fastest)|0" }
        }
        let drag = StoreScene(
            levels: 5, phase: 0.02,
            board: ["5.43..66",
                    "55.3.766",
                    ".1.4477.",
                    "11.4....",
                    "1..1.22.",
                    "66...777",
                    "..21..5.",
                    ".2215.55"],
            save: v4(6, 47, 1240, 9870, 19, tray: "3:2,9:4,26:6", time: 151_000, best: 2310, fastest: 288_000))
        let scenes: [String: StoreScene] = [
            "drag": drag,
            "clear": drag,
            "twilight": StoreScene(
                levels: 12, phase: 0.86,
                board: ["........",
                        ".66..33.",
                        ".61..23.",
                        "..1..2..",
                        "..7447..",
                        ".......5",
                        "4....155",
                        "44...1.5"],
                save: v4(11, 72, 2140, 24410, 33, tray: "13:0,5:3,25:5", time: 240_000, best: 3380, fastest: 271_000)),
            "complete": StoreScene(
                levels: 8, phase: 0.45,
                board: ["..2.....",
                        ".22..6..",
                        "....66..",
                        "3......4",
                        "33...7.4",
                        ".....7..",
                        ".1......",
                        "1135555."],
                save: v4(8, 100, 3110, 17450, 40, tray: "0:1,9:2,3:3", time: 312_000, best: 3120, fastest: 288_000)),
            "settings": StoreScene(
                levels: 3, phase: 0.62,
                board: ["........",
                        "........",
                        "...22...",
                        "..1..3..",
                        "..1..3..",
                        "...44...",
                        "........",
                        "........"],
                save: v4(3, 28, 610, 3890, 9, tray: "9:5,4:0,22:2", time: 80_000, best: 1450, fastest: 301_000)),
        ]
        guard let s = scenes[name], let loaded = GameSave.decode(s.save(s.board.joined())) else {
            runDemo("play")
            return
        }
        demo = true
        sounds.enabled = false
        game = loaded
        prefs.statLevels = s.levels
        prefs.backgroundPhase = s.phase
        shownPhase = s.phase
        scene = ZenScene.forLevels(s.levels)
        previousScene = scene
        sceneMix = 1
        sceneView.setAmbient(scene.ambient, fade: false)
        soundSet = SoundFx.SoundSet.byIndex(0)
        gameView.game = game
        applyBackground()
        updateHud()
        welcomeShowing = false
        contentVisible = true
        // Moves wait until the board is laid out and the tray has drifted in.
        let view = gameView
        switch name {
        case "drag":
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                view.demoHold(slot: 0, row: 5, col: 2, nudge: CGPoint(x: 0.4, y: -0.37))
            }
        case "clear":
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                view.demoDrop(slot: 0, row: 5, col: 2)
                view.demoFreeze(afterMs: 250)
            }
        case "complete":
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                view.demoDrop(slot: 0, row: 7, col: 7)
            }
        case "settings":
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.settingsShowing = true }
        default: break
        }
    }

    private func runDemo(_ mode: String) {
        demo = true
        sounds.enabled = false
        let random = Rand(seed: 11)
        game = GameState.newGame(random: Rand(seed: 7), length: 50)
        let defaults = UserDefaults.standard
        let moves = defaults.object(forKey: "ZBMoves") == nil ? 14 : defaults.integer(forKey: "ZBMoves")
        let finish = mode == "complete" || mode == "breath"
        var count = 0
        while !game.isLevelComplete && (finish || count < moves) {
            var options: [(Int, Cell)] = []
            for slot in game.tray.indices {
                guard let piece = game.tray[slot] else { continue }
                for spot in game.board.placements(piece.shape) { options.append((slot, spot)) }
            }
            let (slot, spot) = random.pick(options)
            game.addPlayTime(2_300)
            game.place(slot, spot.row, spot.col)
            count += 1
        }
        if defaults.object(forKey: "ZBScene") != nil, let s = ZenScene(rawValue: defaults.integer(forKey: "ZBScene")) {
            scene = s
            previousScene = s
            sceneView.setAmbient(s.ambient, fade: false)
        }
        gameView.game = game
        applyBackground()
        updateHud()
        welcomeShowing = mode == "welcome"
        contentVisible = mode != "welcome"
        switch mode {
        case "complete": showLevelComplete(animate: false)
        case "breath":
            breathing = true
            breathScale = 0.85
        case "settings": settingsShowing = true
        default: break
        }
    }
    #endif
}
