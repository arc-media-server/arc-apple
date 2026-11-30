import UIKit
import XCTest

/// Walks the iPhone and iPad app in the simulator against the stand-in Arc (UITests/StandIn/serve.py) and
/// keeps a screenshot of each screen, so changes can be looked at without a device. The workflow
/// exports the screenshots from the test results. Nothing here checks playback on a real device.
@MainActor
final class MobileWalkThrough: XCTestCase {
    private var server: String { ProcessInfo.processInfo.environment["ARC_STANDIN_URL"] ?? "http://127.0.0.1:8080" }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var browsingOrientation: UIDeviceOrientation { isPad ? .landscapeLeft : .portrait }

    func testWalkThrough() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = browsingOrientation
        // A first launch with no server saved: the address screen.
        let app = XCUIApplication()
        app.launchArguments = ["-server", ""]
        app.launch()
        pause(3)
        shot("m01-server")

        // The stand-in's address, as if typed: the sign-in code, approved on the third check.
        app.terminate()
        app.launchArguments = ["-server", server]
        app.launch()
        pause(3)
        shot("m02-sign-in-code")
        pause(9)
        if isPad { _ = app.buttons["Jordan"].waitForExistence(timeout: 20) }
        shot("m03-profiles")

        // The first profile (no PIN), then Home with its pictures loaded.
        // Tapped again if the first tap came too early to count (the rest of the walk needs Home).
        tap(app.buttons["Jordan"])
        for _ in 0..<2 where !tab(app, "Home").waitForExistence(timeout: 5) {
            if app.buttons["Jordan"].exists { press(app.buttons["Jordan"]) }
        }
        pause(4)
        if isPad { XCTAssertTrue(app.staticTexts["Continue Watching"].waitForExistence(timeout: 10)) }
        shot("m04-home")
        scroll(app, up: true)
        pause(2)
        shot("m05-home-scrolled")
        scroll(app, up: false)
        scroll(app, up: false)
        pause(1)

