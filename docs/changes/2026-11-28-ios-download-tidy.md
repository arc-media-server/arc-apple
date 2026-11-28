# iPhone and iPad: Download only in an episode's menu; no "update the server" note

The owner asked for two things:
- take away the download button beside each episode, keeping Download in the episode's menu;
- drop the note telling people to update their server.

## What changed

- **Episode rows** on a show's page no longer have a download button (or its progress ring and
  tick) beside them. Download is in the episode's menu (hold the row), with Play Next, Watch
  Together and the rest. It opens the Download screen with that episode chosen, as before.
  - The Downloads tab still shows how far each download has got.
  - `DownloadMark` is removed, since nothing uses it now.
- **On a server without smaller copies** the Download screen has no Quality row at all, and
  downloads are originals. The "Updating Arc on the server adds 1080p…" note is gone, and so is
  its string.
  - A server that has smaller copies but can't find FFmpeg still shows "Quality: Original" with
    its note, since that's something whoever looks after the server can fix.
- ArcKit keeps a test of a converting server's real capabilities answer (a follow-up to #66).
  The owner's missing qualities turned out to be their server's version.

## Decisions

- **Download lives in the menu only**, as the owner asked. Plex for iOS puts a download button on
  each episode row; Arc keeps the rows clean and leaves Download in the menu and the show's and
  season's Download.

## Checks

- `swift test --package-path ArcKit`: 112 tests, 1 skipped, 0 failures.
- Every `L()` key exists (checked with a script).
- The macOS build: not run (only when the owner asks). The app wasn't compiled here.

## Logging

No change.
