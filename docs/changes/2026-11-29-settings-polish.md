# Settings polish on Apple TV, iPhone and iPad

The owner asked for a polish pass on the settings menu. I compared it with Arc's Android TV app's
Settings, which has the profile's full set of playback and subtitle preferences. Apple's showed
only part of it.

## What changed

- **One shared section of the profile's preferences** (`ArcTV/Components/PreferenceRows.swift`).
  Both Settings screens use it, so they can't drift apart. It holds the same rows, in the same
  order, as Android TV's:
  - **Playback:** Auto-Play Next Episode, Skip Intros Automatically, Theme Music, Hide Spoilers,
    Show Missing Episodes, and new, **Preferred Audio Language** ("The file's default" or a
    language).
  - **Subtitles**, now its own section:
    - Show Subtitles (the mode that was there);
    - new: **Subtitle Language** (None or a language);
    - new: **Size, Colour, Background and Position**.

    Both players already draw subtitles in the profile's style. Until now it could only be
    changed on the web or Android TV.
  - Under it: "These follow your profile, on every device. Choosing a track in the player updates
    them too." If a change didn't save, the message shows there instead.
  - Every choice opens its own list, as the system's Settings do. On iPhone the Subtitles choice
    used to be a pop-up menu whose long answers were cut off.
  - The languages are the other apps' list, named in the device's language. A language chosen in
    the player that isn't in the list still shows.
- **iPhone and iPad:**
  - The player choice has its own section, "This Device", with a note: "mpv plays the most kinds
    of file. AirPlay switches to Apple's player by itself."
  - Sign Out asks "Sign this iPhone out?" or "Sign this iPad out?". Before, it said "Sign this
    Apple TV out?".
  - Send Logs and Detailed Logging sit under a "Troubleshooting" heading.
- **Apple TV:**
  - In "Profile and Server", Sign Out is last, after Use Another Server, as Apple's own Settings
    put it.
  - The logs rows have the "Troubleshooting" heading, with their note as the section's footer
    rather than a row.
- The walks scroll further to reach Sign in automatically and Send logs. The iPhone walk takes a
  new screenshot of the subtitle rows (m16b-settings-subtitles).

## Decisions

- **Match Android TV's set and order** rather than add Apple-only settings. The rules ask for the
  same feature with the same name in every app. Plex keeps subtitle size, colour and position in
  the app's own settings too.
- **The labels keep the other apps' wording** ("Sign in automatically", "Send logs"), even though
  Apple's own Settings would capitalise every word, so the same setting reads the same everywhere.
- The subtitle style is sent whole (`subtitle_style` with all four parts), as Android does. Parts
  never chosen stay "", the server's default.

## Checks

- `swift test --package-path ArcKit`: 113 tests, 1 skipped, 0 failures. ArcKit is unchanged.
- Every `L()` key used exists and none is repeated (script).
- I checked the server's rules for `subtitle_style` (prefs.go): every value sent is one it accepts.
- Not run: the macOS build and walks (the owner declined for now). Not compiled here (Linux).
- Not tried on an Apple TV, iPhone or iPad.

## Logging

No new logging. Each saved preference is already logged at info with its key only ("preference
changed: subtitle_style"), and a refused one at warning.
