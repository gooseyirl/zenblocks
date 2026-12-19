import SwiftUI

/** The top of the game screen: name, settings, score, best level and the level's progress. */
struct HUDView: View {
    @ObservedObject var c: GameController

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Zen Blocks")
                    .font(.zen(24, .bold))
                    .foregroundStyle(Color(argb: Palette.textPrimary))
                Spacer()
                SettingsButton { c.settingsShowing = true }
            }
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    CapsLabel("Score")
                    Text(c.scoreText)
                        .font(.zen(28, .bold))
                        .foregroundStyle(Color(argb: Palette.textPrimary))
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.3), value: c.score)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    CapsLabel("Best level")
                    Text(c.bestText)
                        .font(.zen(20, .bold))
                        .foregroundStyle(Color(argb: Palette.sun))
                }
            }
            .padding(.top, 10)

            GlowBar(fraction: c.progressFraction, glow: c.glow)
                .frame(height: 8)
                .padding(.top, 14)

            HStack {
                Spacer()
                Text(c.progressText)
                    .font(.zen(12))
                    .foregroundStyle(Color(argb: Palette.textSecondary))
                    .animation(nil, value: c.progressText)
            }
            .padding(.top, 8)
        }
    }

    private struct CapsLabel: View {
        let text: String
        init(_ text: String) { self.text = text }
        var body: some View {
            Text(text.uppercased())
                .font(.zen(11, .medium))
                .tracking(1.6)
                .foregroundStyle(Color(argb: Palette.textSecondary))
        }
    }
}

struct SettingsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 22))
                .foregroundStyle(Color(argb: Palette.textPrimary))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Settings")
    }
}

/**
 * The level's progress: a bar that shifts from a calm blue to the accent as
 * the level fills, over a soft breathing glow that shows from 90% and grows
 * much stronger once every piece is placed.
 */
struct GlowBar: View {
    let fraction: Double
    let glow: GlowLevel

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                GlowHalo(glow: glow)
                Capsule().fill(Color(argb: Palette.track))
                Capsule()
                    .fill(Color(argb: Palette.blend(Palette.progressStart, Palette.accent, fraction)))
                    .frame(width: max(geo.size.height, geo.size.width * fraction))
                    .opacity(fraction > 0 ? 1 : 0)
                    .animation(.easeOut(duration: 0.35), value: fraction)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Level progress")
        .accessibilityValue("\(Int(fraction * 100)) percent")
    }
}

private struct GlowHalo: View {
    let glow: GlowLevel
    @State private var shownSince = Date()

    var body: some View {
        TimelineView(.animation(paused: glow == .off)) { timeline in
            let full = glow == .full
            let period = full ? 1.8 : 2.6
            let low = full ? 0.55 : 0.14
            let high = full ? 1.0 : 0.34
            let t = timeline.date.timeIntervalSince(shownSince) / period
            let breath = 0.5 - 0.5 * cos(t * .pi)
            Capsule()
                .fill(Color(argb: Palette.accent))
                .padding(full ? -2 : 0)
                .blur(radius: full ? 9 : 5)
                .opacity(glow == .off ? 0 : low + (high - low) * breath)
        }
        .animation(.easeInOut(duration: 0.6), value: glow)
        .onChange(of: glow) { _, _ in shownSince = Date() }
        .allowsHitTesting(false)
    }
}
