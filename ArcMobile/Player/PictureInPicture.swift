import AVFoundation
import AVKit
import Observation
import SwiftUI
import UIKit

/// Picture in Picture for the player, on whichever engine is playing: Apple's player hands over
/// its layer; mpv's layer of frames is driven through the sample-buffer delegate, which asks this
/// for the time, whether it's paused, and to play, pause and skip. It starts from the player's
/// button, or by itself when the app goes to the background while playing (as iOS's own players).
@MainActor
@Observable
final class PictureInPicture: NSObject {
    /// iOS can show it now (the device supports it and the layer is ready).
    private(set) var possible = false
    private(set) var active = false

    /// What the player is doing, read for the sample-buffer controls.
    struct Playback {
        var playing: () -> Bool
        var positionMs: () -> Int64
        var durationMs: () -> Int64
        var setPlaying: (Bool) -> Void
        var skip: (Int64) -> Void
    }

    @ObservationIgnored private var controller: AVPictureInPictureController?
    @ObservationIgnored private var layerID: ObjectIdentifier?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored var playback: Playback?

    static var supported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    /// Takes the engine's layer (again when the engine changes).
    func attach(_ layer: PictureLayer?) {
        guard Self.supported, let layer else { return }
        let id: ObjectIdentifier
        let source: AVPictureInPictureController.ContentSource
        switch layer {
        case .player(let l):
            id = ObjectIdentifier(l)
            source = .init(playerLayer: l)
        case .frames(let l):
            id = ObjectIdentifier(l)
            source = .init(sampleBufferDisplayLayer: l, playbackDelegate: self)
        }
        guard id != layerID else { return }
        detach()
        layerID = id
        let c = AVPictureInPictureController(contentSource: source)
        c.delegate = self
        c.canStartPictureInPictureAutomaticallyFromInline = true
        controller = c
        observations = [
            c.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { @Sendable [weak self] c, _ in
                let now = c.isPictureInPicturePossible
                Task { @MainActor in if self?.possible != now { self?.possible = now } }
            },
            c.observe(\.isPictureInPictureActive, options: [.new]) { @Sendable [weak self] c, _ in
                let now = c.isPictureInPictureActive
                Task { @MainActor in if self?.active != now { self?.active = now } }
            },
        ]
    }

    func start() {
        guard let controller, controller.isPictureInPicturePossible else { return }
        controller.startPictureInPicture()
    }

    func stop() { controller?.stopPictureInPicture() }

    /// The play state or place changed: the small window's controls read it again (only while
    /// it's showing; Watch Together moves the place often).
    func refresh() {
        guard let controller, controller.isPictureInPictureActive else { return }
        controller.invalidatePlaybackState()
    }

    func detach() {
        observations = []
        controller?.delegate = nil
        if controller?.isPictureInPictureActive == true { controller?.stopPictureInPicture() }
        controller = nil
        layerID = nil
        possible = false
        active = false
    }
}

extension PictureInPicture: AVPictureInPictureControllerDelegate {
    /// Tapping the small window's button brings the player back: it's still open underneath.
    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completion: @escaping (Bool) -> Void) {
        completion(true)
    }

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                failedToStartPictureInPictureWithError error: Error) {
        Task { @MainActor in ArcLogApp.warn("Picture in Picture didn't start: \(type(of: error))") }
    }
}

extension PictureInPicture: AVPictureInPictureSampleBufferPlaybackDelegate {
    // Called on the main thread by AVKit.

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        MainActor.assumeIsolated {
            playback?.setPlaying(playing)
            refresh()
        }
    }

    /// The whole title, placed so that "now" on the host clock is where it's playing (as the
    /// layer's frames are shown as they arrive).
    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        MainActor.assumeIsolated {
            guard let playback else { return CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity) }
            let duration = Double(playback.durationMs()) / 1000
            guard duration > 0 else { return CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity) }
            let start = CACurrentMediaTime() - Double(playback.positionMs()) / 1000
            return CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 1000),
                               duration: CMTime(seconds: duration, preferredTimescale: 1000))
        }
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        MainActor.assumeIsolated { !(playback?.playing() ?? false) }
    }

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                skipByInterval skipInterval: CMTime,
                                                completion completionHandler: @escaping () -> Void) {
        MainActor.assumeIsolated {
            playback?.skip(Int64(skipInterval.seconds * 1000))
            refresh()
        }
        completionHandler()
    }
}

/// iOS's AirPlay button: the list of Apple TVs and speakers to play to.
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = true
        view.tintColor = UIColor(ArcColor.foreground)
        view.activeTintColor = UIColor(ArcColor.foreground)
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
