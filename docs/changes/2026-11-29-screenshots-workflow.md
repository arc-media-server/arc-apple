# A quicker workflow just for screenshots

## What changed

- New **Screenshots** workflow (`.github/workflows/screenshots.yml`). It only walks the apps in the
  simulator against the stand-in Arc and keeps the screenshots, in the same places as Build's
  walk (the "screenshots" artifact and the `ci-screenshots` branch, `runs/<run id>/`).
  - It skips ArcKit's tests, the two device builds and the two simulator app packages that Build
    also does: each platform is built once (for its simulator walk) instead of three times.
  - It can walk one app alone: Run workflow offers both, apple-tv or iphone; a commit message
    with `[shots]` walks both, `[shots-tv]` the Apple TV's, `[shots-iphone]` the iPhone's.
- Build and Screenshots share three scripts in `.github/scripts/` (choosing a simulator and
  walking, exporting the screenshots, and copying them to `ci-screenshots`), so the two can't
  drift apart. Build's behaviour is unchanged.
- README and CLAUDE.md say when to use which.

## Why

The owner asked for a workflow just for screenshots, so a run doesn't take so long when
screenshots are all that's needed.

## Decisions

- **Build stays as it is** (it's still the one for checking that both apps build for devices and
  for the simulator apps to try in VibeView); Screenshots is the quick one beside it.
- **A walk still needs its app built** for the simulator (`xcodebuild test` does that); that part
  can't be skipped.

## Checks

- Both workflows parse as YAML; the three scripts pass `bash -n`.
- Not run yet: the first run on GitHub will show the time saved. The owner asked not to start
  macOS runs for now.

## Logging

Not applicable (CI only).
