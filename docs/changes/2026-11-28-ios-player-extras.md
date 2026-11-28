# Pre-roll videos, theme music and timeline thumbnails on iPhone and iPad

The next item on the iPhone and iPad list (arc-apple#2). The Apple TV app already had all three;
the iPhone and iPad app now shares that code instead of having its own copies.

## What changed

- **Pre-roll videos:**
  - The videos chosen in Arc's Settings (Pre-roll) now play before a film on iPhone and iPad, as
    they do on the Apple TV and the web.
  - A **Skip** button at the bottom right moves to the next video or the film. The close button at
    the top left leaves the player.
  - The rules are the same as the Apple TV's, because both use the same code:
    - films only, from the start;
    - never when resuming or in Watch Together;
    - a video that fails is passed over;
    - a list that fails or takes more than 3 seconds is skipped, so the film starts.
  - The Apple TV's pre-roll logic moved out of its screen into `PrerollQueue`
    (`ArcTV/Player/PrerollQueue.swift`), which both apps' screens use. The Apple TV screen looks
    and behaves as before.
- **Theme music:**
  - A film's or show's theme tune plays quietly under its title page on iPhone and iPad, when the
    profile's Theme Music setting is on (already in the app's Settings). It is the Apple TV's
    `ThemeMusic`, shared.
  - It plays once per visit, fades in, and fades out when the player opens or the page closes.
- **Timeline thumbnails:**
  - Dragging the player's timeline shows the picture at that point above the marker, with the
    chapter's name, when Arc has made thumbnails for the file.
  - The thumbnail is 168 points wide on iPhone and 240 on iPad.
  - It is the Apple TV's `TrickplayThumb`, moved to its own file
    (`ArcTV/Player/TrickplayThumb.swift`) with a size to choose.

## Decisions

- **Theme music follows the silent switch and doesn't stop other audio.**
  - iOS treats sound under a page as background sound, so the theme tune:
    - is quiet with the ring/silent switch on;
    - plays alongside music from another app instead of stopping it.
  - The player still plays sound with the switch on, as a video app should.
  - Plex for iOS plays theme music too. Playing it over the switch would surprise people who browse
    with their phone on silent.
  - The alternative: play it like the film's sound, ignoring the switch and pausing other apps.
- **Pre-rolls have Skip and a close button, but no other controls.** This matches the Apple TV and
  the web. Pre-rolls are short, and Skip is the only thing people need.

## Checks

- `swift test --package-path ArcKit`: 97 tests, 1 skipped, 0 failures.
- Run 46175904983:
  - both apps built;
  - the iPhone walk passed with all 22 screenshots;
  - the Apple TV walk took the same screenshots as before (its player included) and stopped at
    its Search keyboard step, as it did before this change.
- In the iPhone walk, the player's first screenshot (3 seconds after Play) shows its controls over
  a black picture; the film is playing a second later. The player now asks for pre-rolls before the
  film starts, which takes a moment, as on the Apple TV. The stand-in has none, so the film follows.
- The stand-in Arc in the walk-through has no pre-roll videos, and the simulator walk can't hold a
  drag on the timeline while it takes a screenshot. So neither the pre-roll screen nor the
  thumbnail is in the screenshots, and theme music can't be heard in them.
- Not tried on a real iPhone or iPad; that's needed for:
  - a film with pre-rolls set in Arc's Settings: the videos play, then Skip and close;
  - theme music on a title page, with the silent switch on and off;
  - dragging the timeline on a file with thumbnails.

## Logging

- Pre-rolls log what the Apple TV's did, from the shared code:
  - info: how many videos are playing;
  - a warning when the list didn't load in time, or a video or its link failed (the error type
    only, never the link);
  - debug: moving on from a video.
- Theme music logs at debug when a tune won't play. Thumbnails log at debug when a file has none
  yet or they can't be read, as before.
