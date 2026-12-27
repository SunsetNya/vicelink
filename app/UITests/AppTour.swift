import XCTest

/// Uses the real app in the simulator and saves a picture of every screen.
final class AppTour: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = true }

    private func photo(_ n: String) {
        let f = XCUIScreen.main.screenshot()
        // The simulator can write to the Mac's disk, so every picture survives even if the run is cut short.
        try? f.pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/vicelink-shots/\(n).png"))
        let a = XCTAttachment(screenshot: f)
        a.name = n
        a.lifetime = .keepAlways
        add(a)
    }

    @MainActor private func launch(_ arguments: [String], _ language: String = "en") {
        app = XCUIApplication()
        app.launchArguments = ["-clean"] + arguments + ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_US" : "es_ES"]
        app.launch()
    }

    /// Scrolling down a list shrinks the tab bar to a single tab; scrolling up a little brings it back.
    @MainActor private func tab(_ n: String) {
        for _ in 0..<4 where !app.tabBars.buttons[n].firstMatch.exists { app.swipeDown(); sleep(1) }
        app.tabBars.buttons[n].firstMatch.tap()
        sleep(2)
    }

    @MainActor func testWelcome() {
        launch([])
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 40))
        for i in 1...4 { sleep(2); photo("welcome-\(i)"); app.buttons["Continue"].firstMatch.tap() }
        sleep(2)
        photo("welcome-5")
        app.buttons.matching(identifier: "Start").allElementsBoundByIndex.first { $0.isHittable }?.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor func testScreens() {
        launch(["-skipWelcome"])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 40))
        sleep(4)
        photo("today-1")
        app.swipeUp(); sleep(1); photo("today-2")
        app.swipeUp(); sleep(1); photo("today-3")
        tab("Goals"); photo("goals-1")
        app.scrollViews.firstMatch.swipeUp(); sleep(1); photo("goals-2")
        let t = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Sneakthief'")).firstMatch
        for _ in 0..<8 where !t.isHittable { app.swipeUp() }
        if t.isHittable { t.tap(); sleep(3); photo("trophy-1"); app.swipeUp(); sleep(1); photo("trophy-2") }
        tab("Mysteries"); sleep(3); photo("mysteries-1")
        app.swipeUp(); sleep(3); photo("mysteries-2")
        let c = app.scrollViews.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS 'community'")).firstMatch
        if c.exists, c.isHittable { c.tap(); sleep(5); photo("case-1"); app.swipeUp(); sleep(1); photo("case-2") }
        tab("Today")
        app.swipeDown(); app.swipeDown()
        if app.buttons["Start"].firstMatch.waitForExistence(timeout: 5) { app.buttons["Start"].firstMatch.tap(); sleep(5); photo("companion"); XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); photo("companion-landscape"); XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor private func button(_ prefix: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch }

    /// The map works like the game's: reticle, index, destination and 3D view.
    @MainActor func testMap() {
        launch(["-skipWelcome"])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 40))
        tab("Map"); sleep(8); photo("map-1-far")
        let m = app.otherElements["Map of Leonida"].firstMatch
        XCTAssertTrue(m.waitForExistence(timeout: 10))
        m.pinch(withScale: 7, velocity: 5); sleep(5); photo("map-2-close")
        button("I'm here").tap(); sleep(1)
        button("Collectibles").tap(); sleep(2); photo("map-3-index")
        button("Cocaine flamingos").tap(); sleep(5); photo("map-4-snapped")
        XCTAssertTrue(button("Next on the list").exists, "the reticle has to snap to the place the index leads to")
        button("Set destination").tap(); sleep(3)
        button("Next on the list").tap(); sleep(4); photo("map-5-route")
        button("3D view").tap(); sleep(6); photo("map-6-3d")
        button("2D view").tap(); sleep(2)
        button("Display").tap(); sleep(2); photo("map-7-display")
        button("Day").tap(); sleep(1); button("Display").tap(); sleep(4); photo("map-8-day")
        button("Your goals").tap(); sleep(2); photo("map-9-goals")
        button("Your goals").tap(); sleep(1)
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(4); photo("map-landscape")
        button("Vehicles").tap(); sleep(2); photo("map-landscape-index")
        XCUIDevice.shared.orientation = .portrait
    }

    /// The celebration of a trophy just earned, in portrait and landscape.
    @MainActor func testCelebration() {
        for (n, o) in [("celebration", UIDeviceOrientation.portrait), ("celebration-landscape", .landscapeLeft)] {
            XCUIDevice.shared.orientation = o
            launch(["-skipWelcome", "-open", "celebration"])
            let t = app.staticTexts["Little Boxes"].firstMatch
            XCTAssertTrue(t.waitForExistence(timeout: 40))
            // Measured before the picture: the celebration leaves on its own after a few seconds.
            XCTAssertTrue(app.windows.firstMatch.frame.contains(t.frame), "the name runs off the screen")
            photo(n)
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// People in a hurry tap twice: the celebration is already leaving and must not close the app.
    @MainActor func testDoubleTappingTheCelebration() {
        launch(["-skipWelcome", "-open", "celebration"])
        XCTAssertTrue(app.staticTexts["Little Boxes"].firstMatch.waitForExistence(timeout: 40))
        app.windows.firstMatch.tap(withNumberOfTaps: 4, numberOfTouches: 1)
        sleep(3); photo("celebration-tapped")
        XCTAssertEqual(app.state, .runningForeground, "the app closed when the celebration was tapped")
    }

    /// The trophy arrives while its guide is being followed.
    @MainActor func testTrophyWhileGuideIsOpen() {
        launch(["-skipWelcome", "-open", "today", "-earn", "ten-pin", "30"])
        XCTAssertTrue(button("Next").waitForExistence(timeout: 40))
        button("Next").tap(); sleep(1); button("Next").tap(); sleep(2); photo("guide-step")
        for _ in 0..<8 where button("Next").exists { button("Next").tap() }
        XCTAssertTrue(app.staticTexts["earned-trophy"].waitForExistence(timeout: 60), "the celebration has to show on top of the guide")
        for i in 1...3 { photo("guide-trophy-\(i)") }
        XCTAssertEqual(app.state, .runningForeground, "the app closed when the trophy arrived")
        // The guide ends on its own: there is nothing left to do in it.
        XCTAssertTrue(app.staticTexts["No goal"].waitForExistence(timeout: 60), "the guide of an earned trophy has to end")
        photo("guide-after"); button("Close").tap()
        sleep(4); photo("guide-closed")
        XCTAssertEqual(app.state, .runningForeground, "the app closed when the guide was finished")
    }

    /// Using the map up close for a while, with a finger cutting the glide short again and again.
    @MainActor func testDragging() {
        launch(["-skipWelcome"])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 40))
        // The bell opens nothing on its own: Apple's language sheet only shows up when its button is pressed.
        button("News").tap(); sleep(6); photo("news")
        XCTAssertTrue(app.navigationBars["News"].exists)
        tab("Map"); sleep(6)
        let m = app.otherElements["Map of Leonida"].firstMatch
        XCTAssertTrue(m.waitForExistence(timeout: 10))
        m.pinch(withScale: 9, velocity: 6); sleep(2); photo("dragging-1")
        let c = m.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.45))
        for i in 0..<16 {
            let a = Double(i) * 2.4, d = CGVector(dx: cos(a) * 130, dy: sin(a) * 130)
            c.press(forDuration: 0.02, thenDragTo: c.withOffset(d), withVelocity: .fast, thenHoldForDuration: 0)
            if i % 5 == 4 { m.pinch(withScale: i % 2 == 0 ? 1.6 : 0.7, velocity: i % 2 == 0 ? 3 : -3) }
        }
        sleep(2); photo("dragging-2")
        XCTAssertEqual(app.state, .runningForeground, "the map closed the app")
    }

    @MainActor func testPlanAndSearch() {
        launch(["-skipWelcome"])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 40))
        sleep(3)
        let h = app.buttons["30 min"].firstMatch
        for _ in 0..<4 where !h.isHittable { app.swipeUp() }
        if h.isHittable { h.tap(); sleep(8); photo("plan"); if app.buttons["View route"].firstMatch.exists { app.buttons["View route"].firstMatch.tap(); sleep(9); photo("route") } }
        app.tabBars.buttons["Search"].firstMatch.tap()
        sleep(2)
        photo("search-1")
        let b = app.searchFields.firstMatch
        if b.waitForExistence(timeout: 5) { b.tap(); b.typeText("secrets at 3 in the morning"); sleep(4); photo("search-2") }
    }

    /// The language and the console change everything on screen without losing the place.
    @MainActor func testSpanishAndXbox() {
        launch(["-skipWelcome", "-earn", "ten-pin", "600"], "es")
        XCTAssertTrue(button("Siguiente").waitForExistence(timeout: 40))
        photo("es-companion-1"); button("Siguiente").tap(); sleep(1); button("Siguiente").tap(); sleep(2); photo("es-companion-2")
        button("Cerrar").tap(); sleep(2); photo("es-today")
        tab("Mapa"); sleep(6); photo("es-map")
        tab("Metas"); photo("es-goals")
        tab("Hoy")
        app.swipeDown()
        button("Ajustes").tap(); sleep(2); photo("es-settings")
        button("Idioma").tap(); sleep(1); button("English").tap(); sleep(6); photo("settings-in-english")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "changing the language has to keep the screen")
        button("I play on").tap(); sleep(1); button("Xbox").tap(); sleep(5); photo("settings-xbox")
        XCTAssertFalse(button("Connect PlayStation").exists)
        app.terminate()
        launch(["-skipWelcome", "-console", "xbox", "-earn", "ten-pin", "600"])
        XCTAssertTrue(button("Next").waitForExistence(timeout: 40))
        button("Next").tap(); sleep(1); button("Next").tap(); sleep(2); photo("xbox-companion")
        button("Close").tap(); sleep(2); photo("xbox-today")
        tab("Goals"); photo("xbox-goals")
    }
}
