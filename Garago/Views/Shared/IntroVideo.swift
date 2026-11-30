import AVFoundation
import SwiftUI
import UIKit

/// Vidéo d'introduction, montrée une seule fois au premier lancement.
/// Elle se passe d'un toucher, ne se joue pas si « Réduire les animations » est actif,
/// et son audio respecte le mode silencieux sans couper la musique en cours.
private struct IntroVideoModifier: ViewModifier {
    let settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShowing: Bool

    init(settings: AppSettings) {
        self.settings = settings
        let url: URL? = Bundle.main.url(forResource: "Intro", withExtension: "mp4")
        let wanted: Bool = LaunchConfiguration.allowsIntro && !settings.hasSeenIntro && url != nil
            && !UIAccessibility.isReduceMotionEnabled
        _isShowing = State(initialValue: wanted)
    }

    func body(content: Content) -> some View {
        content.overlay {
            if isShowing, let url = Bundle.main.url(forResource: "Intro", withExtension: "mp4") {
                IntroVideoView(url: url, finish: finish)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onAppear {
            // Vue une fois suffit, même si elle est interrompue : elle ne doit jamais gêner un lancement.
            if isShowing { settings.hasSeenIntro = true }
        }
    }

    private func finish() {
        withAnimation(.easeOut(duration: reduceMotion ? 0 : 0.35)) { isShowing = false }
    }
}

extension View {
    func introVideo(settings: AppSettings) -> some View { modifier(IntroVideoModifier(settings: settings)) }
}

private struct IntroVideoView: View {
    let url: URL
    let finish: () -> Void

    var body: some View {
        ZStack {
            // La vidéo est en 9:16 : au-dessus et en dessous, le fond prolonge les teintes de ses bords.
            VStack(spacing: 0) {
                Color(red: 0x8F / 255, green: 0x8B / 255, blue: 0x89 / 255)
                Color(red: 0xC0 / 255, green: 0xBA / 255, blue: 0xB9 / 255)
            }
            .ignoresSafeArea()
            PlayerSurface(url: url, finish: finish)
                .aspectRatio(9.0 / 16.0, contentMode: .fit)
                // Bords haut et bas fondus dans le fond : aucune couture visible sur les écrans plus allongés.
                .mask(LinearGradient(
                    stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                            .init(color: .black, location: 0.94), .init(color: .clear, location: 1)],
                    startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
                .accessibilityLabel(String(localized: "Vidéo de présentation de Garago"))
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: finish)
        .overlay(alignment: .topTrailing) {
            Button(String(localized: "Passer"), action: finish)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.black.opacity(0.35), in: Capsule())
                .padding()
        }
    }
}

private struct PlayerSurface: UIViewRepresentable {
    let url: URL
    let finish: () -> Void

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        let player = AVPlayer(url: url)
        player.actionAtItemEnd = .pause
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        context.coordinator.observe(player: player, finish: finish)
        player.play()
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {}

    static func dismantleUIView(_ uiView: PlayerView, coordinator: Coordinator) {
        uiView.playerLayer.player?.pause()
        coordinator.stop()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var tokens: [NSObjectProtocol] = []

        func observe(player: AVPlayer, finish: @escaping () -> Void) {
            // Fin de lecture ou échec : dans les deux cas l'app s'ouvre.
            for name in [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification] {
                tokens.append(NotificationCenter.default.addObserver(forName: name, object: player.currentItem, queue: .main) { _ in finish() })
            }
        }

        func stop() {
            tokens.forEach(NotificationCenter.default.removeObserver)
            tokens = []
        }
    }
}

private final class PlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}
