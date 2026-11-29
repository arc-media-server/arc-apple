# README: iPhone pictures, and real episode stills

The README's iPhone and iPad section has pictures for the first time: Home, The Last of Us, Blade
Runner 2049 and the Movies library, from the iPhone walk-through in the simulator with real TMDB
artwork. [Pictures](2026-11-29-iphone-readme-pictures/).

## What changed

- **Real episode stills:** the stand-in Arc (`UITests/StandIn/serve.py`) gave every episode its
  show's background, so episode lists showed one picture again and again (the Apple TV README's
  Severance episodes too). It now looks up each episode's own still on TMDB, using the season and
  episode numbers in the recorded season lists, and falls back to the show's background only when
  TMDB has none.
- **A second film:** the iPhone walk-through also opens Blade Runner 2049 from the Movies grid
  (`m13c-film-page-second`), so the README's iPhone film isn't Interstellar, the Apple TV's.
- **README:** a row of four iPhone pictures under "iPhone and iPad", with the TMDB credit, saying
  they come from the simulator.

## Decisions

- **Different titles from the Apple TV pictures** (owner, 29 November): The Last of Us and Blade
  Runner 2049, where the Apple TV shows Interstellar and Severance. Android's phone pictures use
  Oppenheimer and Stranger Things, so no two sets repeat.
- **No player picture** (owner, 29 November): not needed; the simulator plays the stand-in's test
  clip.
- The Apple TV README pictures are not retaken here; the next retake picks up the real stills.

## Checks

- `[build]` run 46264189964: the iPhone walk-through passed (1 test, 0 failures, iPhone 17 Pro,
  iOS 26.2), and I looked at the pictures. The Apple TV walk-through failed on an
  `XCTAssertTrue` it already failed on main's last run (46205244540), so not from this change.
- The stand-in's episode stills, run locally with the TMDB key: Breaking Bad's first two episodes
  answered with their own (different) stills.
- **Not tried:** no real iPhone or iPad; these are simulator pictures.

## Logging

The stand-in writes one line to its own log when TMDB has no still for an episode (no key or
address). The app is unchanged.
