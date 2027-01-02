import XCTest

/// No authentication values, production URLs, stored screenshots or test-only application code.
/// Run on the isolated pilot Simulator with scripts/test_ai_apple.sh.
final class IumrahAIPilotUITests: XCTestCase {
    private let supports = ["Поддержка", "Care", "Yordam", "Ёрдам", "الدعم", "Destek", "Bantuan"]

    @MainActor
    private func node(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    private func first(_ app: XCUIApplication, prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    @MainActor
    private func awaitVisible(_ target: XCUIElement, timeout: TimeInterval = 15) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if target.exists && target.isHittable { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        return false
    }

    @MainActor
    private func launch(_ language: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-iumrah.language", language]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 25))
        return app
    }

    @MainActor
    private func openChat(_ app: XCUIApplication, expectedTab: String? = nil) {
        let bar = app.tabBars.firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 25), "Pilgrim tab bar missing")
        let support = bar.buttons.matching(NSPredicate(format:"label IN %@", (expectedTab.map { [$0] } ?? supports) as NSArray)).firstMatch
        XCTAssertTrue(support.waitForExistence(timeout: 15), "Missing translated support tab")
        if !support.isSelected { support.tap() }
        XCTAssertTrue(awaitVisible(node(app, "iumrah.ai.team")), "Team must be accessible without pairing")
        XCTAssertFalse(node(app, "iumrah.ai.open").exists, "No intermediary AI entry card")
        XCTAssertTrue(app.navigationBars["iumrah AI"].waitForExistence(timeout: 15))
    }

    @MainActor
    private func back(_ app: XCUIApplication) {
        let button = app.navigationBars.firstMatch.buttons.element(boundBy: 0)
        XCTAssertTrue(awaitVisible(button), "Missing navigation back button")
        button.tap()
    }

