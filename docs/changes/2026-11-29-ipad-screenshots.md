# iPad simulator screenshots

The Screenshots workflow accepts `ipad` or a `[shots-ipad]` commit tag. It runs the existing ArcMobile walk in landscape, preferring an 11-inch iPad Pro on the newest available iOS runtime. It exports an iPad result summary and saves JPEGs with an `ipad-` prefix on the screenshot branch.

The walk uses the stand-in Arc. No real tablet was used. The workflow uses the existing result and diagnostic output.

The walk scrolls inside the iPad content area, works with sidebar navigation, and checks that Home and the show player action are visible before taking the README captures. The first simulator run moved into a window after a system gesture. The revised walk stayed full-screen.

The final Screenshots run passed on an iPad Pro 11-inch (M5), iPadOS 26.2. All 25 exported screenshots were visually reviewed. Home, the show and film pages, episode rows, download sheets, fixture playback, Watch Together and Settings were visible. Search, the standalone Watchlist and the empty Downloads view were reviewed in the preceding passing run. The final walk's Watchlist-labeled image showed the row on Home, and the library grid and offline playback remain simulator coverage gaps.

`swift test --package-path ArcKit` passed with 113 tests, one skipped and zero failures. No real tablet was used.

[Final simulator run](https://github.com/arc-media-server/arc-apple/actions/runs/46328926408) · [All final captures](https://github.com/arc-media-server/arc-apple/tree/ci-screenshots/runs/46328926408) · [ArcKit tests](https://github.com/arc-media-server/arc-apple/actions/runs/46327517030)
