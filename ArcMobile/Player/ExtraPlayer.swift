import ArcKit
import AVFoundation
import SwiftUI

/// A trailer or other extra, full screen: a tap shows or hides close, play/pause, back and forward
/// 10 seconds and the time line, which hide by themselves while it plays. It closes at its end.
/// It goes through a cast link, as Apple's player can't send the sign-in header (the Apple TV's
/// ExtraPlayerScreen does the same).
struct MobileExtraPlayer: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let extra: Extra
    @State private var engine = AVPlayerEngine()
    @State private var loading = true
    @State private var problem: String?
    @State private var controls = true
    @State private var playing = true
    @State private var hide: Task<Void, Never>?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            MobileEngineSurface(engine: engine).ignoresSafeArea()
            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .onTapGesture { if controls { controls = false } else { show() } }
            if loading && problem == nil { ProgressView().controlSize(.large).tint(ArcColor.foreground) }
            if let problem {
                VStack(spacing: 16) {
                    Text(problem).foregroundStyle(ArcColor.muted).multilineTextAlignment(.center)
                    Button(L("common.close")) { dismiss() }.arcGlassButton()
                }
                .padding(24)
            } else {
                overlay
                    .opacity(controls ? 1 : 0)
                    .allowsHitTesting(controls)
                    .animation(.easeInOut(duration: 0.2), value: controls)
            }
        }
        .statusBarHidden(!controls)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .onAppear(perform: begin)
        .onDisappear {
            hide?.cancel()
            engine.stop()
            Orientation.release()
        }
    }

    private var overlay: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(.black.opacity(0.35)))
                }
                .accessibilityLabel(Text(L("common.close")))
                .accessibilityIdentifier("extra.close")
                VStack(alignment: .leading, spacing: 2) {
                    Text(extra.title).font(.headline).lineLimit(1)
                    Text(extraLabel(extra)).font(.subheadline).foregroundStyle(ArcColor.muted).lineLimit(1)
                }
                Spacer()
            }
            Spacer()
            HStack(spacing: 56) {
                Button { skip(-10) } label: { Image(systemName: "gobackward.10").font(.system(size: 30, weight: .medium)) }
                Button { toggle() } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 46)).frame(width: 64, height: 64)
                }
                .accessibilityLabel(Text(playing ? L("mobile.pause") : L("details.play")))
                Button { skip(10) } label: { Image(systemName: "goforward.10").font(.system(size: 30, weight: .medium)) }
            }
            .buttonStyle(.plain)
            .opacity(loading ? 0 : 1)
            Spacer()
            if extra.durationMs > 0 {
                // The engine's position, read twice a second while the controls show.
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    let length = Double(extra.durationMs) / 1000
                    let at = min(engine.currentSeconds, length)
                    VStack(spacing: 4) {
                        ProgressView(value: at, total: max(length, 1)).tint(ArcColor.foreground)
                        HStack {
                            Text(PlayerText.time(Int64(at * 1000)))
                            Spacer()
                            Text("-" + PlayerText.time(Int64(max(0, length - at) * 1000)))
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(ArcColor.muted)
                    }
                }
            }
        }
        .foregroundStyle(ArcColor.foreground)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background {
            LinearGradient(stops: [.init(color: .black.opacity(0.65), location: 0), .init(color: .clear, location: 0.25),
                                   .init(color: .clear, location: 0.7), .init(color: .black.opacity(0.75), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }

    private func begin() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        Orientation.landscapeOnPhone()
        engine.onEvent = { event in
            switch event {
            case .ready:
                loading = false
                show()
            case .ended: dismiss()
            case .failed(let reason):
                ArcLogApp.warn("an extra didn't play: \(reason)")
                problem = L("player.failed")
            case .waiting: break
            }
        }
        Task {
            guard let api = app.api else { return }
            do {
                let url = try await api.castLink(for: extra.streamUrl)
                ArcLogApp.info("playing an extra (\(extra.kind))")
                engine.load(url, headers: [:], startSeconds: 0)
            } catch {
                ArcLogApp.warn("an extra's link failed: \(type(of: error))")
                problem = L("player.failed")
            }
        }
    }

    private func toggle() {
        if engine.isPlaying { engine.pause() } else { engine.play() }
        playing = engine.isPlaying
        show()
    }

    private func skip(_ seconds: Double) {
        engine.seek(to: max(0, engine.currentSeconds + seconds))
        show()
    }

    /// Shows the controls, and hides them again after a few seconds of playing.
    private func show() {
        controls = true
        hide?.cancel()
        hide = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled, engine.isPlaying { controls = false }
        }
    }
}
