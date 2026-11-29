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

- **Both, logo small (22 pt) in the bar and "Home" as the title.** The bar's left side was empty,
  so nothing moves down; the title still says where you are. Netflix and Disney+ on iPhone put
  their logo in the same place.
- **Home only.** The other tabs (Libraries, Watchlist, Downloads, Search) keep a plain bar, as
  on Android.

## Checks

- `swift test --package-path ArcKit`: passes (no ArcKit change).
- Not compiled or walked: no macOS run (the owner asked not to for now). Not tried on a device.

## Logging

None needed (layout only).