    @MainActor
    func testSupportRoundTrip() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["IUMRAH_AI_TEST_SCOPE"] == "disposable" else {
            throw XCTSkip("Use scripts/test_ai_apple.sh on a new Simulator.")
        }
        // Decline only the pilot's notification request, on our disposable device.
        let monitor = addUIInterruptionMonitor(withDescription: "Pilot notifications") { alert in
            let body = alert.staticTexts.allElementsBoundByIndex.map { $0.label.lowercased() }.joined(separator:" ")
            guard body.contains("notif") || body.contains("уведомлен") else { return false }
            for label in ["Don’t Allow", "Don't Allow", "Не разрешать"] {
                let deny = alert.buttons[label]
                if deny.exists { deny.tap(); return true }
            }
            return false
        }
        defer { removeUIInterruptionMonitor(monitor) }
        let app = launch("ru")
        let pilgrim = node(app, "family.entry.pilgrim")
        XCTAssertTrue(pilgrim.waitForExistence(timeout: 25), "Expected a clean Family introduction")
        if !pilgrim.isHittable { app.swipeUp() }
        XCTAssertTrue(awaitVisible(pilgrim))
        pilgrim.tap()
        let close = app.buttons["Закрыть"].firstMatch
        XCTAssertTrue(awaitVisible(close), "Expected the real Smart introduction")
        close.tap()
        checkUnpaired(app, tab: "Поддержка")
        app.terminate()
        // The pilgrim introduction must not repeat. Arabic also exercises RTL layout.
        for (language, tab) in [("en", "Care"), ("ar", "الدعم")] {
            let next = launch(language)
            checkUnpaired(next, tab: tab)
            next.terminate()
        }
    }

    @MainActor
    private func checkUnpaired(_ app: XCUIApplication, tab: String) {
        openChat(app, expectedTab: tab)
        XCTAssertTrue(node(app, "iumrah.ai.code").waitForExistence(timeout: 12))
        let help = node(app, "iumrah.ai.pair.help")
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        XCTAssertFalse(help.label.isEmpty)
        let pair = node(app, "iumrah.ai.pair")
        XCTAssertTrue(pair.waitForExistence(timeout: 10))
        XCTAssertFalse(pair.isEnabled, "Empty pairing code must never be accepted")
        checkSaveSetting(app, enabled: false)
        let guide = node(app, "iumrah.ai.companion.guide")
        for _ in 0..<4 where !guide.isHittable { app.swipeUp() }
        XCTAssertTrue(awaitVisible(guide), "Offline guide missing")
        XCTAssertGreaterThanOrEqual(guide.frame.height, 44)
        guide.tap()
        let preparation = node(app, "iumrah.ai.guide.prepare")
        XCTAssertTrue(awaitVisible(preparation))
        XCTAssertGreaterThanOrEqual(preparation.frame.height, 44)
        preparation.tap()
        let edition = node(app, "iumrah.ai.guide.edition")
        for _ in 0..<6 where !edition.isHittable { app.swipeUp() }
        XCTAssertTrue(awaitVisible(edition))
        XCTAssertFalse(edition.label.isEmpty)
        back(app)
        XCTAssertTrue(preparation.waitForExistence(timeout: 10))
        back(app)
        XCTAssertTrue(node(app, "iumrah.ai.code").waitForExistence(timeout: 10))
        XCTAssertFalse(node(app, "iumrah.ai.message").exists)
        node(app, "iumrah.ai.team").tap()
        XCTAssertTrue(node(app, "iumrah.care.team.hero").waitForExistence(timeout: 10))
        back(app)
        XCTAssertTrue(awaitVisible(node(app, "iumrah.ai.team")))
        XCTAssertTrue(node(app, "iumrah.ai.code").waitForExistence(timeout: 10))
    }

    @MainActor
    private func checkSaveSetting(_ app: XCUIApplication, enabled: Bool) {
        let toggle = app.switches.matching(identifier: "iumrah.ai.history.save").firstMatch
        if !toggle.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(toggle.waitForExistence(timeout: 7), "Missing local-history consent switch")
        XCTAssertTrue((toggle.value as? String) == (enabled ? "1" : "0"),
                      enabled ? "Enable local history manually before testing" : "History must default to off")
    }

    @MainActor
    private func openHistory(_ app: XCUIApplication) -> XCUIElementQuery {
        let history = node(app, "iumrah.ai.history")
        if !history.exists { node(app, "iumrah.ai.options").tap() }
        XCTAssertTrue(awaitVisible(history))
        history.tap()
        XCTAssertTrue(awaitVisible(node(app, "iumrah.ai.history.done")))
        XCTAssertTrue(node(app, "iumrah.ai.history.new").waitForExistence(timeout: 10))
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "iumrah.ai.history.item."))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        return rows
    }

    @MainActor
    private func checkEmpty(_ app: XCUIApplication) {
        let editor = node(app, "iumrah.ai.message")
        XCTAssertTrue(awaitVisible(editor), "Pair this pilot installation manually before testing")
        node(app, "iumrah.ai.options").tap()
        let create = node(app, "iumrah.ai.new")
        XCTAssertTrue(create.waitForExistence(timeout: 8))
        XCTAssertFalse(create.isEnabled, "Use an empty dialogue without a draft")
        // Tap outside the menu, clear of the transcript's actions.
        app.tabBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).tap()
        XCTAssertTrue(awaitVisible(node(app, "iumrah.ai.options")))
        XCTAssertTrue((editor.value as? String ?? "").isEmpty)
        XCTAssertTrue(node(app, "iumrah.ai.catalogue.Madinah").waitForExistence(timeout: 10))
        for prefix in ["iumrah.ai.catalogResult.", "iumrahAI.hotel.", "iumrah.ai.answer.", "iumrah.ai.partial."] {
            XCTAssertFalse(first(app, prefix: prefix).exists)
        }
    }

    @MainActor
    @discardableResult
    private func preparePaired(_ app: XCUIApplication, isolated: Bool = false) -> String {
        openChat(app)
        checkEmpty(app)
        let rows = openHistory(app)
        if isolated { XCTAssertEqual(rows.count, 1, "Use a dedicated pilot with exactly one empty chat") }
        let firstID = rows.firstMatch.identifier
        if isolated {
            XCTAssertNotNil(UUID(uuidString: String(firstID.dropFirst("iumrah.ai.history.item.".count))))
        }
        checkSaveSetting(app, enabled: true)
        node(app, "iumrah.ai.history.done").tap()
        XCTAssertTrue(awaitVisible(node(app, "iumrah.ai.message")))
        return firstID
    }

    // A random marker belongs only to the test runner's tmp directory. The host
    // starts capture after the empty-chat preflight and stops before app exit.
    @MainActor
    private func videoBoundary(_ marker: String, waitFor reply: String) throws {
        let env = ProcessInfo.processInfo.environment
        guard env["IUMRAH_AI_TEST_SCOPE"] == "paired-conversation",
              let key = env["IUMRAH_AI_VIDEO"], UUID(uuidString: key) != nil else { return }
        let file = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("tmp").appendingPathComponent(key)
        try Data().write(to: file.appendingPathExtension(marker), options: .atomic)
        let deadline = Date().addingTimeInterval(25)
        while !FileManager.default.fileExists(atPath: file.appendingPathExtension(reply).path) {
            if Date() > deadline { XCTFail("Local recording handshake failed"); return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    @MainActor
    private func checkDraft(_ app: XCUIApplication, draft: String) {
        let editor = node(app, "iumrah.ai.message")
        XCTAssertTrue(awaitVisible(editor))
        XCTAssertTrue(editor.value as? String == draft, "Expected the original multiline draft")
    }

    @MainActor
    func testConversationAndRestart() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["IUMRAH_AI_TEST_SCOPE"] == "paired-conversation" else {
            throw XCTSkip("Use --conversation on a dedicated, paired pilot Simulator")
        }
        let app = launch("en")
        let original = preparePaired(app, isolated: true)
        // A guest can inspect the trip editor without model credentials.
        // Opening and dismissing it must leave the empty chat unmodified.
        let plan = node(app, "iumrah.ai.plan.open")
        for _ in 0..<3 where !plan.isHittable { app.swipeDown() }
        for _ in 0..<3 where !plan.isHittable { app.swipeUp() }
        XCTAssertTrue(awaitVisible(plan))
        XCTAssertGreaterThanOrEqual(plan.frame.height, 44)
        plan.tap()
        XCTAssertTrue(awaitVisible(node(app, "iumrah.ai.plan.origin")))
        let submit = node(app, "iumrah.ai.plan.submit")
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertFalse(submit.isEnabled, "Never infer dates for a new trip")
        let cancel = node(app, "iumrah.ai.plan.cancel")
        XCTAssertTrue(awaitVisible(cancel))
        cancel.tap()
        checkEmpty(app)
        // Companion is separate from pairing and from saved conversation history.
        // No automatic trip consent and no change of the user's current preferences.
        let companion = node(app, "iumrah.ai.companion")
        XCTAssertTrue(awaitVisible(companion))
        companion.tap()
        XCTAssertTrue(awaitVisible(node(app, "iumrah.ai.companion.settings")))
        let done = node(app, "iumrah.ai.companion.done")
        XCTAssertTrue(awaitVisible(done))
        done.tap()
        // Opening the surface must not activate the microphone or start a request.
        let voice = node(app, "iumrah.ai.voice.open")
        XCTAssertTrue(awaitVisible(voice))
        voice.tap()
        XCTAssertTrue(awaitVisible(node(app, "iumrah.ai.voice.test")))
        XCTAssertTrue(node(app, "iumrah.ai.voice.start").exists)
        XCTAssertFalse(node(app, "iumrah.ai.voice.pause").exists)
        let back = node(app, "iumrah.ai.voice.close")
        back.tap()
        XCTAssertTrue(awaitVisible(voice))
        try videoBoundary("ready", waitFor: "active")
        let editor = node(app, "iumrah.ai.message")
        let initialHeight = editor.frame.height
        let draft = "Hotel visit\nMadinah " + String(Int.random(in: 10000...99999))
        editor.tap()
        editor.typeText(draft)
        checkDraft(app, draft: draft)
        let deadline = Date().addingTimeInterval(5)
        while editor.frame.height <= initialHeight && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertGreaterThan(editor.frame.height, initialHeight, "Return must add a second visible line")
        node(app, "iumrah.ai.options").tap()
        let create = node(app, "iumrah.ai.new")
        XCTAssertTrue(awaitVisible(create))
        XCTAssertTrue(create.isEnabled)
        create.tap()
        checkEmpty(app)
        let rows = openHistory(app)
        XCTAssertEqual(rows.count, 2, "Expected exactly one new conversation")
        let originalRow = node(app, original)
        XCTAssertTrue(awaitVisible(originalRow))
        XCTAssertFalse(originalRow.isSelected)
        XCTAssertTrue(rows.allElementsBoundByIndex.contains { $0.identifier != original && $0.isSelected })
        originalRow.tap()
        checkDraft(app, draft: draft)
        companion.tap()
        XCTAssertTrue(awaitVisible(done))
        done.tap()
        checkDraft(app, draft: draft)
        let menu = node(app, "iumrah.ai.catalogue")
        XCTAssertTrue(awaitVisible(menu))
        XCTAssertTrue(menu.isEnabled)
        menu.tap()
        let voiceMenu = node(app, "iumrah.ai.voice.menu")
        XCTAssertTrue(awaitVisible(voiceMenu))
        voiceMenu.tap()
        XCTAssertTrue(awaitVisible(back))
        back.tap()
        checkDraft(app, draft: draft)
        menu.tap()
        let madinah = node(app, "iumrah.ai.search.Madinah")
        XCTAssertTrue(awaitVisible(madinah))
        madinah.tap()
        let resultID = completedCatalogue(app)
        checkDraft(app, draft: draft)
        try checkHotelAndRestart(app, resultID: resultID, draft: draft, historyID: original)
    }

    @MainActor
    private func revealHotel(_ app: XCUIApplication, id: String) -> XCUIElement {
        let card = node(app, "iumrahAI.hotel." + id)
        for _ in 0..<5 {
            if card.exists && card.isHittable { return card }
            // Scroll toward the start of the answer without tapping any menu actions.
            app.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(awaitVisible(card, timeout: 5), "Hotel card missing")
        return card
    }

    @MainActor
    func testCatalogHotelAndRestart() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["IUMRAH_AI_TEST_SCOPE"] == "paired-catalog" else {
            throw XCTSkip("Use --catalog with a previously paired pilot Simulator")
        }
        let app = launch("en")
        preparePaired(app)
        let city = node(app, "iumrah.ai.catalogue.Madinah")
        if !city.isHittable { app.swipeUp() }
        XCTAssertTrue(awaitVisible(city))
        XCTAssertTrue(city.isEnabled)
        city.tap()
        try checkHotelAndRestart(app, resultID: completedCatalogue(app))
    }

    @MainActor
    private func completedCatalogue(_ app: XCUIApplication) -> String {
        // The catalogue heading receives this ID only after a successful terminal event.
        let prefix = "iumrah.ai.catalogResult.Madinah."
        let completed = first(app, prefix: prefix)
        XCTAssertTrue(completed.waitForExistence(timeout: 45), "No new completed Madinah catalogue search")
        let resultID = completed.identifier
        XCTAssertNotNil(UUID(uuidString: String(resultID.dropFirst(prefix.count))))
        XCTAssertFalse(node(app, "iumrah.ai.catalogue.Madinah").exists)
        XCTAssertFalse(first(app, prefix: "iumrah.ai.answer.").exists)
        XCTAssertFalse(node(app, "iumrah.ai.stop").exists)
        return resultID
    }

    @MainActor
    func testLiveAnswerHotelAndRestart() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["IUMRAH_AI_TEST_SCOPE"] == "paired-live" else {
            throw XCTSkip("Requires explicit approval and a previously paired pilot Simulator")
        }
        let app = launch("en")
        preparePaired(app)
        let composer = node(app, "iumrah.ai.message")
        let send = node(app,"iumrah.ai.send")
        XCTAssertTrue(awaitVisible(node(app, "iumrah.ai.voice.open")))
        XCTAssertFalse(send.exists, "The empty composer must offer voice")
        let prompts = [
            "Check the iumrah hotel catalogue in Madinah. Show me the hotel card and give a one-sentence summary.",
            "I am planning my stay in Madinah. Which property is in your catalogue? Please show its card and name."
        ]
        composer.tap()
        composer.typeText(prompts.randomElement()!)
        XCTAssertTrue(awaitVisible(send))
        XCTAssertTrue(send.isEnabled)
        send.tap()
        let reply = first(app, prefix: "iumrah.ai.answer.")
        XCTAssertTrue(reply.waitForExistence(timeout: 75), "No completed model response was rendered")
        let replyID = reply.identifier
        let lines = reply.descendants(matching: .staticText).allElementsBoundByIndex.map { $0.label }
        let body = (lines + [reply.label]).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertFalse(body.isEmpty, "No readable reply body after Markdown layout")
        XCTAssertFalse(node(app,"iumrah.ai.stop").exists)
        try checkHotelAndRestart(app, resultID: replyID)
    }

    @MainActor
    private func checkHotelAndRestart(_ app: XCUIApplication, resultID: String,
                                      draft: String? = nil, historyID: String? = nil) throws {
        let hotel = "pilot-noor"
        let card = revealHotel(app, id: hotel)
        XCTAssertTrue(card.label.contains("Noor"), "Unexpected property in the seeded catalogue")
        card.tap()
        XCTAssertTrue(node(app, "iumrah.ai.detail." + hotel).waitForExistence(timeout: 30),
                      "A loading title alone is not a resolved catalog item")
        back(app)
        XCTAssertTrue(node(app, "iumrah.ai.message").waitForExistence(timeout: 10))
        XCTAssertTrue(node(app, resultID).waitForExistence(timeout: 10))
        if let draft { checkDraft(app, draft: draft) }
        try videoBoundary("stop", waitFor: "closed")
        app.terminate()
        let resumed = launch("en")
        openChat(resumed)
        XCTAssertTrue(node(resumed, resultID).waitForExistence(timeout: 12), "Original completed result missing after restart")
        XCTAssertFalse(node(resumed, "iumrah.ai.stop").exists)
        _ = revealHotel(resumed, id: hotel)
        if let draft { checkDraft(resumed, draft: draft) }
        if let historyID {
            let rows = openHistory(resumed)
            XCTAssertEqual(rows.count, 2)
            XCTAssertTrue(node(resumed, historyID).isSelected)
            // The other chat is empty. Resume the just-reopened conversation
            // from the welcome screen and verify both the result and draft.
            let blank = try XCTUnwrap(rows.allElementsBoundByIndex.first { $0.identifier != historyID })
            XCTAssertTrue(awaitVisible(blank))
            blank.tap()
            checkEmpty(resumed)
            let prior = node(resumed, "iumrah.ai.start.prior")
            for _ in 0..<3 where !prior.isHittable { resumed.swipeUp() }
            XCTAssertTrue(awaitVisible(prior))
            prior.tap()
            XCTAssertTrue(node(resumed, resultID).waitForExistence(timeout: 12))
            if let draft { checkDraft(resumed, draft: draft) }
        }
        resumed.terminate()
    }
}
