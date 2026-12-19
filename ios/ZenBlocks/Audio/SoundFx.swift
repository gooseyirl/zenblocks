import AVFoundation

/**
 * Short game sounds through AVAudioEngine, in one of three sound sets. The
 * files in Sounds/ are the Android app's sounds (made by tools/make_sounds.py)
 * as AAC. Each sound plays through a varispeed unit, so line clears can play
 * a slowly wandering tune by changing the playback rate, as SoundPool does on
 * Android. The audio session is "ambient": it mixes with the player's own
 * music and follows the silent switch.
 */
final class SoundFx {

    enum SoundSet: Int, CaseIterable {
        case wood, chimes, bowls

        var label: String {
            switch self {
            case .wood: return "Warm wood"
            case .chimes: return "Soft chimes"
            case .bowls: return "Singing bowls"
            }
        }

        var prefix: String {
            switch self {
            case .wood: return "wood"
            case .chimes: return "chime"
            case .bowls: return "bowl"
            }
        }

        static func byIndex(_ i: Int) -> SoundSet { SoundSet(rawValue: i) ?? .wood }
    }

    var enabled = true
    private(set) var set: SoundSet

    private let engine = AVAudioEngine()
    private var voices: [(player: AVAudioPlayerNode, speed: AVAudioUnitVarispeed)] = []
    private var nextVoice = 0
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private let melody = Melody()
    private var observers: [NSObjectProtocol] = []

    init(set: SoundSet) {
        self.set = set
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        for name in ["pickup", "drop_back", "bowl_clear1"] { load(name) }
        loadSet(set)

        let format = buffers.values.first?.format
            ?? AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        for _ in 0..<8 {
            let player = AVAudioPlayerNode()
            let speed = AVAudioUnitVarispeed()
            engine.attach(player)
            engine.attach(speed)
            engine.connect(player, to: speed, format: format)
            engine.connect(speed, to: engine.mainMixerNode, format: format)
            voices.append((player, speed))
        }
        engine.prepare()
        startEngine()

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.startEngine()
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.ended.rawValue { self?.startEngine() }
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        engine.stop()
    }

    private func startEngine() {
        if engine.isRunning { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }

    private func load(_ name: String) {
        if buffers[name] != nil { return }
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else { return }
        buffers[name] = buffer
    }

    private func loadSet(_ s: SoundSet) {
        for sound in ["place", "clear1", "clear2", "clear3", "board_clear", "level_complete"] {
            load("\(s.prefix)_\(sound)")
        }
    }

    /** Switches to newSet and plays its clear sound as a preview, even with sound off: the player asked to hear it. */
    func changeSet(_ newSet: SoundSet) {
        set = newSet
        loadSet(newSet)
        play("clear2", volume: 0.9, rate: 1, preview: true)
    }

    /** The opening chime: a soft, low singing bowl whatever the set, after a short pause. */
    func welcome() {
        later(0.35) { self.play("bowl_clear1", shared: true, volume: 0.3, rate: 0.84) }
    }

    func pickUp() { play("pickup", shared: true, volume: 0.3, rate: 1) }

    func dropBack() { play("drop_back", shared: true, volume: 0.4, rate: 1) }

    /** The placement sound, with a slightly different pitch each time so it never feels repetitive. */
    func place() { play("place", volume: 0.8, rate: 0.96 + Float.random(in: 0..<0.08)) }

    /**
     * A line clear plays the next note of a gentle pentatonic Melody, so a
     * session slowly builds a tune. Clearing two or more lines at once adds a
     * soft harmony note just after it.
     */
    func clear(lines: Int) {
        let sound = lines >= 3 ? "clear3" : (lines == 2 ? "clear2" : "clear1")
        let note = melody.next()
        later(0.09) { self.play(sound, volume: 0.85, rate: self.rate(note)) }
        if lines >= 2 {
            let harmony = melody.harmony()
            later(0.23) { self.play("clear1", volume: 0.4, rate: self.rate(harmony)) }
        }
    }

    func boardClear() { later(0.38) { self.play("board_clear", volume: 0.9, rate: 1) } }

    func levelComplete() { later(0.45) { self.play("level_complete", volume: 0.9, rate: 1) } }

    /** Playback rate for semitones from the root, with a tiny detune so no two notes sound identical. */
    private func rate(_ semitones: Int) -> Float {
        powf(2, Float(semitones) / 12) * (0.995 + Float.random(in: 0..<0.01))
    }

    private func later(_ seconds: Double, _ block: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: block)
    }

    /** Plays a sound of the current set, or with shared a sound every set uses. */
    private func play(_ name: String, shared: Bool = false, volume: Float, rate: Float, preview: Bool = false) {
        guard enabled || preview, !voices.isEmpty else { return }
        let key = shared ? name : "\(set.prefix)_\(name)"
        guard let buffer = buffers[key] else { return }
        startEngine()
        guard engine.isRunning else { return }
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.player.stop()
        voice.speed.rate = min(max(rate, 0.5), 2)
        voice.player.volume = volume
        voice.player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        voice.player.play()
    }
}