        // A title's actions, from touching and holding a film's card on the Watchlist row (a
        // Continue Watching card would play if the simulator took the hold for a tap).
        let card = app.buttons["Arrival"].firstMatch
        if reveal(card, in: app) {
            if isPad {
                card.press(forDuration: 1.5)
            } else {
                card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.5)
            }
            pause(2)
            shot("m06-card-menu")
            closeMenu(app, item: "Add to Playlist…")
            pause(1)
            // Taken for a tap: the film's page opened instead.
            if app.buttons["details.play"].exists { back(app) }
        }

        // A show's page from the Watchlist row: its seasons and episodes, then its cast.
        let show = app.buttons["The Last of Us"].firstMatch
        if reveal(show, in: app) {
            press(show)
            pause(4)
            if isPad { XCTAssertTrue(app.buttons["details.play"].waitForExistence(timeout: 10)) }
            shot("m07-show-page")
            // The show's Download screen: its seasons with the unwatched episodes chosen.
            let downloadShow = app.buttons["details.download_show"]
            if downloadShow.waitForExistence(timeout: 3) {
                press(downloadShow)
                pause(3)
                shot("m07a-download-show")
                let cancel = app.navigationBars.buttons["Cancel"]
                if cancel.exists { press(cancel) }
                pause(1)
            }
            scroll(app, up: true)
            pause(2)
            shot("m08-show-episodes")
            scroll(app, up: true)
            pause(2)
            shot("m09-show-foot")
            back(app)
        } else if isPad {
            XCTFail("Could not reach The Last of Us from Home")
        }

        // A film's page, then play it: the player turns the iPhone sideways. The stand-in's clip is
        // short, so the player may close by itself at its end.
        if isPad {
            // Go back to the Watchlist row before looking for the film. The show page may
            // have returned Home below the row where the show's card was first tapped.
            for _ in 0..<2 { scroll(app, up: false) }
        }
        let film = app.buttons["Interstellar"].firstMatch
        if reveal(film, in: app) {
            press(film)
            pause(4)
            shot("m10-film-page")
            // Its trailers and extras, under the cast; one plays in its own player, then closes.
            scroll(app, up: true)
            pause(2)
            shot("m10a-film-extras")
            let trailer = app.buttons["details.extra"].firstMatch
            if trailer.waitForExistence(timeout: 3) {
                press(trailer)
                pause(4)
                shot("m10b-extra-player")
                let closeExtra = app.buttons["simple-player.close"]
                if !closeExtra.isHittable { app.tap(); pause(1) }
                if closeExtra.exists { press(closeExtra) }
                pause(2)
                XCUIDevice.shared.orientation = browsingOrientation
                pause(1)
            }
            scroll(app, up: false)
            scroll(app, up: false)
            pause(1)
            // Download beside Play opens the Download screen; its Download starts it, and the
            // stand-in's clip downloads in a moment.
            let download = app.buttons["details.download"]
            if download.waitForExistence(timeout: 3) {
                press(download)
                pause(2)
                shot("m10c-film-download-sheet")
                // Its Quality: Original, or a smaller copy with about how big it'll be. The walk
                // keeps Original (the stand-in has only its one clip).
                let quality = app.buttons["download-sheet.quality"]
                if quality.waitForExistence(timeout: 2) {
                    press(quality)
                    pause(1)
                    shot("m10c1-download-quality")
                    let original = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Original'")).firstMatch
                    if original.exists { press(original) }
                    pause(1)
                }
                let start = app.buttons["download-sheet.start"]
                if start.waitForExistence(timeout: 3) { press(start) }
                pause(2)
                shot("m10d-film-downloading")
            }
            let play = app.buttons["details.play"]
            if play.waitForExistence(timeout: 3) {
                press(play)
                pause(3)
                shot("m11-player")
                app.tap()
                pause(1)
                shot("m11a-player-controls")
                // The stand-in's clip is a few seconds long: a film closes the player at its end.
                pause(14)
                let close = app.buttons["player.close"]
                if close.exists {
                    app.tap()
                    pause(1)
                    if close.exists { press(close) }
                }
                pause(2)
                XCUIDevice.shared.orientation = browsingOrientation
                pause(1)
            }
            back(app)
        }

        // Libraries: its button opens the menu of libraries; the first one opens on Recommended,
        // then Browse shows its grid, and its Sort menu.
        if !isPad {
            tap(tab(app, "Libraries"))
            pause(2)
            shot("m12-libraries")
        }
        if isPad && !tab(app, "Movies").isHittable {
            tap(app.buttons["ToggleSideBar"].firstMatch)
        }
        let firstLibrary = isPad ? tab(app, "Movies") : app.buttons["libraries.menu.0"]
        if firstLibrary.waitForExistence(timeout: 4) {
            press(firstLibrary)
            pause(4)
            shot("m13-library-recommended")
            scroll(app, up: true)
            pause(2)
            shot("m13a-library-recommended-rows")
            scroll(app, up: false)
            pause(1)
            tap(app.buttons["Browse"])
            pause(4)
            shot("m13b-library")
            let sort = app.buttons["library.sort"]
            if sort.exists {
                tap(sort)
                pause(1)
                shot("m14-library-sort")
                closeMenu(app, item: "Reverse Order")
                pause(1)
            }
            // A second film's page, from the grid: the README's iPhone picture, a different
            // film from the Apple TV's (Interstellar).
            let second = app.buttons["Blade Runner 2049"].firstMatch
            if second.waitForExistence(timeout: 3) && second.isHittable {
                press(second)
                pause(4)
                shot("m13c-film-page-second")
                back(app)
                pause(1)
            }
        }

        // The Watchlist, a tab of its own.
        tap(tab(app, "Watchlist"))
        pause(3)
        shot("m14a-watchlist")

        // Downloads, a tab of its own once the server allows them: the film downloaded above,
        // then played from the device.
        let downloadsTab = tab(app, "Downloads")
        if downloadsTab.waitForExistence(timeout: 3) {
            tap(downloadsTab)
            pause(3)
            shot("m20-downloads")
            let row = app.buttons["downloads.row"].firstMatch
            if row.waitForExistence(timeout: 3) {
                press(row)
                pause(4)
                shot("m20a-offline-player")
                let closePlayer = app.buttons["simple-player.close"]
                if !closePlayer.isHittable { app.tap(); pause(1) }
                if closePlayer.exists { press(closePlayer) }
                pause(2)
                XCUIDevice.shared.orientation = browsingOrientation
                pause(1)
            }
        }

        // Watch Together (the stand-in has a room this profile hosts and one Jo invited it to):
        // Home's row under Continue Watching, the host's lobby (Leave closes it), then inviting
        // from a film's menu.
        tap(tab(app, "Home"))
        pause(3)
        if isPad {
            for _ in 0..<2 { scroll(app, up: false) }
        }
        let room = app.buttons["together.room"].firstMatch
        for _ in 0..<3 where !(room.exists && room.isHittable) { scroll(app, up: true); pause(1) }
        if room.exists {
            shot("m18-home-watch-together")
            press(room)
            pause(5)
            shot("m19-lobby-host")
            let leave = app.buttons["Leave"]
            if leave.waitForExistence(timeout: 3) { press(leave) } else { tap(app.buttons["player.close"]) }
            pause(3)
            XCUIDevice.shared.orientation = browsingOrientation
            pause(1)
        }
        scroll(app, up: false)
        scroll(app, up: false)
        pause(1)
        let invitee = app.buttons["Arrival"].firstMatch
        if reveal(invitee, in: app) {
            if isPad {
                invitee.press(forDuration: 1.5)
            } else {
                invitee.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.5)
            }
            pause(2)
            let together = app.buttons["Watch Together…"]
            if together.waitForExistence(timeout: 2) {
                press(together)
                pause(3)
                shot("m20-invite")
                let cancel = app.navigationBars.buttons["Cancel"]
                if cancel.exists { press(cancel) }
                pause(1)
            } else {
                closeMenu(app, item: "Add to Playlist…")
            }
            if app.buttons["details.play"].exists { back(app) }
        }

        // Settings, from the profile picture in the bar.
        tap(tab(app, "Home"))
        pause(2)
        let settings = app.buttons["settings.open"]
        if settings.waitForExistence(timeout: 3) {
            tap(settings)
            pause(3)
            shot("m16-settings")
            // Further down: the subtitle style, then Send logs, as on the Apple TV.
            scroll(app, up: true)
            pause(1)
            shot("m16b-settings-subtitles")
            let sendLogs = app.buttons["send-device-logs"]
            for _ in 0..<4 where !(sendLogs.exists && sendLogs.isHittable) { scroll(app, up: true); pause(1) }
            shot("m16a-settings-send-logs")
            tap(app.buttons["settings.done"])
            pause(1)
        }

        // The iPhone normally browses in portrait. The iPad is already in landscape.
        if !isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            pause(2)
            shot("m17-home-landscape")
            XCUIDevice.shared.orientation = browsingOrientation
            pause(2)
        }

        // Search, last: its field takes the tab bar's place.
        tap(tab(app, "Search"))
        pause(2)
        let field = app.searchFields.firstMatch
        if field.waitForExistence(timeout: 3) {
            press(field)
            field.typeText("dune")
            pause(4)
            shot("m15-search")
        }

    }

    /// The iPad sidebar and floating tab bar expose buttons outside a conventional tab bar.
    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        guard isPad else { return app.tabBars.buttons[name] }
        let buttons = app.buttons.matching(NSPredicate(format: "label == %@", name))
        return buttons.allElementsBoundByIndex.first(where: \.isHittable) ?? buttons.firstMatch
    }

    /// Keep gestures below the iPad's window controls and outside the sidebar.
    private func scroll(_ app: XCUIApplication, up: Bool) {
        guard isPad else {
            if up { app.swipeUp() } else { app.swipeDown() }
            return
        }
        let upper = app.coordinate(withNormalizedOffset: CGVector(dx: 0.68, dy: 0.32))
        let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.68, dy: 0.79))
        (up ? lower : upper).press(forDuration: 0.05, thenDragTo: up ? upper : lower)
    }

    /// Find a Home card even when its row starts below the viewport.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard isPad else { return element.waitForExistence(timeout: 4) }
        for _ in 0..<3 where !(element.exists && element.isHittable) {
            scroll(app, up: true)
            pause(1)
        }
        return element.exists && element.isHittable
    }

    /// Closes an open menu with a tap on the dimmed screen beside it (the menus open on the left,
    /// under what was held), checking it went: a tap on one of its items would choose it.
    private func closeMenu(_ app: XCUIApplication, item: String) {
        let spots: [CGVector] = isPad
            ? [CGVector(dx: 0.92, dy: 0.34), CGVector(dx: 0.76, dy: 0.78)]
            : [CGVector(dx: 0.9, dy: 0.86), CGVector(dx: 0.9, dy: 0.3), CGVector(dx: 0.1, dy: 0.95)]
        for spot in spots {
            guard app.buttons[item].exists else { break }
            app.coordinate(withNormalizedOffset: spot).tap()
            pause(1.5)
        }
    }

    /// The bar's back button, as a swipe from the edge would.
    private func back(_ app: XCUIApplication) {
        if isPad {
            // The sidebar toggle can also be in the navigation query on iPad.
            let buttons = app.navigationBars.buttons.allElementsBoundByIndex
            let back = buttons.first { button in
                button.isHittable && (button.label == "Back" || button.label == "Home")
            } ?? buttons.first { button in
                button.isHittable && button.identifier != "ToggleSideBar" && button.label != "Toggle sidebar"
            }
            if let back { press(back) }
        } else {
            let button = app.navigationBars.buttons.element(boundBy: 0)
            if button.exists && button.isHittable { button.tap() }
        }
        pause(2)
    }

    private func tap(_ element: XCUIElement) {
        if element.waitForExistence(timeout: 4) { press(element) }
    }

    /// Taps where the element is on screen. iOS can call a card with a touch-and-hold menu not
    /// hittable, which would end the walk; a tap at its place works as a finger's does.
    private func press(_ element: XCUIElement) {
        if isPad {
            if element.exists && element.isHittable { element.tap() }
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
