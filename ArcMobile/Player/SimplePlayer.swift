import ArcKit
import AVFoundation
import SwiftUI

/// A trailer or other extra, full screen. It goes through a cast link, as Apple's player can't
/// send the sign-in header (the Apple TV's ExtraPlayerScreen does the same).
struct MobileExtraPlayer: View {
    @Environment(AppModel.self) private var app
    let extra: Extra

    var body: some View {
        MobileSimplePlayer(title: extra.title, subtitle: extraLabel(extra), durationMs: extra.durationMs,
                           engine: AVPlayerEngine()) {
            guard let api = app.api else { throw UnexpectedAnswer() }
            ArcLogApp.info("playing an extra (\(extra.kind))")
            return try await api.castLink(for: extra.streamUrl)
        }
    }
}

/// A player with just the basics, full screen: a tap shows or hides close, play/pause, back and
/// forward 10 seconds and the time line, which hide by themselves while it plays. It closes at
/// its end. For extras and for downloads watched on this device; titles streamed from Arc use
/// MobilePlayerScreen.
struct MobileSimplePlayer: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let subtitle: String
    let durationMs: Int64
    let startSeconds: Double
    @State private var engine: PlaybackEngine
    /// Where to play from.
    let source: () async throws -> URL
    /// Told where it was left (0 when it played to the end) as it closes.
    let closed: (Double) -> Void
    @State private var loading = true
    @State private var problem: String?
    @State private var controls = true
    @State private var playing = true
    @State private var hide: Task<Void, Never>?
    @State private var ended = false

    init(title: String, subtitle: String, durationMs: Int64, startSeconds: Double = 0, engine: @autoclosure () -> PlaybackEngine,
         source: @escaping () async throws -> URL, closed: @escaping (Double) -> Void = { _ in }) {
        self.title = title
        self.subtitle = subtitle
        self.durationMs = durationMs
        self.startSeconds = startSeconds
        _engine = State(initialValue: engine())
        self.source = source
        self.closed = closed
    }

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
            closed(ended ? 0 : engine.currentSeconds)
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
                .accessibilityIdentifier("simple-player.close")
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).lineLimit(1)
                    Text(subtitle).font(.subheadline).foregroundStyle(ArcColor.muted).lineLimit(1)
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
            if durationMs > 0 {
                // The engine's position, read twice a second while the controls show.
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    let length = Double(durationMs) / 1000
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
            case .ended:
                ended = true
                dismiss()
            case .failed(let reason):
                ArcLogApp.warn("simple player: it didn't play: \(reason)")
                problem = L("player.failed")
            case .waiting: break
            }
        }
        Task {
            do {
                engine.load(try await source(), headers: [:], startSeconds: startSeconds)
            } catch {
                ArcLogApp.warn("simple player: no address to play: \(type(of: error))")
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
