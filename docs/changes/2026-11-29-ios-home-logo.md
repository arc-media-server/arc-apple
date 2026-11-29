# Arc's logo on the iPhone and iPad Home

## What changed

Home on iPhone and iPad now shows Arc's white logo at the left of the top bar, opposite the
profile button, with the "Home" title still under it. Android's phone app shows the logo in its
top bar too. On iOS 26 the logo sits on its own, without the glass bubble iOS gives bar buttons
(it's a mark, not a button). When the page scrolls, "Home" moves into the bar between the two,
as iOS does.

## Why

The owner noticed there was no Arc logo on the iPhone's Home, and preferred showing both the logo
and the title, since the top bar had room.

## Decisions

- **Both, logo small (24 pt high) in the bar and "Home" as the title.** The bar's left side was empty,
  so nothing moves down; the title still says where you are. Netflix and Disney+ on iPhone put
  their logo in the same place.
- **Home only.** The other tabs (Libraries, Watchlist, Downloads, Search) keep a plain bar, as
  on Android.

## Checks

- `swift test --package-path ArcKit`: passes (no ArcKit change).
- Screenshots workflow (iPhone, run 46321500945, on a preview branch with the open iPhone PRs):
  compiles and walks. That run showed the logo far too small (the bar offers its items little
  width, so the logo shrank to fit); it now keeps its size (`fixedSize`), checked in a second run.
- Not tried on a device.

## Logging

None needed (layout only).

## Pictures

- `docs/changes/2026-11-29-ios-home-logo/home.jpg`: Home with the logo (Screenshots workflow run
  46322884954).
- The README's four iPhone pictures (`docs/screenshots/iphone-*.jpg`) are retaken from the same
  run, which included the open iPhone PRs (#73's title buttons, #70, #71). Merge this one last
  so the pictures match main.
