import ArcKit
import AVFoundation
import SwiftUI

/// The pre-roll videos before a film on iPhone and iPad (`PrerollQueue`, shared with the Apple
/// TV), then the film's player. Skip, at the bottom right, moves to the next clip or the film;
/// the close button leaves the player.
struct MobilePrerollGate<Player: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(Browse.self) private var browse
    let request: PlayRequest
    @ViewBuilder let player: () -> Player
    @State private var queue = PrerollQueue()

    var body: some View {
        if queue.done {
            player()
        } else {
            ZStack {
                Color.black.ignoresSafeArea()
                MobileEngineSurface(engine: queue.engine).ignoresSafeArea()
                VStack {
                    HStack {
                        Button(action: close) {
                            Image(systemName: "xmark")
                                .font(.system(size: 17, weight: .semibold))
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(.black.opacity(0.35)))
                        }
                        .accessibilityLabel(Text(L("common.close")))
                        .accessibilityIdentifier("preroll.close")
                        Spacer()
                    }
                    Spacer()
                    if !queue.clips.isEmpty {
                        HStack {
                            Spacer()
                            Button(L("player.skip_preroll")) { queue.next() }
                                .font(.subheadline.weight(.semibold))
                                .arcGlassButton()
                                .accessibilityIdentifier("preroll.skip")
                        }
                    }
                }
                .foregroundStyle(ArcColor.foreground)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
            .preferredColorScheme(.dark)
            .task {
                // The film's player sets the same: sound with the silent switch on, sideways on iPhone.
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
                try? AVAudioSession.sharedInstance().setActive(true)
                Orientation.landscapeOnPhone()
                await queue.start(request, api: app.api)
            }
        }
    }

    private func close() {
        queue.finish()
        Orientation.release()
        browse.playing = nil
    }
}
