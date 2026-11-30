import XCTest

@MainActor
final class WalkThrough: XCTestCase {
    func testWalkThrough() {
        continueAfterFailure = true
        let app = XCUIApplication()
        let remote = XCUIRemote.shared
        func press(_ button: XCUIRemote.Button) {
            remote.press(button)
            Thread.sleep(forTimeInterval: 0.5)
        }
        func focus(_ label: String) -> Bool {
            app.buttons.matching(NSPredicate(format: "label == %@ AND hasFocus == true", label)).firstMatch.exists
        }
        func shot(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }

        app.launchArguments = ["-server", ProcessInfo.processInfo.environment["ARC_STANDIN_URL"] ?? "http://127.0.0.1:8080"]
        app.launch()
        guard app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Jordan'")).firstMatch.waitForExistence(timeout: 35) else {
            XCTFail("Profile picker did not load")
            return
        }
        press(.select)
        guard app.staticTexts["Continue Watching"].waitForExistence(timeout: 20) else {
            XCTFail("Home did not load")
            return
        }
        Thread.sleep(forTimeInterval: 4)
        press(.down)
        Thread.sleep(forTimeInterval: 2)
        shot("home-watch-together")

        press(.menu)
        for _ in 0..<8 where !focus("Movies") { press(.down) }
        guard focus("Movies") else {
            XCTFail("Movies did not have focus in the sidebar")
            return
        }
        press(.select)
        guard app.buttons["Recommended"].firstMatch.waitForExistence(timeout: 10) else {
            XCTFail("Movies did not load")
            return
        }
        Thread.sleep(forTimeInterval: 4)
        shot("movies-recommended")
        for _ in 0..<7 where !["Recommended", "Browse", "Collections"].contains(where: focus) { press(.up) }
        for _ in 0..<4 where !focus("Browse") && !focus("Collections") { press(.right) }
        if focus("Collections") { press(.left) }
        guard focus("Browse") else {
            shot("movies-focus")
            XCTFail("Browse did not have focus")
            return
        }
        press(.select)
        Thread.sleep(forTimeInterval: 4)
        press(.down)
        Thread.sleep(forTimeInterval: 2)
        shot("movies-browse")

        for _ in 0..<7 where !focus("Browse") && !focus("Collections") { press(.up) }
        for _ in 0..<3 where !focus("Collections") { press(.right) }
        guard focus("Collections") else {
            XCTFail("Collections did not have focus")
            return
        }
        press(.select)
        Thread.sleep(forTimeInterval: 4)
        press(.down)
        Thread.sleep(forTimeInterval: 2)
        shot("movies-collections-grid")
        // The collection tiles put their captions outside the focused buttons. The grid
        // in this fixture has two tiles, with Dune to the right of Christopher Nolan.
        press(.right)
        press(.select)
        Thread.sleep(forTimeInterval: 4)
        shot("collection-right")
        press(.menu)
        press(.left)
        press(.select)
        Thread.sleep(forTimeInterval: 4)
        shot("collection-left")
    }
}
