# iPhone and iPad: Download for episodes and from rows

The owner saw the Downloads tab but found no way to download anything from a show.

## Why

- A film's page had Download beside Play, but episodes had none.
- Arc's lists (a season's episodes, Home's rows) send each title without its files, to stay
  light.
- Download waited for the file details before showing, so it never appeared for anything that
  came from a list. That covered every episode.

## What changed

- **Download shows from lists too.** When tapped, it reads the title's files first, then starts.
  This applies to an episode's or a card's menu (press and hold).
- **Each episode row has a download mark at its right, as in Plex for iOS:**
  - a download button;
  - then a ring that fills as it downloads;
  - then a tick once it's on the device.
  - A failed download shows a "!" mark; Downloads says why.
  - Cancel and Remove are in the row's menu (press and hold), and in the Downloads tab.
- **A short note at the top** confirms "Downloading “Pilot”". If the server can't be reached, or
  the file can't be downloaded (split into parts), the note says so.

## Decisions

- **A mark on every episode row, as Plex**, rather than only in the press-and-hold menu, which
  is easy to miss.
- **No whole-season download yet:** the server prepares one file at a time. A season's ⋯ menu
  could queue each episode later.

## Checks

- `swift test --package-path ArcKit`: 107 tests, 1 skipped, 0 failures (no ArcKit change).
- The macOS build: not run from this branch; the owner is running the builds. The walk's show
  page (m08-show-episodes) will show the marks.
- Not tried on a real iPhone or iPad.

## Logging

- a warning: a title's files couldn't be read before downloading (the error type only).
