# Apple TV: pages name their own focus

This was an open item on arc-apple#2: "Pages name their own first focus (fewer focus surprises
after Back)". The icon sidebar's note (`2026-11-01-icon-sidebar.md`) listed it as a limit.

## What changed

- **`PageFocus`** (`ArcTV/Components/PageFocus.swift`) is one modifier the pages share. It
  remembers what was last focused on the page and puts the focus back on it:
  - **after Back**, from a title, a person, a collection or a result opened from the page;
  - **when its place is chosen in the sidebar**.
- If what was focused has gone, it picks the nearest thing:
  - on Home and Recommended, the first card in the same row (after playing, the title may have
    left Continue Watching), else the first title;
  - in a grid, the first title;
  - on a title page, Play when the episode isn't in the season showing.
- **Home and a library's Recommended** still start on their first title, and now also come back
  to the card you last used. Before, coming back could jump to the first card or to wherever tvOS
  put the focus.
- **Choosing a place in the sidebar** puts the focus straight on the page. That's the last thing
  focused there, else its first title, for Home, a library's Recommended or Browse, the Watchlist,
  a collection, a playlist and folders.
  - Before, nothing on the page looked focused until the next press, because the focus sat on an
    invisible stop at the top left.
  - Pages without a focus of their own (Settings, Playlists' list) keep that stop.
- **Search** starts at its keyboard when chosen, as before. Back from a result goes back to that
  result.
- The person page and the title page (back from an actor, More Like This or an extra) go back to
  what opened them.

## Decisions

- **Back returns to what opened the page, and a place comes back where it was left.** This is
  what Plex for Apple TV does, and Arc's Android TV app too ("Coming back to Home returns focus to
  the row last used").
  - The alternative would be to always start at the top of a place. Choosing the place you're
    already in still does that: its first page starts afresh.

## Checks

- `swift test --package-path ArcKit`: 111 tests, 1 skipped, 0 failures. ArcKit is unchanged, and
  this is focus code in the app.
- Not run:
  - the macOS build and tvOS walk, which only run when the owner asks. The walk moves by focus
    checks, so I don't expect it to break, but its "17a" screenshot will now be the library's
    second row, since Recommended starts focused.
  - Not compiled here (Linux).
- Not tried on an Apple TV. That needs the simulator walk or a real remote.

## Limits

- The focus moves a fraction of a second after the page shows (80 ms), because tvOS ignores focus
  changes made while it's moving the focus itself.

## Logging

No change.
