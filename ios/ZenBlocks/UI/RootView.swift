import SwiftUI

/** Hosts one of the controller's UIKit views (the board or the scene ambience) in SwiftUI. */
struct UIViewHost: UIViewRepresentable {
    let view: UIView

    func makeUIView(context: Context) -> UIView { view }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

/** The one screen: background and scene, the HUD and board, and the overlays on top. */
struct RootView: View {
    @StateObject private var c = GameController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(argb: c.backgroundTop), Color(argb: Palette.blend(c.backgroundTop, Palette.white, 0.09))],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            UIViewHost(view: c.sceneView)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                HUDView(c: c)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                UIViewHost(view: c.gameView)
            }
            .frame(maxWidth: 720)
            .opacity(c.contentVisible ? 1 : 0)
            .allowsHitTesting(c.contentVisible && !c.levelCompleteShowing && !c.breathing)

            if c.levelCompleteShowing {
                LevelCompleteView(c: c)
                    .transition(.opacity)
                    .zIndex(1)
            }
            if c.breathing {
                BreathView(c: c)
                    .transition(.opacity)
                    .zIndex(2)
            }
            if c.welcomeShowing {
                WelcomeView(c: c)
                    .transition(.opacity)
                    .zIndex(3)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $c.settingsShowing) {
            SettingsView(c: c)
        }
        .onChange(of: scenePhase) { _, phase in
            c.scenePhaseChanged(phase)
        }
    }
}
