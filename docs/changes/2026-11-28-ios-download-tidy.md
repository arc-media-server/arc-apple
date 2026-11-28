# iPhone and iPad: cancelling downloads, Download only in an episode's menu, no "update the server" note

The owner asked for two things:
- take away the download button beside each episode, keeping Download in the episode's menu;
- drop the note telling people to update their server.

The owner also found that there was no way to cancel a download. The only ways were a swipe on
the Downloads tab, labelled Delete, and Cancel Download in the title's own menu.

## What changed

- **Cancelling a download** on the Downloads tab:
  - Tapping a download that's still under way (preparing, converting, queued or downloading)
    asks "Pause" or "Cancel Download", with its name and how far it has got.
  - Holding any row opens a menu with the same actions as its swipe.
  - On an unfinished download, both the swipe and the menu say **Cancel Download**, with an ✕,
    and it goes straight away. A finished one still says Delete and asks first.
  - Cancel Download is still in a film's or episode's own menu while it downloads.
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

- **Cancel doesn't ask first; Delete does.** Cancelling loses only part of a download, while
  deleting loses a finished one. Plex for iOS cancels from the download's row straight away too.
- **Download lives in the menu only**, as the owner asked. Plex for iOS puts a download button on
  each episode row; Arc keeps the rows clean and leaves Download in the menu and the show's and
  season's Download.

## Checks

- `swift test --package-path ArcKit`: 112 tests, 1 skipped, 0 failures.
- Every `L()` key exists (checked with a script).
- The macOS build: not run (only when the owner asks). The app wasn't compiled here.

## Logging

No change.
