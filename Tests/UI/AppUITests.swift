import XCTest

/// The app used as a person uses it, on a simulator: taps, scrolls, the home screen, a real notification.
/// Every test ends by checking that the app is still running — a crash fails the test.
final class AppUITests: XCTestCase {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
    }

    func launch(_ args: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // `-route home`: no opening animation and no automatic content check while testing
        app.launchArguments = ["-onboarded", "YES", "-route", "home"] + args
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "التطبيق لم يفتح")
        return app
    }

    func assertAlive(_ app: XCUIApplication, _ step: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(app.state, .runningForeground, "التطبيق توقف بعد: \(step)", file: file, line: line)
    }

    func scroll(_ app: XCUIApplication, _ times: Int = 4) {
        for _ in 0..<times { app.swipeUp(velocity: .fast) }
        for _ in 0..<times { app.swipeDown(velocity: .fast) }
    }

    /// Back to the section list of the home tab.
    func backHome(_ app: XCUIApplication) {
        for _ in 0..<6 {
            let back = app.navigationBars.buttons.element(boundBy: 0)
            guard back.exists, back.isHittable else { break }
            back.tap()
        }
    }

    /// The four sections and their first pages (a fresh launch for each), then the three tabs.
    func testEverySectionAndTab() {
        for key in ["names", "sunan", "qawl", "shaytan"] {
            let app = launch()
            let card = app.descendants(matching: .any)["home.\(key)"]
            if !card.waitForExistence(timeout: 15) { for _ in 0..<2 { app.swipeUp() } }
            XCTAssertTrue(card.waitForExistence(timeout: 15), "بطاقة القسم \(key) غير ظاهرة في الرئيسية")
            card.tap()
            sleep(5)   // the downloaded sections load their index
            assertAlive(app, "فتح القسم \(key)")
            scroll(app)
            assertAlive(app, "التمرير في القسم \(key)")
            // the first link of the section page
            let link = app.buttons.element(boundBy: 2)
            if link.exists && link.isHittable {
                link.tap()
                sleep(3)
                assertAlive(app, "فتح أول رابط في القسم \(key)")
                scroll(app, 3)
                assertAlive(app, "التمرير في صفحة داخل القسم \(key)")
            }
            backHome(app)
            assertAlive(app, "الرجوع من القسم \(key)")
            app.terminate()
        }
        let app = launch()
        for tab in ["محفوظاتي", "المزيد", "الرئيسية"] {
            // iPad on iOS 18+ shows the tabs as a bar at the top, not in a tab bar at the bottom
            let inBar = app.tabBars.buttons[tab]
            let b = inBar.waitForExistence(timeout: 5) ? inBar : app.buttons[tab].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 10), "التبويب \(tab) غير ظاهر")
            b.tap()
            sleep(2)
            scroll(app, 3)
            assertAlive(app, "التبويب \(tab)")
        }
    }

    /// The pages of the CI routes that used to crash or are heaviest: open each, scroll it to the end and back.
    func testHeavyPages() {
        for route in ["name20", "name1", "allnames", "sstate", "sitem", "sday", "sdeeds", "qstate", "qsaylong", "qall",
                      "shaxis", "shitemh", "shnames"] {
            let app = XCUIApplication()
            app.launchArguments = ["-onboarded", "YES", "-route", route]
            app.launch()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "التطبيق لم يفتح على \(route)")
            sleep(route.hasPrefix("q") || route.hasPrefix("sh") ? 12 : 4)
            assertAlive(app, "فتح الصفحة \(route)")
            for _ in 0..<12 { app.swipeUp(velocity: .fast) }
            assertAlive(app, "التمرير إلى آخر الصفحة \(route)")
            for _ in 0..<6 { app.swipeDown(velocity: .fast) }
            assertAlive(app, "الرجوع إلى أول الصفحة \(route)")
            app.terminate()
        }
    }

    /// The freeze of 2026-12-11 on «العزيز الحميد»: the tabs pinned at the top while scrolling the verse cards, then
    /// nothing moved. The owner's path, step by step; after each step the page must still answer (a hung app fails
    /// the tap itself: XCTest waits for the app to become idle and gives up).
    func testNamePagePinnedTabsStayResponsive() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "YES", "-route", "name134"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        sleep(4)
        func answers(_ step: String) {
            assertAlive(app, step)
            let verses = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "الآيات")).firstMatch
            XCTAssertTrue(verses.waitForExistence(timeout: 10), "الصفحة لا تستجيب بعد: \(step)")
        }
        // slowly down until the tabs are pinned, then further through the cards
        for i in 0..<8 { app.swipeUp(velocity: .slow); if i % 2 == 1 { answers("التمرير \(i)") } }
        // the tabs while pinned
        // (the bar is on the page and, once scrolled past, again over it: tap the one on screen)
        for label in ["ماذا يعلّمني", "متى أستحضره", "في السنة", "الآيات"] {
            let all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label))
            _ = all.firstMatch.waitForExistence(timeout: 5)
            let b = all.allElementsBoundByIndex.first { $0.isHittable }
            XCTAssertNotNil(b, "تبويب \(label) غير ظاهر على الشاشة")
            b?.tap(); sleep(1); answers("الضغط على تبويب \(label)")
            if label != "الآيات" { for _ in 0..<2 { app.swipeUp(velocity: .slow) } }
        }
        // the card's buttons
        for _ in 0..<4 { app.swipeUp(velocity: .slow) }
        for label in ["نسخ الآية", "احفظ"] {
            let b = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
            if b.waitForExistence(timeout: 5) && b.isHittable { b.tap(); sleep(1); answers("زر \(label)") }
        }
        let share = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "مشاركة")).firstMatch
        if share.waitForExistence(timeout: 5) && share.isHittable {
            share.tap(); sleep(3)
            app.swipeDown(velocity: .fast); sleep(2)   // close the share sheet
            answers("زر المشاركة")
        }
        // the situation chip and back
        let chip = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "›")).firstMatch
        if chip.waitForExistence(timeout: 5) && chip.isHittable {
            chip.tap(); sleep(3); assertAlive(app, "فتح الموقف")
            app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(2)
            answers("الرجوع من الموقف")
        }
        // fast up and down many times with the tabs pinned
        for _ in 0..<3 { scroll(app, 4) }
        answers("التمرير السريع")
    }

    /// Rotating the device on the heaviest pages (iPad and iPhone).
    func testRotation() {
        let app = launch()
        let card = app.descendants(matching: .any)["home.names"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        sleep(3)
        for o in [UIDeviceOrientation.landscapeLeft, .portrait, .landscapeRight, .portrait] {
            XCUIDevice.shared.orientation = o
            sleep(2)
            assertAlive(app, "تدوير الجهاز")
        }
    }

    /// Going to the home screen and coming back.
    func testBackgroundAndReturn() {
        let app = launch()
        XCUIDevice.shared.press(.home)
        sleep(3)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        sleep(2)
        assertAlive(app, "الخروج إلى الشاشة الرئيسية والعودة")
    }

    /// The crash of 2026-12-06..10: tapping a notification closed the app. A real notification, a real tap.
    func testTappingANotification() {
        let app = launch(["-ciNotifyNow", "YES"])
        // the system asks for permission: allow
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "السماح", "سماح"])).firstMatch
        if allow.waitForExistence(timeout: 15) { allow.tap() }
        XCUIDevice.shared.press(.home)
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "فحص الضغط على الإشعار")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 40), "الإشعار لم يظهر")
        banner.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "التطبيق لم يفتح من الإشعار")
        sleep(6)
        assertAlive(app, "الضغط على الإشعار")
    }
}
