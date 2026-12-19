import UIKit

/**
 * The scene's quiet ambient layer, drawn over the background colour and
 * behind everything else: rising motes at dawn, light rain, fireflies in the
 * forest, falling snow, or twinkling stars at night. Changing scene fades the
 * old effect out while the new one fades in. Nothing is drawn when ambient is
 * nil (a fixed background colour) or Reduce Motion is on. A port of the
 * Android SceneView.
 */
final class SceneView: UIView {

    /** Positions are fractions of the view (0..1); speeds are per second. */
    private struct Particle {
        var x: CGFloat, y: CGFloat
        let size: CGFloat, speed: CGFloat, phase: CGFloat, alpha: CGFloat
    }

    /** One effect and how visible it is (0..1). */
    private final class Layer {
        let ambient: ZenScene.Ambient
        var particles: [Particle]
        var strength: CGFloat = 0
        init(_ ambient: ZenScene.Ambient, _ particles: [Particle]) {
            self.ambient = ambient
            self.particles = particles
        }
    }

    private var layers: [Layer] = []
    private var lastFrame: CFTimeInterval = 0
    private var link: CADisplayLink?
    private(set) var ambient: ZenScene.Ambient?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
        let target = LinkTarget()
        target.view = self
        let link = CADisplayLink(target: target, selector: #selector(LinkTarget.tick))
        // The ambience is slow and soft: 30 frames a second is plenty and kinder to the battery.
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
        NotificationCenter.default.addObserver(self, selector: #selector(motionSettingChanged),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    deinit {
        link?.invalidate()
    }

    private final class LinkTarget: NSObject {
        weak var view: SceneView?
        @objc func tick() { view?.setNeedsDisplay() }
    }

    @objc private func motionSettingChanged() {
        lastFrame = 0
        updateLink()
        setNeedsDisplay()
    }

    private var animationsOn: Bool { !UIAccessibility.isReduceMotionEnabled }

    private func updateLink() {
        link?.isPaused = layers.isEmpty || !animationsOn || window == nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        lastFrame = 0
        updateLink()
    }

    /** Shows newAmbient, cross-fading from whatever was showing. nil fades everything out. */
    func setAmbient(_ newAmbient: ZenScene.Ambient?, fade: Bool = true) {
        if newAmbient == ambient && !layers.isEmpty { return }
        ambient = newAmbient
        if let newAmbient, !layers.contains(where: { $0.ambient == newAmbient }) {
            layers.append(Layer(newAmbient, makeParticles(newAmbient)))
        }
        if !fade || !animationsOn {
            for l in layers { l.strength = l.ambient == newAmbient ? 1 : 0 }
        }
        layers.removeAll { $0.strength == 0 && $0.ambient != newAmbient }
        lastFrame = 0
        updateLink()
        setNeedsDisplay()
    }

    private func makeParticles(_ a: ZenScene.Ambient) -> [Particle] {
        let count: Int
        switch a {
        case .motes: count = 26
        case .rain: count = 60
        case .fireflies: count = 16
        case .snow: count = 46
        case .stars: count = 70
        }
        return (0..<count).map { _ in
            Particle(
                x: CGFloat.random(in: 0..<1), y: CGFloat.random(in: 0..<1),
                size: 0.5 + CGFloat.random(in: 0..<1),
                speed: 0.5 + CGFloat.random(in: 0..<0.5),
                phase: CGFloat.random(in: 0..<(2 * CGFloat.pi)),
                alpha: 0.4 + CGFloat.random(in: 0..<0.6)
            )
        }
    }

    override func draw(_ rect: CGRect) {
        guard !layers.isEmpty, animationsOn, let ctx = UIGraphicsGetCurrentContext() else { return }
        let now = CACurrentMediaTime()
        let dt = lastFrame == 0 ? 0 : CGFloat(min(now - lastFrame, 0.1))
        lastFrame = now
        let t = CGFloat(now.truncatingRemainder(dividingBy: 100_000))

        // Cross-fade: about 2.5 seconds between scenes.
        for l in layers {
            let target: CGFloat = l.ambient == ambient ? 1 : 0
            l.strength = l.strength < target ? min(l.strength + dt / 2.5, target) : max(l.strength - dt / 2.5, target)
        }
        layers.removeAll { $0.strength == 0 && $0.ambient != ambient }
        for l in layers { draw(ctx, l, t, dt) }
        updateLink()
    }

    private func color(_ rgb: UInt32, _ alpha: CGFloat) -> CGColor {
        UIColor(argb: 0xFF00_0000 | rgb).withAlphaComponent(min(max(alpha, 0), 1)).cgColor
    }

    private func dot(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private func draw(_ ctx: CGContext, _ layer: Layer, _ t: CGFloat, _ dt: CGFloat) {
        let w = bounds.width, h = bounds.height
        let s = layer.strength
        for i in layer.particles.indices {
            var p = layer.particles[i]
            switch layer.ambient {
            case .motes:
                // Warm dust rising slowly through morning light.
                p.y -= dt * 0.018 * p.speed
                if p.y < -0.02 { p.y = 1.02; p.x = CGFloat.random(in: 0..<1) }
                let x = p.x + 0.012 * sin(t * 0.4 + p.phase)
                let glow = 0.5 + 0.5 * sin(t * 0.8 + p.phase)
                ctx.setFillColor(color(0xFFD9A8, s * p.alpha * (0.10 + 0.22 * glow)))
                dot(ctx, x * w, p.y * h, 1.2 + 1.6 * p.size)
            case .rain:
                // Light, slanted rain: thin and faint so it never distracts.
                p.y += dt * 0.55 * p.speed
                p.x += dt * 0.06 * p.speed
                if p.y > 1.05 { p.y = -0.05; p.x = CGFloat.random(in: 0..<1) * 1.1 - 0.1 }
                let len = 10 + 10 * p.size
                ctx.setStrokeColor(color(0xBFD3EA, s * p.alpha * 0.16))
                ctx.setLineWidth(1.1)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: p.x * w, y: p.y * h))
                ctx.addLine(to: CGPoint(x: p.x * w - len * 0.11, y: p.y * h - len))
                ctx.strokePath()
            case .fireflies:
                // Fireflies wander and glow softly on and off.
                let x = p.x + 0.05 * sin(t * 0.13 * p.speed + p.phase)
                let y = p.y + 0.04 * sin(t * 0.17 * p.speed + p.phase * 1.7)
                let g = (sin(t * 0.9 * p.speed + p.phase) + 1) / 2
                let glow = g * g * g
                ctx.setFillColor(color(0xE4F29A, s * glow * 0.12))
                dot(ctx, x * w, y * h, 7)
                ctx.setFillColor(color(0xE4F29A, s * glow * 0.75))
                dot(ctx, x * w, y * h, 1.6)
            case .snow:
                // Snow drifting down, swaying a little.
                p.y += dt * 0.035 * p.speed
                if p.y > 1.02 { p.y = -0.02; p.x = CGFloat.random(in: 0..<1) }
                let x = p.x + 0.015 * sin(t * 0.5 * p.speed + p.phase)
                ctx.setFillColor(color(0xFFFFFF, s * p.alpha * 0.32))
                dot(ctx, x * w, p.y * h, 1 + 1.6 * p.size)
            case .stars:
                // Still stars, each twinkling at its own slow pace.
                let twinkle = 0.55 + 0.45 * sin(t * 0.7 * p.speed + p.phase)
                ctx.setFillColor(color(0xF3EFE6, s * p.alpha * twinkle * 0.5))
                dot(ctx, p.x * w, p.y * h, 0.6 + 0.8 * p.size)
            }
            layer.particles[i] = p
        }
    }
}
