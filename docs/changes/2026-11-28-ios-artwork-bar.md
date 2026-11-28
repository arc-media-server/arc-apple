# iPhone and iPad: the title page's artwork no longer cut off by the top bar

The owner noticed it on an iPhone: on a title's page, a band across the top of the artwork
(behind the back and ⋯ buttons) was blurred and tinted, so the picture looked cut off by the bar.

## What changed

- **iOS 26 blurs whatever is under the navigation bar.** That blur is now off while the
  artwork is at the top, so the picture runs to the top of the screen.
- **Once the page scrolls past the artwork**, the blur and the bar's title come back, so the back
  and ⋯ buttons stay clear over the page's text.
- **No title in the bar over the artwork:** the logo, or the name in large type, is the title
  there.

## Decisions

- **As Apple's TV app and Plex for iOS:** the artwork runs under clear buttons, and the bar's
  title appears only after scrolling.

## Checks

- `swift test --package-path ArcKit`: unchanged (107 tests, 1 skipped, 0 failures).
- The macOS build: not run from this branch; the owner is running the builds.
- Not checked on a real iPhone yet. The owner's screenshot (iOS 26, 9-1-1's page) showed the band.
- Earlier iOS versions have no such blur, so the change only applies on iOS 26.

## Logging

Nothing: it's layout only.
