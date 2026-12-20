import SwiftUI

/**
 * The settings sheet, in the same groups as the Android one: sound and
 * touch, sound style, background, and play (level length, stats, how to play,
 * restart). It is tinted a deeper shade of whatever the background shows.
 */
struct SettingsView: View {
    @ObservedObject var c: GameController
    @State private var showStats = false
    @State private var statsText = ""
    @State private var showHowTo = false
    @State private var confirmRestart = false

    private let primary = Color(argb: Palette.textPrimary)
    private let secondary = Color(argb: Palette.textSecondary)
    private let accent = Color(argb: Palette.accent)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Settings")
                    .font(.zen(34, .regular))
                    .foregroundStyle(primary)
                    .padding(.top, 28)
                Text("Set things up the way that feels right.")
                    .font(.zen(16))
                    .foregroundStyle(secondary)
                    .padding(.top, 4)

                section("Sound and touch")
                group {
                    toggleRow("Sound", isOn: c.soundOn, set: c.setSound)
                    hairline
                    toggleRow("Vibration", isOn: c.hapticsOn, set: c.setHaptics)
                    hairline
                    toggleRow("Breathe between levels", isOn: c.breathingOn, set: c.setBreathing)
                }

                section("Sound style")
                HStack(spacing: 12) {
                    ForEach(SoundFx.SoundSet.allCases, id: \.rawValue) { set in
                        soundTile(set)
                    }
                }
                .opacity(c.soundOn ? 1 : 0.55)
                if !c.soundOn {
                    hint("Sound is off. Tap a style to hear it anyway.")
                }

                HStack(alignment: .firstTextBaseline) {
                    section("Background")
                    Spacer()
                    Text(GameController.backgroundLabels[c.backgroundStatic + 1])
                        .font(.zen(17))
                        .foregroundStyle(accent)
                }
                HStack(spacing: 0) {
                    ForEach(0..<GameController.backgroundLabels.count, id: \.self) { i in
                        swatch(i)
                            .frame(maxWidth: .infinity)
                    }
                }
                hint(c.backgroundStatic < 0
                     ? "Dawn, rain, forest, snow and night, changing every few levels and drifting a little with each line you clear."
                     : "Stays this colour while you play.")

                section("Play")
                group {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Level length")
                            .font(.zen(17))
                            .foregroundStyle(primary)
                        HStack(spacing: 8) {
                            ForEach(Array(zip(["Short", "Medium", "Long"], GameState.levelLengths)), id: \.1) { name, n in
                                lengthPill("\(name) · \(n)", n)
                            }
                        }
                        Text("How many pieces make a level. Changing it starts a fresh level.")
                            .font(.zen(14))
                            .foregroundStyle(secondary)
                    }
                    .padding(.vertical, 16)
                    hairline
                    linkRow("Stats") {
                        statsText = c.stats().map { "\($0.0):  \($0.1)" }.joined(separator: "\n")
                        showStats = true
                    }
                    hairline
                    linkRow("How to play") { showHowTo = true }
                    hairline
                    linkRow("Restart level", chevron: false) { confirmRestart = true }
                        .disabled(!c.canRestart)
                        .opacity(c.canRestart ? 1 : 0.4)
                }

                Text("No winning. No losing. Just blocks.")
                    .font(.zen(15))
                    .foregroundStyle(secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(argb: c.settingsSurface))
        .preferredColorScheme(.dark)
        .tint(accent)
        .alert("Stats", isPresented: $showStats) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(statsText + "\n\nKept on this device only.")
        }
        .alert("How to play", isPresented: $showHowTo) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("""
            Drag pieces from the tray onto the board. Fill a whole row or column to clear it.

            There is no game over: every piece you are given always has a place to go. If a piece stops fitting, it quietly changes into one that does.

            Place 50, 100 or 200 pieces (Short, Medium or Long in Settings), then clear one more line to finish the level. Clear lines in a row for a combo, and empty the whole board for a big bonus.

            The background drifts to a new colour with every line you clear, and moves on further with each level. You can pick a fixed colour in Settings.
            """)
        }
        .alert("Restart level", isPresented: $confirmRestart) {
            Button("Cancel", role: .cancel) {}
            Button("Restart level", role: .destructive) {
                c.restartLevel()
                c.settingsShowing = false
            }
        } message: {
            Text("Start this level again from an empty board? This level's score is lost.")
        }
    }

    // ---------------------------------------------------------------- parts

    private func section(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.zen(13, .medium))
            .tracking(2.4)
            .foregroundStyle(secondary)
            .padding(.top, 32)
            .padding(.bottom, 12)
            .padding(.leading, 4)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.zen(14))
            .foregroundStyle(secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            .padding(.horizontal, 4)
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, 20)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(argb: Palette.settingsGroup)))
    }

    private var hairline: some View {
        Rectangle().fill(Color(argb: Palette.settingsHairline)).frame(height: 1)
    }

    private func toggleRow(_ title: String, isOn: Bool, set: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: set)) {
            Text(title)
                .font(.zen(17))
                .foregroundStyle(primary)
        }
        .padding(.vertical, 12)
    }

    private func linkRow(_ title: String, chevron: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.zen(17))
                    .foregroundStyle(chevron ? primary : accent)
                Spacer()
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(secondary)
                }
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func soundTile(_ set: SoundFx.SoundSet) -> some View {
        let selected = c.soundSet == set
        let icon: String
        switch set {
        case .wood: icon = "rectangle.split.3x1"
        case .chimes: icon = "bell"
        case .bowls: icon = "cup.and.saucer"
        }
        return Button { c.chooseSoundSet(set) } label: {
            VStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 24))
                Text(set.label)
                    .font(.zen(15))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? accent : primary)
            .frame(maxWidth: .infinity, minHeight: 104)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(argb: selected ? 0x26F4_A6B8 : Palette.settingsGroup))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(selected ? accent : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(set.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func swatch(_ i: Int) -> some View {
        let selected = i == c.backgroundStatic + 1
        return Button { c.chooseBackground(i) } label: {
            ZStack {
                if i == 0 {
                    let colors = ZenScene.allCases.map { Color(argb: $0.colors[1]) }
                    Circle().fill(AngularGradient(colors: colors + [colors[0]], center: .center))
                    Image(systemName: "water.waves")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(primary)
                } else {
                    Circle().fill(Color(argb: BackgroundCycle.colors[i - 1]))
                }
                Circle()
                    .stroke(selected ? accent : Color(argb: Palette.settingsHairline), lineWidth: selected ? 2.5 : 1)
            }
            .frame(width: 44, height: 44)
            .scaleEffect(selected ? 1 : 0.82)
            .animation(.easeOut(duration: 0.22), value: selected)
            .frame(height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(GameController.backgroundLabels[i])
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func lengthPill(_ title: String, _ length: Int) -> some View {
        let selected = c.levelLength == length
        return Button { c.chooseLength(length) } label: {
            Text(title)
                .font(.zen(14))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 6)
                .foregroundStyle(selected ? accent : primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Capsule().fill(Color(argb: selected ? 0x26F4_A6B8 : Palette.settingsGroup)))
                .overlay(Capsule().stroke(selected ? accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
