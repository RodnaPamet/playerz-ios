import XCTest

/// The shell, driven as a finger would (playerz-ios#56): the floating bar's
/// items are there and switch, a launch opens on the tab it names, the round
/// «Създай» opens its sheet, the bell opens «Известия», and the gear on
/// «Профил» opens «Настройки».
///
/// ── Against a real server, signed in ──
///
/// Nothing here is a fixture: the app signs in through its DEBUG launch
/// variables (`DebugLaunch.swift`) against the server named by
/// `PLAYERZ_UITEST_SERVER`, which is a LOCAL one with password sign-in
/// (README.md beside this file). Without that variable every test SKIPS:
/// a runner with no server would only ever photograph the sign-in screen.
///
/// ── One sign-in per run ──
///
/// The server allows 10 password sign-ins per address in 15 minutes, and a
/// launch with `PLAYERZ_EMAIL`/`PLAYERZ_PASSWORD` signs in again every time.
/// So only the run's first launch carries them; the session it stores in the
/// simulator's Keychain is what every later launch opens on.
///
/// ── Read-only ──
///
/// The tests open screens and sheets and look at them. Nothing is booked,
/// sent or saved, and nothing should be added that is: the demo database is
/// shared with whoever else is looking at screens on it.
///
/// The controls are found by their accessibility identifiers (`tab.play`,
/// `tab.create`, `header.notifications`, `header.settings`,
/// `notifications.filter.all`), so a count on the bell or a translation does
/// not move them; the screens they open are found by their Bulgarian titles.
/// Those are Bulgarian because every launch sets `PLAYERZ_LANGUAGE=bg`
/// (DebugLaunch): the app's texts follow only its own saved choice, which an
/// English pick in «Профил» or a screenshot session may have left on the
/// simulator, and `-AppleLanguages` on the launch line does not reach them.
@MainActor
final class ShellTests: XCTestCase {

    /// The local server's root, e.g. `http://localhost:3400` (no `/api/v1`).
    /// `TEST_RUNNER_PLAYERZ_UITEST_SERVER` on the xcodebuild line arrives
    /// here without its prefix.
    private static let env = ProcessInfo.processInfo.environment
    private static var server: String? { env["PLAYERZ_UITEST_SERVER"].flatMap { $0.isEmpty ? nil : $0 } }
    private static var email: String { env["PLAYERZ_UITEST_EMAIL"] ?? "player@playerz.bg" }
    private static var password: String? { env["PLAYERZ_UITEST_PASSWORD"].flatMap { $0.isEmpty ? nil : $0 } }

    /// Whether a launch in this run has signed in already (see above).
    private static var signedIn = false

