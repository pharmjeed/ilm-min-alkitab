import XCTest

/// The walkthrough recorded for App Review (workflow «store-video»): launch, the four sections, a Name page and its
/// tabs, listening, saving (the sign-in sheet), then the account and its deletion. Runs only when STORE_VIDEO is set.
final class StoreVideoTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STORE_VIDEO"] != nil, "only for the App Review recording")
        continueAfterFailure = true
    }

    private func find(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).allElementsBoundByIndex.first { $0.isHittable }
            ?? app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Taps the first visible button containing `text`, scrolling down a little to reach it.
    @discardableResult
    private func tap(_ app: XCUIApplication, _ text: String, scrolls: Int = 6, wait: UInt32 = 2) -> Bool {
        for _ in 0...scrolls {
            let b = find(app, text)
            if b.exists && b.isHittable { b.tap(); sleep(wait); return true }
            app.swipeUp(velocity: .slow)
        }
        return false
    }

    private func back(_ app: XCUIApplication, _ times: Int = 1) {
        for _ in 0..<times {
            let b = app.navigationBars.buttons.element(boundBy: 0)
            if b.exists && b.isHittable { b.tap(); sleep(2) }
        }
    }

    private func browse(_ app: XCUIApplication, _ n: Int = 2) {
        for _ in 0..<n { app.swipeUp(velocity: .slow); sleep(1) }
        for _ in 0..<n { app.swipeDown(velocity: .fast) }
        sleep(1)
    }

    private func section(_ app: XCUIApplication, _ key: String, load: UInt32) {
        let card = app.descendants(matching: .any)["home.\(key)"]
        if !card.waitForExistence(timeout: 5) { app.swipeUp(velocity: .slow) }
        guard card.waitForExistence(timeout: 10) else { return }
        card.tap(); sleep(load)
        browse(app)
        back(app)
        sleep(1)
    }

    func testWalkthrough() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "YES", "-route", "home"]
        app.launch()
        sleep(4)

        // the four sections
        section(app, "names", load: 4)
        section(app, "sunan", load: 5)
        section(app, "qawl", load: 12)
        section(app, "shaytan", load: 12)

        // a Name page (opened from its link), its tabs, listening, saving
        app.terminate()
        let page = XCUIApplication()
        page.launchArguments = ["-onboarded", "YES", "-route", "name20"]
        page.launch()
        sleep(5)
        browse(page, 1)
        for _ in 0..<2 { page.swipeUp(velocity: .slow) }
        for tab in ["ماذا يعلّمني", "متى أدعو به", "الآيات"] { tap(page, tab, scrolls: 2, wait: 3) }
        for _ in 0..<4 { page.swipeDown(velocity: .fast) }
        sleep(1)
        if tap(page, "استمع", scrolls: 1, wait: 8) { _ = tap(page, "إيقاف", scrolls: 0, wait: 1) }
        // saving asks for the optional account: the sign-in sheet (Apple / Google), then close it
        if tap(page, "احفظ", scrolls: 1, wait: 4) { page.swipeDown(velocity: .fast); sleep(2) }

        // «More»: the account row while signed out
        let more = page.tabBars.buttons["المزيد"]
        if more.waitForExistence(timeout: 5) { more.tap(); sleep(2) }
        browse(page, 2)
        page.terminate()

        // signed in (Sign in with Apple), then deleting the account inside the app
        let signed = XCUIApplication()
        signed.launchArguments = ["-onboarded", "YES", "-route", "more", "-ciDemoAccount"]
        signed.launch()
        sleep(4)
        tap(signed, "حذف الحساب", scrolls: 10, wait: 3)
        let confirm = signed.buttons["احذف حسابي نهائيًا"]
        if confirm.waitForExistence(timeout: 5) { confirm.tap(); sleep(4) }
        // signed out again: the sign-in row is back
        for _ in 0..<2 { signed.swipeDown(velocity: .slow) }
        sleep(3)
    }
}
