# Recommended in the iPhone and iPad library

The next item on the iPhone and iPad list (arc-apple#2), now that the Apple TV's Recommended
without the hero (#51) is merged.

## What changed

- **A library opens on Recommended**, as on the Apple TV, the web and Plex. The bar at the top
  reads **Recommended · Browse · Collections**:
  - Recommended shows Arc's rows for the library, such as Continue Watching, Recently Added,
    Because you watched…, Top Rated and More in a genre;
  - Browse is the grid with Sort and Unwatched Only (it was called Titles before; the Apple TV
    and the web call it Browse);
  - Collections is unchanged.
- **The rows are the Apple TV's.** They are titled and shaped the same way: in the shared layout's
  look, otherwise posters, with wide pictures for episodes and Continue Watching. Continue
  Watching's cards keep their Remove from Continue Watching action.
- **Opening a genre's titles** (from search) still goes straight to the grid, filtered to it.
- **Other videos libraries** still show their folders; Arc has no Recommended for them.
- **Shared code:** turning the server's rows into titled rows moved out of the Apple TV's library
  screen into `recommendedRows` (`ArcTV/Models/RecommendedRows.swift`), which both apps use. The
  Apple TV looks and behaves as before.
- The unused "Titles" string is gone from `Localizable.strings`.

## Decisions

- **Recommended first.** Plex for iOS opens a library on Recommended, and so do Arc's other apps.
  The choice is per visit: going back and opening the library again starts on Recommended.
- **No hero on the phone either.** It matches the Apple TV after #51; on a phone a hero would push
  the rows below the fold.

## Checks

- `swift test --package-path ArcKit`: 98 tests, 1 skipped, 0 failures.
- The macOS build, run 46183474254:
  - **Both apps built.**
  - **The iPhone walk passed.** It now opens the first library on Recommended
    (m13-library-recommended, m13a-library-recommended-rows), then taps Browse (m13b-library)
    before Sort. The screenshots are in `2026-11-28-ios-recommended/`.
  - **The Apple TV walk failed at its last step,** looking for the Recommended tab after
    17a-library-recommended-rows. Main fails at the same step in the same way (run 46182763968),
    so this branch didn't cause it.
- Not tried on a real iPhone or iPad.

## Logging

- Loading Recommended logs at debug: the number of rows and how long it took, as the Apple TV does.
  A failure is reported once, through `loadPage`, as everywhere else.
