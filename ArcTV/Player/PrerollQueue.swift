import ArcKit
import Foundation

/// The pre-roll videos chosen in Arc's Settings, played before a film (the web's Player.tsx), for
/// the Apple TV's and the iPhone's gates alike. Pre-rolls never stand in the way: a clip that
/// fails moves on, and a list that fails or takes over 3 seconds plays the film without them.
@MainActor @Observable
final class PrerollQueue {
    private(set) var clips: [PrerollClip] = []
    private(set) var index = 0
    /// Time for the film: the clips are over, skipped, or there were none.
    private(set) var done = false
    let engine = AVPlayerEngine()

    /// Loads the list and plays the first clip, or finishes at once when there's nothing to play.
    func start(_ request: PlayRequest, api: ArcAPI?) async {
        guard request.wantsPreroll, let api else { done = true; return }
        self.api = api
        let itemId = request.item.id
        let list: [PrerollClip]? = await withTaskGroup(of: [PrerollClip]?.self) { group in
            group.addTask { try? await api.preroll(itemId) }
            group.addTask {
                try? await Task.sleep(for: .seconds(3))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let list else {
            ArcLogApp.warn("pre-rolls didn't load in time; playing the film")
            done = true
            return
        }
        guard !list.isEmpty else { done = true; return }
        ArcLogApp.info("playing \(list.count) pre-roll videos before the film")
        clips = list
        engine.onEvent = { [weak self] event in
            switch event {
            case .ended: self?.next()
            case .failed(let reason):
                ArcLogApp.warn("a pre-roll didn't play: \(reason)")
                self?.next()
            case .ready, .waiting: break
            }
        }
        await play(0)
    }

    /// Skip: the next clip, or the film.
    func next() {
        let at = index + 1
        if clips.indices.contains(at) {
            ArcLogApp.debug("moving on from a pre-roll")
            Task { await play(at) }
        } else {
            finish()
        }
    }

    /// Stops the clips (the film is next, or the player is closing).
    func finish() {
        guard !done else { return }
        engine.stop()
        done = true
    }

    private var api: ArcAPI?

    /// Plays clip `at` through a cast link (Apple's player can't send the sign-in header), or
    /// moves on when there's no link.
    private func play(_ at: Int) async {
        guard let api, clips.indices.contains(at) else { finish(); return }
        index = at
        do {
            let url = try await api.castLink(for: clips[at].url)
            guard index == at, !done else { return }
            engine.load(url, headers: [:], startSeconds: 0)
        } catch {
            ArcLogApp.warn("a pre-roll's link failed: \(type(of: error))")
            if index == at { next() }
        }
    }
}
