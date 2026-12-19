import QuartzCore

/** A short animation of a number from 0 to 1 on the display's clock, for things SwiftUI can't animate itself. */
final class Tween: NSObject {
    private var link: CADisplayLink?
    private var startTime: CFTimeInterval = 0
    private let duration: Double
    private let ease: (Double) -> Double
    private let update: (Double) -> Void

    init(duration: Double, ease: @escaping (Double) -> Double, update: @escaping (Double) -> Void) {
        self.duration = duration
        self.ease = ease
        self.update = update
    }

    func start() {
        cancel()
        startTime = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /** Stops where it is (the display link holds the tween until then). */
    func cancel() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick() {
        let t = min(max((CACurrentMediaTime() - startTime) / duration, 0), 1)
        update(ease(t))
        if t >= 1 { cancel() }
    }
}
