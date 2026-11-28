import ArcKit
import SwiftUI

/// Plays the pre-roll videos before a film (`PrerollQueue`), then the film's player. Skip
/// (focused) moves to the next clip or the film; Back leaves the player, as everywhere.
struct PrerollGate<Player: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(Browse.self) private var browse
    let request: PlayRequest
    @ViewBuilder let player: () -> Player
    @State private var queue = PrerollQueue()
    @FocusState private var skipFocused: Bool

    var body: some View {
        if queue.done {
            player()
        } else {
            ZStack(alignment: .bottomTrailing) {
                Color.black.ignoresSafeArea()
                ExtraSurface(engine: queue.engine).ignoresSafeArea()
                if !queue.clips.isEmpty {
                    Button(L("player.skip_preroll")) { queue.next() }
                        .arcGlassButton()
                        .focused($skipFocused)
                        .padding(60)
                }
            }
            .onExitCommand {
                queue.finish()
                browse.playing = nil
            }
            .onChange(of: queue.clips.isEmpty) { _, empty in if !empty { skipFocused = true } }
            .task { await queue.start(request, api: app.api) }
        }
    }
}
