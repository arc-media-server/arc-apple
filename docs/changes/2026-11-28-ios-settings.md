# One Settings model for both apps, and Send logs on iPhone and iPad

An item on the iPhone and iPad list (arc-apple#2), now that Send logs (#36) is merged.

## What changed

- **One shared Settings model.** The Apple TV's and the iPhone's Settings each had their own copy
  of the code that loads the profile's preferences and saves each change. It now lives once in
  `SettingsModel` (`ArcTV/Models/SettingsModel.swift`), which both screens use:
  - a change shows at once and is sent on its own;
  - if Arc refuses it, the switch goes back and "not saved" shows;
  - Show Missing Episodes saves one change at a time.

  Each screen still lays Settings out its own platform's way.
- **Send logs on iPhone and iPad.** Settings has Detailed logging and Send logs, as on the Apple
  TV, with the same note under them and the same messages ("Sending…", "Logs sent.", "Update
  your Arc server to send logs.").
  - The logic is the Apple TV's, moved into the shared model.
  - The iPhone app keeps its recent events when it goes to the background, as the Apple TV does,
    so they're there to send later.
- **The Apple TV's Settings** looks and behaves as before.

## Decisions

- **Send logs sits above About**, in the same place as on the Apple TV, with its note as the
  section's footer, as iOS's Settings puts explanations.
- **Nothing new to configure.** The preferences are the profile's own (they follow it to every
  app), and Detailed logging turns itself off after two hours, as on the Apple TV.

## Checks

- `swift test --package-path ArcKit`: 98 tests, 1 skipped, 0 failures.
- The macOS build: run 46184024962 failed to compile the iPhone app. The two lines that load
  Settings had gone into the Add to Playlist sheet instead, which then lost its own loading. That
  is fixed; the build hasn't been run again yet (the owner is running it once tonight's branches
  are in). The walk scrolls Settings down to Send logs (m16a-settings-send-logs).
- Sending logs to a real Arc from an iPhone hasn't been tried; the stand-in Arc has no log
  endpoint.

## Logging

- Unchanged:
  - info: a preference changed (its name, never its value);
  - a warning: a preference that wasn't saved (the error type).
- Send logs sends the app's recent events, which Send logs (#36) already keeps free of tokens,
  addresses and titles.
