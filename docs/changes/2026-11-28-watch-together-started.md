# Watch Together: the lobby lasts until someone presses Play

On Apple TV, iPhone and iPad, the Watch Together lobby now stays until the room's `started` says
someone has played it (arc-media-server#487). This was an open item on arc-apple#2.

## What changed

- **Before:** the apps guessed when the lobby was over. A room that wasn't paused, or wasn't at
  0:00, counted as started. A room made from a resume point (say Continue Watching at 42 minutes)
  is paused at 42:00 before anyone plays it. So the lobby closed at once and the others were
  dropped into a paused player without the code or the Start button.
- **Now:**
  - `WatchRoom` reads `started`.
  - `hasStarted` uses it, and falls back to the old guess when an older server doesn't send it.
  - Both players (the Apple TV's and the iPhone/iPad's) use `hasStarted` both when they open and
    when the room changes.
- The stand-in Arc sends `started`, set once Play is pressed.

## Decisions

- **Keep the old guess for older servers**, as `docs/WATCH-TOGETHER-API.md` says, so a room on a
  server before #487 still leaves the lobby when it plays. LG/Samsung reads `started` the same way.
- Plex's Watch Together has no lobby of this kind, so there's no Plex behaviour to match. This
  follows Arc's own room design.

## Checks

- `swift test --package-path ArcKit`: 112 tests, 1 skipped, 0 failures. The new test covers:
  - a room paused at a resume point and not yet started;
  - played and then paused;
  - playing;
  - the old guess when `started` is missing.
- The stand-in still parses.
- Not run: the macOS build (only when the owner asks); the apps weren't compiled here (Linux).
- Not tried with two real devices in one room.

## Logging

No change.
