# Arc's logo on the iPhone and iPad Home

## What changed

Home on iPhone and iPad now opens with Arc's white logo at the top left, where the large "Home"
title was, as Android's phone app has it in its top bar. It scrolls away with the rows, as the
large title did. "Home" stays as the page's name for VoiceOver and the back button; the logo is
marked as the page's heading. While Home is loading, empty or can't reach Arc, the logo stays at
the top.

## Why

The owner noticed there was no Arc logo on the iPhone's Home (Android shows one).

## Decisions

- **The logo replaces the large title** rather than sitting in the navigation bar: iOS 26 puts
  navigation bar items in glass capsules, and the page keeps the iOS large-title rhythm (heading,
  then rows). Plex for iOS also heads its Home with its own branding rather than the word "Home".
- The other tabs (Libraries, Watchlist, Downloads, Search) keep their names as titles, as on
  Android.

## Checks

- `swift test --package-path ArcKit`: passes (no ArcKit change).
- Not compiled or walked: no macOS run (the owner asked not to for now). Not tried on a device.

## Logging

None needed (layout only).
