# AirPlay for downloads, trailers and extras on iPhone and iPad

The owner asked for AirPlay "on the missing areas". Titles streamed from Arc had AirPlay since
`2026-11-28-ios-pip-airplay.md` (#54). Downloads, trailers and extras play in the simpler player
(`MobileSimplePlayer`), which didn't have the button.

## What changed

- **The simpler player's top bar has iOS's AirPlay button**, the same `AirPlayButton` as the main
  player, beside the title.
- **Choosing an Apple TV:**
  - A download playing in mpv moves to Apple's player at the same place, since only Apple's player
    sends the video itself. This is what the main player does.
  - Trailers and extras already use Apple's player, so they just go.
  - The picture here then says "Playing with AirPlay", and the buttons still pause, skip and close.
- **When Apple's player can't play the file** (a downloaded original in a format it doesn't read,
  such as some MKV files), the player says it can't be played with AirPlay. It also tells you to
  choose the iPhone or iPad in AirPlay and play it again, rather than giving the general failure.
  - Smaller copies (MP4, H.264, stereo AAC) are what Apple's player plays best.

## Decisions

- **Switch to Apple's player rather than mirror the screen**, as the main player does: mirroring
  sends the phone's whole screen at lower quality and keeps the phone's screen on.
- Plex for iOS has AirPlay for downloaded items too.

## Checks

- `swift test --package-path ArcKit`: 113 tests, 1 skipped, 0 failures. ArcKit is unchanged.
- Every `L()` key in the player exists (script).
- Not run: the macOS build (owner declined for now). Not compiled here (Linux).
- Not tried on a real iPhone or iPad with an Apple TV. The simulator can't reach AirPlay.

## Logging

- info: "simple player: AirPlay chosen, Apple's player takes over from mpv".
- warning: "it didn't play for AirPlay", with the engine's reason, when Apple's player can't play
  the file.
- Never titles, file names or URLs.
