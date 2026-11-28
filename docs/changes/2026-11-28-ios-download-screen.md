# One Download screen on iPhone and iPad: shows, seasons, episodes and films

The owner asked for a way to download a whole show or a season and to choose seasons and
episodes, and for that same flow to be used for every download, even a single episode. Builds on
the episode downloads (`2026-11-28-ios-download-episodes.md`, arc-apple#63).

## What changed

- **The Download screen** (`ArcMobile/Downloads/DownloadSheet.swift`), a sheet that every
  Download button now opens:
  - **For a show:** quick choices (All, Unwatched, None), then each season with a tick for all of
    it (a dash when only some are chosen) and "3 of 10 chosen · 2 downloaded". Each season opens
    to its episodes, each with a tick.
  - Episodes already on the device show their status (Downloading · 45%, Downloaded · 1.2 GB)
    and can't be chosen again. Episodes not on disk and ones not out yet are dimmed and can't be
    chosen. They're still listed, so nothing disappears.
  - **What starts chosen:**
    - the show's page's Download: every unwatched episode, with the first season that has any
      opened;
    - a season's ⋯, Download Season…: that season;
    - an episode's download button, or Download in its menu: just that episode, with its season
      open.
  - **For a film:** its poster, title, year and file size, and Download.
  - Download (or "Download (12)") adds them to Downloads in the show's order. They download one
    at a time, as before.
  - A note says what happened: "Downloading “Pilot”", "Downloading 12 episodes", or how many
    couldn't be added (a split file, say).
- **Where it opens from:**
  - a show's page: a new Download button beside Shuffle;
  - a season's ⋯ menu: Download Season…;
  - an episode row's download button, a film's Download beside Play, and Download in a film's
    or episode's menu, all of which used to start straight away.
- `Browse.downloading` (a `DownloadRequest`) opens the sheet over the tabs, as Add to Playlist
  does.
- The iPhone walk takes a screenshot of a show's Download screen (m07a-download-show) and a
  film's (m10c-film-download-sheet), then starts the film's download (m10d-film-downloading,
  formerly m10c).

## Decisions

- **Every download goes through the one screen**, as the owner asked, even a single episode or a
  film. Plex for iOS starts a single episode or film straight away and has a separate flow for
  seasons and shows. One screen means one tap more for a single title, but:
  - it's one thing to learn;
  - you see what's already downloaded before adding more;
  - the quality choice can go in this screen when the server converts downloads.
  - The alternative is to keep single titles starting straight away and use the screen only for
    shows and seasons; it's a small change back if the extra tap annoys.
- **A show starts with what's unwatched chosen**, as Plex's "Download Unwatched", because
  that's usually what's wanted on a trip.
- **No sizes for episodes.** Season lists don't carry episodes' files, so a total would mean
  reading every episode first. Each episode's files are read when Download is pressed. A film
  shows its size, since its page has it.
- **No "keep the next 5 unwatched" sync** like Plex's. That needs the app to download by itself
  in the background, which Arc's downloads don't do yet.
- **The Not in This Order tab** can be chosen from the show's screen, but it has no Download
  Season… item.

## Checks

- `swift test --package-path ArcKit`: 107 tests, 1 skipped, 0 failures. ArcKit is unchanged by
  this; the screen's logic is in the app.
- Every `L()` key used exists in `Localizable.strings` (checked with a script), and none is
  repeated.
- The macOS build and the iPhone walk: not run. The owner runs the build. The app wasn't
  compiled here (Linux).
- Not tried on a real iPhone or iPad.

## Limits

- One download at a time, in the show's order, so a whole show takes a while; it carries on when
  the app comes back to the foreground.
- If an episode's files can't be read when Download is pressed, it's skipped and the note says
  how many weren't added.

## Logging

- info: how many episodes were chosen, when more than one (a count only).
- warning:
  - the screen couldn't read the show's seasons or the film (the error's type);
  - how many chosen episodes couldn't be added (counts only).
- Never ids, titles or URLs.