    /// The tabs by `DebugLaunch.Tab`'s names, as the bar's identifiers carry them.
    private static let tabs = ["play", "games", "bookings", "profile"]

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard Self.server != nil else {
            throw XCTSkip("PLAYERZ_UITEST_SERVER is not set: these tests need a local server (ShellTests/README.md).")
        }
        guard Self.password != nil else {
            throw XCTSkip("PLAYERZ_UITEST_PASSWORD is not set: the demo account's password (ShellTests/README.md).")
        }
        // A permission prompt (location on «Начало») would sit over the bar.
        addUIInterruptionMonitor(withDescription: "permission prompt") { alert in
            for title in ["Don’t Allow", "Don't Allow", "Не разрешавай", "Не позволявай"] where alert.buttons[title].exists {
                alert.buttons[title].tap()
                return true
            }
            return false
        }
    }

    // MARK: - The bar

    func testTheBarHasEveryItem() {
        let app = launch()
        for id in ["tab.play", "tab.create", "tab.bookings", "tab.profile"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 10), "\(id) is not on the bar")
        }
        XCTAssertTrue(app.buttons["tab.games"].waitForExistence(timeout: 10),
                      "«Открий» is not on the bar: is open play on (MODULE_OPEN_PLAY=1) on this server?")
        assertSelected("play", in: app)
    }

    func testTheBarSwitchesTabs() {
        let app = launch()
        // Away from «Начало» and back to it, through every tab.
        for tab in Self.tabs.dropFirst() + ["play"] {
            let button = app.buttons["tab.\(tab)"]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "tab.\(tab) is not on the bar")
            button.tap()
            assertSelected(tab, in: app)
        }
    }

    /// `PLAYERZ_TAB` opens the shell on that tab: what every screenshot
    /// session leans on.
    func testALaunchOpensOnTheTabItNames() {
        for tab in Self.tabs {
            let app = launch(["PLAYERZ_TAB": tab])
            assertSelected(tab, in: app)
            app.terminate()
        }
    }

    // MARK: - What the bar and the header open

    func testTheRoundButtonOpensCreate() {
        let app = launch()
        let create = app.buttons["tab.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()
        XCTAssertTrue(app.staticTexts["Създай"].waitForExistence(timeout: 10), "the «Създай» sheet did not open")
        XCTAssertTrue(element(app, labelStartingWith: "Резервирай място").waitForExistence(timeout: 5),
                      "«Създай» has no «Резервирай място»")
    }

    func testTheBellOpensNotifications() {
        let app = launch()
        let bell = app.buttons["header.notifications"].firstMatch
        XCTAssertTrue(bell.waitForExistence(timeout: 10), "no bell in «Начало»'s header")
        bell.tap()
        XCTAssertTrue(app.staticTexts["Известия"].waitForExistence(timeout: 10), "«Известия» did not open")
        // By identifier: «Начало» under the cover has a «Всички» chip of its own.
        let all = app.buttons["notifications.filter.all"]
        XCTAssertTrue(all.waitForExistence(timeout: 10), "«Известия» has no «Всички» chip")
        XCTAssertTrue(all.label.hasPrefix("Всички"), "«Известия»'s first chip reads «\(all.label)», not «Всички»")
    }

    func testTheGearOpensSettings() {
        let app = launch(["PLAYERZ_TAB": "profile"])
        assertSelected("profile", in: app)
        let gear = app.buttons["header.settings"].firstMatch
        XCTAssertTrue(gear.waitForExistence(timeout: 10), "no gear in «Профил»'s header")
        gear.tap()
        // The gear's own label is «Настройки» too, but it is a button; the
        // pushed screen's title is text.
        XCTAssertTrue(app.staticTexts["Настройки"].waitForExistence(timeout: 10), "«Настройки» did not open")
    }

    // MARK: - Helpers

    /// The app, in Bulgarian, signed in, with its bar on screen.
    private func launch(_ extra: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        // The app's own texts in Bulgarian, whatever was chosen on this
        // simulator before; the launch arguments only set what iOS draws
        // inside the app (a share sheet, a picker).
        app.launchEnvironment["PLAYERZ_LANGUAGE"] = "bg"
        app.launchArguments += ["-AppleLanguages", "(bg)", "-AppleLocale", "bg_BG"]
        app.launchEnvironment["PLAYERZ_SERVER_URL"] = Self.server
        // iOS's notifications prompt would cover the first signed-in launch.
        app.launchEnvironment["PLAYERZ_NO_PUSH_PROMPT"] = "1"
        if !Self.signedIn {
            app.launchEnvironment["PLAYERZ_EMAIL"] = Self.email
            app.launchEnvironment["PLAYERZ_PASSWORD"] = Self.password
        }
        app.launchEnvironment.merge(extra) { _, new in new }
        app.launch()
        XCTAssertTrue(app.buttons["tab.play"].waitForExistence(timeout: 30),
                      "no tab bar: did \(Self.email) sign in at \(Self.server ?? "")?")
        Self.signedIn = true
        return app
    }

    private func assertSelected(_ tab: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let selected = NSPredicate(format: "isSelected == true")
        let button = app.buttons["tab.\(tab)"]
        let found = XCTNSPredicateExpectation(predicate: selected, object: button)
        XCTAssertEqual(XCTWaiter().wait(for: [found], timeout: 10), .completed,
                       "tab.\(tab) is not the selected tab", file: file, line: line)
        for other in Self.tabs where other != tab {
            let item = app.buttons["tab.\(other)"]
            if item.exists {
                XCTAssertFalse(item.isSelected, "tab.\(other) is selected with tab.\(tab)", file: file, line: line)
            }
        }
    }

    /// A row whose label starts with `prefix`: a row reads its title and its
    /// subtitle as one label.
    private func element(_ app: XCUIApplication, labelStartingWith prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }
}
