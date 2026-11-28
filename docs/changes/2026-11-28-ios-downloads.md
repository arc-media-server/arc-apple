# Downloads on iPhone and iPad

An item on the iPhone and iPad list (arc-apple#2), using the server's original downloads
(arc-media-server#62, `docs/DOWNLOADS-OFFLINE-API.md`). Films and episodes can be downloaded to the
device and watched without a connection.

## What changed

- **Download**, where the server lets the profile download (`downloads_original`: supported,
  available and allowed):
  - on a film's page beside Play;
  - in a film's or episode's menu (holding its card, or the page's ⋯).
  - It becomes Cancel Download while it's fetched, and Remove Download once it's on the device.
- **A Downloads tab** (only when the profile may download, or already has downloads here):
  - the profile's downloads, newest first, each with its poster;
  - a status line: Preparing…, Waiting, Downloading · 45% of 2.1 GB, Paused, Checking…,
    Downloaded · 2.1 GB, or why it failed;
  - swipe to pause, carry on or delete;
  - tap a downloaded one to play it from the device, carrying on where it was left.
- **Watch Downloads with no connection:** when Who's watching can't reach the server, a button
  opens the Downloads list of the last profile used on this device.
- **How a download works** (`ArcMobile/Downloads/DownloadManager.swift`), following the
  server's handoff:
  - register the download once (the same key always answers with the same record);
  - ask whether it's ready, less often as time goes on (1 s, up to 30 s);
  - read the manifest;
  - check there's space (the file plus a tenth of the free space, at least 200 MB and at most
    1 GB);
  - fetch the original in 16 MB ranges into a partial file;
  - check the whole file's size and SHA-256, then move it into place;
  - release the server's record.
  - What each range answer means is ArcKit's `TransferStep` (tested): add the bytes; replace the
    file on a full 200; finished on a 416 that matches; start again on a range that doesn't
    follow on; wait on 429/503 (Retry-After); prepare afresh on 409 or a changed size; stop on
    401/403.
  - A different preparation's bytes are never added to an earlier one's.
  - One download at a time. A lost connection leaves it waiting; it carries on when the app comes
    back to the foreground or the profile is chosen again.
- **Where they live:** Application Support/Downloads, excluded from backups, with a list
  (`index.json`) of each download's server, profile, title details, progress and where it was
  left.
- **One simple player** for extras and downloads (`MobileSimplePlayer`, the extras player made
  general). Downloads play with the app's usual engine (mpv, or Apple's player if chosen), so MKV
  originals play.
- **ArcKit** `Downloads.swift`: the records, the manifest, the API calls (prepare, read, the
  manifest, release, range requests carrying the sign-in only to this server), `TransferStep`,
  `ContentRange`, the polling delays, the device's list (`OfflineIndex`, `OfflineTitle`) and the
  space check.
- **The stand-in Arc** answers capabilities and the downloads routes, so the walk can download
  the sample clip. The walk takes three screenshots: m10c-film-downloading, m20-downloads and
  m20a-offline-player.

## Decisions

- **Originals only**, as the server offers. Plex also offers converted downloads at a chosen
  quality, which Arc doesn't support yet (`downloads_converted`). A quality choice can be added
  when the server has it.
- **Download is a page button for films, and a menu item for episodes**, as Plex for iOS. Whole
  seasons and shows aren't downloaded in one go: the server prepares one file at a time. A
  "Download season" button could queue each episode later.
- **The tab is shown only when it's useful**: the profile may download, or downloads exist on
  the device. Plex always shows Downloads. Hiding it keeps the tab bar short for profiles that
  can't download.
- **Watch state while offline stays on this device.** There's no offline sync API yet, and the
  handoff says not to send late events through live playback. The downloads list remembers where
  each was left and carries on from there.
- **Offline, only the last profile used here, and only one without a PIN**, since a PIN can't be
  checked offline. After signing out or changing server, downloads aren't offered offline.
  They stay on the device for that profile, show again when it signs in, and are deleted from
  the Downloads tab.
- **Each download is released on the server once it's on the device** (and on delete), so the
  server doesn't hold prepared copies. The original is never touched, and deleting a download
  never asks the server to delete anything.
- **Range pieces with ordinary requests**, not iOS background transfers. The server has no
  resume validator, so a background download couldn't be resumed safely after it was cut off.
  Pieces mean a cut-off connection loses at most 16 MB. Fetching carries on for a short while in
  the background, as iOS allows.

## Checks

- `swift test --package-path ArcKit`: 107 tests, 1 skipped, 0 failures. New tests cover the
  request bodies and paths, the manifest, release, range headers, Content-Range, every
  TransferStep case, polling, the device's list per profile, and the space check.
- The stand-in's download routes tried locally: capabilities, prepare, manifest, and a 206 range
  with its Content-Range.
- The macOS build and the iPhone walk: not run from this branch. The owner is running the build
  once all of tonight's branches are in.
- Not tried on a real iPhone or iPad. That includes background, suspension, airplane-mode
  playback, running out of space, and big files. The server's handoff lists those device checks;
  none is marked done.

## Limits

- **Captions:** the original's own subtitles play; the separate SRT/WebVTT files the manifest
  can list aren't fetched yet.
- **No backdrop or logo** kept: just the poster.
- **No guarantee that a download finishes in the background**; it carries on when the app is
  opened again.
- **Episodes are listed individually**, not grouped under their show.

## Logging

- info:
  - a download added (with its kind), complete or deleted;
  - downloads waiting for a connection, or stopped because the sign-in was refused;
  - a download playing (its kind).
- warning:
  - a download failed (a reason code only);
  - the list couldn't be saved.
- debug: capabilities unavailable, or a poster not kept.
- Never ids, URLs, tokens, file names or titles.
