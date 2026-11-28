# Picture in Picture and AirPlay on iPhone and iPad

The next item on the iPhone and iPad list (arc-apple#2).

## What changed

- **Picture in Picture:**
  - The player's top bar has iOS's Picture in Picture button whenever the device can show it.
  - Leaving the app while a title plays (swiping home) starts it by itself, as iOS's own players
    do.
  - The small window's play, pause and skip buttons work, and go to the room in Watch Together.
  - Tapping the window's button brings the player back.
  - Both of Arc's players support it:
    - Apple's player hands over its layer;
    - with mpv, its layer of frames is driven through iOS's sample-buffer playback, which asks
      Arc for the time, the play state, and to play, pause and skip.
- **AirPlay:**
  - The top bar has iOS's AirPlay button, which lists the Apple TVs and speakers nearby.
  - Only Apple's player can send the video itself to an Apple TV. When AirPlay is chosen while
    mpv is playing, Apple's player takes over at the same place, as it already does when mpv
    can't play a file.
  - While the picture is on the Apple TV, or in the small window, the phone shows "Playing with
    AirPlay" (or "Playing in Picture in Picture") where the picture was.
- **The engines (shared with the Apple TV):** `PlaybackEngine` says:
  - which layer it draws into (`pictureLayer`);
  - whether its picture is on another screen (`playingElsewhere`).

  `PlayerModel.useApplePlayer()` switches from mpv for AirPlay. Nothing changes on the Apple TV.

## Decisions

- **The player stays open under Picture in Picture.** The player and its title live on the
  player's screen, so the small window plays over other apps (the main use), but Arc's own pages
  stay behind the player until it's closed.
  - Plex lets you browse its pages with the window open.
  - That needs the player to live outside its screen, which is a larger change for a later PR.
- **AirPlay switches to Apple's player rather than mirroring mpv's picture.** iOS's AirPlay sends
  the stream itself only from Apple's player. A mirrored picture would be the phone's screen,
  controls and all, at lower quality. Apple's player plays what Arc sends for it (as it is, or
  repackaged), the same as the Apple TV's fallback.

## Checks

- The macOS build and the iPhone simulator walk-through passed on run 46171737600 (its first attempt
  stopped when the profile tap didn't register; the re-run went through all 22 screenshots, the
  Watch Together waiting screen included). The Apple TV walk stops at its Search keyboard step, as
  it did before this change.
- `m11-player.jpg` in `2026-11-28-ios-pip-airplay/`: the player's top bar with the AirPlay button.
  The Picture in Picture button appears only when iOS says it's possible, and the simulator didn't
  offer it, so it isn't in the screenshot.
- The simulator can't show Picture in Picture's window or reach an AirPlay device. Neither has been
  tried on a real iPhone or iPad, and both need that before they count as checked:
  - starting Picture in Picture from the button and by swiping home;
  - the window's controls with each player;
  - AirPlay to an Apple TV, and the switch from mpv.

## Logging

- Apple's player taking over for AirPlay: an info record in `PlayerModel` (the engines, never the
  stream's address).
- A Picture in Picture that fails to start: a warning with the error type.
