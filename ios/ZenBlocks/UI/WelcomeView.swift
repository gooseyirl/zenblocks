import SwiftUI

/**
 * The quiet opening screen: logo, name, a gentle question and one button,
 * each drifting in after the last. After "Stop for now" it shows a goodbye
 * instead, with no button: iOS apps don't close themselves, so the player
 * simply leaves, and next time the welcome greets them again.
 */
struct WelcomeView: View {
    @ObservedObject var c: GameController

    var body: some View {
        let first = c.welcomeIsGoodbye ? 0.4 : 0.15
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                Spacer()
                Image("WelcomeLogo")
                    .resizable()
                    .frame(width: 120, height: 120)
                    .driftIn(0, first: first, id: c.welcomeID)
                    .accessibilityHidden(true)
                Text("Zen Blocks")
                    .font(.zen(34, .bold))
                    .foregroundStyle(Color(argb: Palette.textPrimary))
                    .padding(.top, 18)
                    .driftIn(1, first: first, id: c.welcomeID)
                Text(c.welcomeMessage)
                    .font(.zen(19))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(argb: Palette.textSecondary))
                    .padding(.top, 10)
                    .padding(.horizontal, 40)
                    .driftIn(2, first: first, id: c.welcomeID)
                Group {
                    if let title = c.welcomeButton {
                        Button(action: c.beginFromWelcome) {
                            Text(title)
                                .font(.zen(17, .semibold))
                                .foregroundStyle(Color(argb: Palette.accentDark))
                                .padding(.horizontal, 44)
                                .padding(.vertical, 15)
                                .background(Capsule().fill(Color(argb: Palette.accent)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: 52)
                    }
                }
                .padding(.top, 40)
                .driftIn(3, first: first, id: c.welcomeID)
                Spacer()
                Spacer()
            }
            .frame(maxWidth: .infinity)

            SettingsButton { c.settingsShowing = true }
                .padding(.trailing, 16)
                .padding(.top, 8)
                .driftIn(4, first: first, id: c.welcomeID, target: 0.7)
        }
    }
}

private struct DriftIn: ViewModifier {
    let index: Int
    let first: Double
    let id: Int
    let target: Double
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? target : 0)
            .offset(y: shown ? 0 : 8)
            .onAppear(perform: start)
            .onChange(of: id) { _, _ in
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { shown = false }
                DispatchQueue.main.async(execute: start)
            }
    }

    private func start() {
        withAnimation(.easeOut(duration: 1.1).delay(first + Double(index) * 0.26)) { shown = true }
    }
}

extension View {
    /** Fades and lifts the view in, index steps after the first part. */
    func driftIn(_ index: Int, first: Double, id: Int, target: Double = 1) -> some View {
        modifier(DriftIn(index: index, first: first, id: id, target: target))
    }
}
