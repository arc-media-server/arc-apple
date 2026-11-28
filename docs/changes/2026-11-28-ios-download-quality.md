# Download quality on iPhone and iPad

Uses the server's new converted downloads (arc-media-server#546) and their conversion progress
(arc-media-server#547). On a server that offers them,
the Download screen asks for a quality: the Original, or a smaller copy the server makes first.
Builds on the one Download screen (`2026-11-28-ios-download-screen.md`, arc-apple#64).

## What changed

- **Quality on the Download screen**, only when the server offers converted downloads to the
  profile (`downloads_converted` supported, available and allowed):
  - Original, with the file's size when it's known (a film);
  - the server's presets, from `download_qualities` (1080p, 720p, 480p), each with about how big
    the copy will be. The estimate is the preset's bitrate cap plus stereo audio, times how long
    what's chosen runs, so it covers a whole season too.
  - A film doesn't offer presets taller than its picture (no 1080p for a 720p film). The one at
    its own height stays, because it still makes the file smaller.
  - A footer says what each means:
    - Original keeps every audio track, the subtitles and HDR.
    - A smaller copy has one stereo track and no subtitles inside the file, and isn't HDR. It's
      made first, which can take a while.
- **The last quality chosen is offered first next time**, on this device. If the server no
  longer has it, the screen falls back to Original.
- **While the server makes a copy**, Downloads says "Converting to 720p · 42%" with a grey bar,
  from the record's `progress_percent`. An episode's download ring fills with it too.
  - The app asks every 5 seconds while a percentage comes back, rather than backing off to 30.
  - The percentage stops at 99% while the server checks the file. Then the bar restarts for
    the transfer, in white, as "Downloading · 0%".
  - With no percentage (a server before #547, or work still queued there), it says
    "Converting to 720p…".
  - Once it's down, it says "Downloaded · 720p · 1.1 GB".
- **When a copy can't be made**, the row says why, in words:
  - the server can't convert right now;
  - it's out of room for copies;
  - this title can't be converted (an unsupported picture, HDR with no tone mapping, or an
    unreadable source).
  - Tapping it offers **Download Original Instead** or Try Again, and so does its swipe.
  - The original is a new download with a new key, since the server ties a key to the quality
    first asked for. Where it was left off carries over.
- **ArcKit:**
  - `DownloadQuality` (the presets, `estimatedBytes`, `offered`);
  - `Capabilities.downloadQualities`;
  - `prepareDownload(…quality:)`, which sends `mode: "converted"` and `quality`;
  - `mode`/`quality` on records and manifests;
  - `OfflineTitle.quality`. A list saved before this reads as originals.
- **The stand-in Arc** offers the three presets. The walk opens the Quality menu
  (m10c1-download-quality) and keeps Original.

## Decisions

- **The quality is chosen per download, and the last choice is remembered.** Plex has an app-wide
  Download quality setting in its preferences. Arc's server takes the quality per request (see
  #546's note). Choosing on the screen itself shows the size before you commit. Remembering the
  choice gives Plex's "set it once" without a separate setting. A Settings row could be added
  later if wanted.
- **Sizes are estimates, labelled "About".** The server only knows a copy's real size once it has
  made it, and a quiet picture comes out smaller than the cap. The estimate is the most a copy
  should be, roughly.
- **A failed copy doesn't fall back to the original by itself.** The original can be many times
  bigger, so the app asks first.
- **503 when asking for a copy** means the server can't encode at the moment. It's shown as a
  failure rather than retried forever. 503 while fetching bytes still waits and tries again.

## Checks

- `swift test --package-path ArcKit`: 111 tests, 1 skipped, 0 failures. New tests cover:
  - the converted request body;
  - reading capabilities with and without presets;
  - which presets are offered for a source's height;
  - the size estimate;
  - an index saved before quality existed;
  - reading `progress_percent`, the faster polling while converting, and `convertFraction`.
- Every `L()` key exists, none is repeated (checked with a script), and the stand-in still
  parses.
- The macOS build and the iPhone walk: not run. The owner runs the build. The app wasn't
  compiled here (Linux).
- Not tried against a real Arc that converts, or on a real iPhone or iPad. That covers how long
  conversion takes, playback of the converted MP4, and the estimates against real sizes.

## Limits

- Converting and fetching are two bars one after the other, not one combined bar, because the
  server's percentage is of the conversion alone.
- A server restart starts a conversion again from 0%, as the server's note says.
- A converted copy's separate caption files (SRT/WebVTT) aren't fetched yet; that's the same as
  for originals.
- Episodes' Original size isn't shown, because season lists don't carry files.

## Logging

- info: a download added, with its kind and quality preset ("original" or "720p"); a failed copy
  changed to the original (its kind).
- warning: a download failed, with the server's reason code (for example
  `conversion_storage_limit`).
- Never ids, titles, file names or URLs.
