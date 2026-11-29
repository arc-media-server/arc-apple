# iPhone and iPad title page: buttons under Play

## What changed

The iPhone and iPad title page now has a row of buttons under Play, as Android's phone app has:

- **Play** (or Resume, or a show's next episode), full width, with **Play from Beginning** under it
  when the title is part-watched.
- A row, each an icon over its name, sharing the width evenly:
  - **Mark as Watched / Unwatched** (a film, an episode or a whole show);
  - **Add to / Remove from Watchlist** (a film or a show);
  - **Shuffle** (a show with more than one episode, where play queues work);
  - **Download**: a film's (it then reads Downloading or Downloaded, and tapping it offers Cancel
    Download or Remove Download), or a show's Download screen;
  - **More**: Play Version, Play Next and Add to Queue, Add to Playlist, Rate, and Watch Together.
- The ⋯ button in the navigation bar is gone: everything it held is either in the row or in More.
  More no longer repeats Play, Resume and Play from Beginning.
- Rating a title is now on the iPhone and iPad title page (it was missing from the ⋯ menu).

Watched, Watchlist and rating share one action helper (`Browse.act`) with the title menus, so a
change refreshes the pages in the same way from either.

## Why

The owner asked for Watchlist and the other actions as buttons under Play, "similar to how android
does it", rather than hidden in the ⋯ menu.

## Decisions

- **Same row as Android's phone page** (Watched, Watchlist, Shuffle, Download, More), which follows
  Plex for iOS's row of icon buttons under Play. Plex's row also has a trailer button; Arc's
  trailers stay in the page's Extras row.
- **A held download asks before going.** As a row button, Download changes to Downloading or
  Downloaded and opens a small menu with Cancel or Remove, so one stray tap can't throw away a
  download. In episode menus it stays a single item, as before.
- Apple TV's title page is unchanged (it already has its own buttons).

## Checks

- `swift test --package-path ArcKit`: 113 tests, 0 failures (1 skipped).
- Every `L()` key used is in `Localizable.strings` (two new: `downloads.state_downloaded`,
  `downloads.state_downloading`).
- Not compiled or walked: no macOS build was run (the owner asked not to for now). Not tried on an
  iPhone or iPad.

## Logging

Title actions log at debug when done and a warning (the error's type only) when one fails, as the
title menus already did; no ids or titles.
