# Trailers and extras on the iPhone and iPad title page

An item on the iPhone and iPad list (arc-apple#2): the Apple TV's Trailers & Extras row, on
iPhone and iPad.

## What changed

- **A Trailers & Extras row** on a title's page, under the cast and above More Like This, as on
  the Apple TV and Plex.
  - Each card is a wide picture with a play mark, the name, and what it is and how long
    ("Trailer · 2:31").
- **Tapping one plays it full screen**, sideways on iPhone, in a simple player:
  - a tap shows or hides the controls, which hide by themselves while it plays;
  - close, play/pause, back and forward 10 seconds, and how far it has played;
  - it closes at its end.
- **The title's theme tune fades out** when an extra starts, as it does for the film.
- **Shared code:** "Trailer · 2:31" moved out of the Apple TV's title page into `extraLabel`
  (`ArcTV/Models/ExtraLabel.swift`), which both apps use. The Apple TV looks the same.

## Decisions

- **A simple player for extras**, like the Apple TV's, rather than Arc's full player.
  - Extras have no subtitles, versions, Up Next or resume point to offer, so the full player's
    controls would mostly be empty.
  - Plex for iOS also plays trailers with a plainer player than its film player.
  - The timeline shows progress but isn't dragged, since extras are short. If that's wanted, it can
    use the full player's timeline.
- **Apple's player, through a cast link**, as on the Apple TV: Apple's player can't send the
  sign-in header, and the link carries its own token.

## Checks

- `swift test --package-path ArcKit`: 98 tests, 1 skipped, 0 failures.
- The macOS build, run 46183933974:
  - **Both apps built.**
  - **The iPhone walk** scrolled a film's page to its extras (m10a-film-extras) and played the
    first (m10b-extra-player, still loading 4 s in on the simulator). It closed the extra and went
    on through the player, Libraries and Watchlist to Watch Together's lobby (m19). It then timed
    out looking for the Home tab after Leave, a step this change doesn't touch. The Recommended
    branch's walk passed that step, so it needs another run.
  - **The Apple TV walk** stopped looking for the player's Cast button. Main's Apple TV walk also
    fails (run 46182763968), at a later step.
  - The screenshots are in `2026-11-28-ios-extras/`.
- Not tried on a real iPhone or iPad.

## Logging

- As on the Apple TV:
  - info: an extra starting, with its kind (never its link);
  - a warning: an extra that won't play, or whose link fails (the error type only).
