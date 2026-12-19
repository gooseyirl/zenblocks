import SwiftUI

/** One slow breath between a level's end and the level card. Tap anywhere to skip. */
struct BreathView: View {
    @ObservedObject var c: GameController

    var body: some View {
        ZStack {
            Color(argb: 0xB310_1420)
                .ignoresSafeArea()
            Circle()
                .fill(RadialGradient(
                    colors: [Color(argb: 0x55F4_A6B8), Color(argb: 0x33F4_A6B8), Color(argb: 0x14F4_A6B8)],
                    center: .center, startRadius: 0, endRadius: 130
                ))
                .overlay(Circle().stroke(Color(argb: 0x66F4_A6B8), lineWidth: 1.5))
                .frame(width: 260, height: 260)
                .scaleEffect(c.breathScale)
            Text(c.breathText)
                .font(.zen(22, .medium))
                .foregroundStyle(Color(argb: Palette.textPrimary))
                .id(c.breathText)
                .transition(.opacity)
            VStack {
                Spacer()
                Text("Tap to skip")
                    .font(.zen(14))
                    .foregroundStyle(Color(argb: Palette.textSecondary))
                    .padding(.bottom, 40)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { c.endBreath() }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Tap to skip")
    }
}
