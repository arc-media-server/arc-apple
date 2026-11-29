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
/// MobilePlayerScreen. It has iOS's AirPlay button too, as that player does: choosing an Apple TV
/// while mpv plays moves to Apple's player at the same place, since only it sends the video.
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
    /// The video is playing on an Apple TV (AirPlay): the picture here is empty.
    @State private var elsewhere = false
    /// Apple's player took over for AirPlay: if it can't play the file, say why.
    @State private var forAirPlay = false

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
            MobileEngineSurface(engine: engine)
                .id(ObjectIdentifier(engine))
                .ignoresSafeArea()
            if elsewhere {
                VStack(spacing: 12) {
                    Image(systemName: "airplayvideo").font(.system(size: 44, weight: .light))
                    Text(L("mobile.airplay_playing")).font(.subheadline)
                }
                .foregroundStyle(ArcColor.muted)
                .allowsHitTesting(false)
            }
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
        // AirPlay chosen or left: Apple's player takes over from mpv, and the picture here says
        // where it's playing. (Apple's player says so a moment after the route changes.)
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: RunLoop.main)) { _ in
            let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
            if outputs.contains(where: { $0.portType == .airPlay }) { useApplePlayer() }
            Task { @MainActor in
                for wait in [0.5, 1.5] {
                    try? await Task.sleep(for: .seconds(wait))
                    elsewhere = engine.playingElsewhere
                }
            }
        }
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
                AirPlayButton()
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(.black.opacity(0.35)))
                    .accessibilityLabel(Text(L("mobile.airplay")))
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
        play(at: startSeconds)
    }

    /// Loads the source into the engine, from `seconds`.
    private func play(at seconds: Double) {
        engine.onEvent = { event in
            switch event {
            case .ready:
                loading = false
                playing = true
                show()
            case .ended:
                ended = true
                dismiss()
            case .failed(let reason):
                ArcLogApp.warn("simple player: it didn't play\(forAirPlay ? " for AirPlay" : ""): \(reason)")
                problem = L(forAirPlay ? "mobile.airplay_failed" : "player.failed")
            case .waiting: break
            }
        }
        Task {
            do {
                engine.load(try await source(), headers: [:], startSeconds: seconds)
            } catch {
                ArcLogApp.warn("simple player: no address to play: \(type(of: error))")
                problem = L("player.failed")
            }
        }
    }

    /// AirPlay sends video only from Apple's player: when mpv is playing, the same place with
    /// Apple's player (once).
    private func useApplePlayer() {
        guard !(engine is AVPlayerEngine), problem == nil, !loading else { return }
        ArcLogApp.info("simple player: AirPlay chosen, Apple's player takes over from mpv")
        let at = ended ? 0 : engine.currentSeconds
        engine.onEvent = nil
        engine.stop()
        engine = AVPlayerEngine()
        forAirPlay = true
        loading = true
        play(at: at)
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
