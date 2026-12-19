import SwiftUI

/** The card after a level: its score, lines and time, and a gentle choice to stop or play on. */
struct LevelCompleteView: View {
    @ObservedObject var c: GameController
    @State private var scale: CGFloat = 1

    var body: some View {
        ZStack {
            Color(argb: 0x9910_1420)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                Text("Nicely done")
                    .font(.zen(26, .bold))
                    .foregroundStyle(Color(argb: Palette.textPrimary))
                Text(c.levelCompleteStats)
                    .font(.zen(16))
                    .foregroundStyle(Color(argb: Palette.textSecondary))
                    .padding(.top, 10)
                Text(c.levelCompleteTime)
                    .font(.zen(22, .semibold))
                    .foregroundStyle(Color(argb: Palette.textPrimary))
                    .padding(.top, 14)
                Text("Would you like to stop here for now, or play a little more?")
                    .font(.zen(15))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(argb: Palette.textSecondary))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 18)
                HStack(spacing: 12) {
                    CardButton(title: "Stop for now", fill: Palette.buttonStop, text: Palette.buttonStopText, action: c.stopPlaying)
                    CardButton(title: "Play a little more", fill: Palette.accent, text: Palette.accentDark, action: c.nextLevel)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 24)
            }
            .multilineTextAlignment(.center)
            .padding(28)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(argb: Palette.boardPanel))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(Color(argb: 0x33F4_A6B8), lineWidth: 1)
                    )
            )
            .frame(maxWidth: 420)
            .padding(.horizontal, 32)
            .scaleEffect(scale)
        }
        .onAppear {
            guard c.levelCompleteAnimate else { return }
            scale = 0.85
            withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { scale = 1 }
        }
    }
}

private struct CardButton: View {
    let title: String
    let fill: UInt32
    let text: UInt32
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.zen(17, .semibold))
                .foregroundStyle(Color(argb: text))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(argb: fill)))
        }
        .buttonStyle(.plain)
    }
}
