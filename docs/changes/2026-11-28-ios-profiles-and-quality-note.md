# iPhone and iPad: a centred Who's watching, and saying why there's no smaller copy

The owner asked for a better-looking profile screen, and saw no quality choice on the Download
screen. The missing choice was because their server didn't have arc-media-server#546 yet. The
app gave no hint of that, though, and it would only have noticed an updated server after a
profile was chosen again.

## What changed

- **Who's watching** (`MobileProfilesScreen`) is laid out like the Apple TV's and the web's:
  - the logo, "Who's watching?" and the server's name, centred on the screen;
  - bigger pictures in centred rows, with the last row centred under the others:
    - iPhone: 118 pt, two to a row, or 92 pt three to a row for more than four profiles;
    - iPad: 136 pt, up to five to a row;
  - a soft shadow under each picture, and a small sink while it's held;
  - a larger lock badge for a profile with a PIN;
  - Sign Out as quiet text at the foot, instead of a button under the pictures.
  - It still scrolls when there are many profiles. Watch Downloads with no connection is
    unchanged.
- **The Download screen asks the server again what it offers each time it opens**, so a server
  updated while the app is open shows its qualities straight away.
- **When there are no smaller copies, the screen says so:** a Quality row reads "Original", with
  a line saying why:
  - the server is older than smaller copies ("Updating Arc on the server adds 1080p, 720p and
    480p");
  - or the server has them but can't find FFmpeg.
- `DownloadManager.smaller` (offered, unavailable, unsupported) carries that reason. A passing
  failure to read capabilities when the screen opens keeps what was known.

## Decisions

- **The Quality row always shows**, read-only when only the original is offered. A choice that
  appears and disappears is confusing, and this row explains itself. Plex always shows its
  quality setting.
- **Profiles are centred with big pictures**, as Plex for iOS's and Netflix's pickers are, and
  match the Apple TV's. Two to a row keeps four profiles in a square on an iPhone.

## Checks

- `swift test --package-path ArcKit`: 111 tests, 1 skipped, 0 failures (ArcKit unchanged).
- Every `L()` key exists, checked with a script; the old `downloads.sheet_footer` key is
  removed, as nothing uses it now.
- The macOS build: not run (`CLAUDE.md`: only when the owner asks). The app wasn't compiled here
  (Linux).
- Not tried on a real iPhone or iPad.

## Logging

- info:
  - once per profile: whether originals are allowed and the smaller copies' state (offered,
    unavailable or unsupported);
  - again only if that state changes when the Download screen asks.
- No addresses, ids or names.
