import XCTest

@MainActor
final class TapTagUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws { continueAfterFailure = false }

    private func launch(tag: String? = "success", reset: Bool = true, extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = reset ? ["-resetData", "YES"] : []
        if let tag { app.launchArguments += ["-simulateTag", tag] }
        app.launchArguments += extra
        app.launch()
    }

    private func type(_ text: String, into field: String) {
        app.textFields[field].tap()
        app.textFields[field].typeText(text)
    }

    private func next() { app.buttons["Next step"].tap() }

    /// Continues from the name step to a saved label. Each step is awaited, because the
    /// button moves while the keyboard slides away.
    private func finishSteps() {
        next()
        XCTAssertTrue(app.staticTexts["How strong is it?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        next()
        XCTAssertTrue(app.staticTexts["Add a logo"].waitForExistence(timeout: 5))
        next()
    }

    /// Goes through the wizard's name and strength steps, to its logo step.
    private func startLabel(_ name: String = "Hop Lantern") {
        app.buttons["New label"].tap()
        type(name, into: "Beer name")
        next()
        XCTAssertTrue(app.staticTexts["How strong is it?"].waitForExistence(timeout: 5))
        next()
        XCTAssertTrue(app.staticTexts["Add a logo"].waitForExistence(timeout: 5))
    }

    private func createLabel(_ name: String = "Hop Lantern") {
        startLabel(name)
        next()
        XCTAssertTrue(app.staticTexts["Label saved"].waitForExistence(timeout: 5))
    }

    private func stored(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'Stored label' AND label CONTAINS %@", name)).firstMatch
    }

    private var preview: Data {
        return app.images["Label preview"].screenshot().pngRepresentation
    }

    /// How much two screenshots differ, from 0 to 1, ignoring fine detail.
    private func difference(_ first: Data, _ second: Data) -> Double {
        func pixels(_ data: Data) -> [UInt8] {
            let width = 44, height = 66
            var pixels = [UInt8](repeating: 0, count: width * height)
            let context = CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            )!
            context.interpolationQuality = .high
            context.draw(UIImage(data: data)!.cgImage!, in: CGRect(x: 0, y: 0, width: width, height: height))
            context.flush()
            return pixels
        }
        let pairs = zip(pixels(first), pixels(second))
        return pairs.reduce(0) { $0 + abs(Double($1.0) - Double($1.1)) } / 255 / (44 * 66)
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func chooseLogo(_ button: String, from source: String) {
        app.buttons[button].tap()
        XCTAssertTrue(app.buttons[source].waitForExistence(timeout: 5))
        app.buttons[source].tap()
    }

    private func write() { app.buttons["Write to tag"].tap() }

    func testWizardSteps() {
        launch()
        XCTAssertTrue(app.staticTexts["No labels yet"].exists)
        attach("empty")
        app.buttons["New label"].tap()
        XCTAssertTrue(app.staticTexts["Step 1 of 3"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Next step"].isEnabled)
        type("Hop Lantern", into: "Beer name")
        attach("name")
        next()
        XCTAssertTrue(app.staticTexts["Step 2 of 3"].waitForExistence(timeout: 5))
        type("65", into: "IBU")
        type("120", into: "Alcohol %")
        XCTAssertTrue(app.staticTexts["Enter 0 to 99.9, with one decimal at most."].exists)
        XCTAssertFalse(app.buttons["Next step"].isEnabled)
        attach("invalid")
        type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "6,8", into: "Alcohol %")
        next()
        XCTAssertTrue(app.staticTexts["Step 3 of 3"].waitForExistence(timeout: 5))
        attach("logo")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.staticTexts["Step 2 of 3"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Alcohol %"].value as? String, "6,8")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.staticTexts["Step 1 of 3"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Beer name"].value as? String, "Hop Lantern")
        finishSteps()
        XCTAssertTrue(app.staticTexts["Label saved"].waitForExistence(timeout: 5))
        attach("ready")
        let plain = preview
        app.swipeUp()
        app.switches["Flip"].switches.firstMatch.tap()
        app.swipeDown()
        XCTAssertTrue(app.staticTexts["Flipped 180°"].waitForExistence(timeout: 2))
        XCTAssertEqual(preview, plain)
    }

    func testStoredLabels() {
        launch()
        createLabel("Hop Lantern")
        app.buttons["Done"].tap()
        createLabel("Dark Harbor")
        app.buttons["All labels"].tap()
        XCTAssertTrue(stored("Hop Lantern").waitForExistence(timeout: 5))

        launch(reset: false)
        XCTAssertGreaterThan(stored("Dark Harbor").frame.minY, stored("Hop Lantern").frame.minY)
        XCTAssertTrue(stored("Hop Lantern").label.contains("Not written yet"))
        XCTAssertFalse(app.buttons["Write to tag"].exists, "Writing starts from an open label")
        stored("Hop Lantern").tap()
        XCTAssertTrue(app.buttons["All labels"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["New label"].waitForNonExistence(timeout: 5))
        write()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Label written'")).firstMatch.waitForExistence(timeout: 20))
        app.buttons["All labels"].tap()
        XCTAssertTrue(stored("Hop Lantern").waitForExistence(timeout: 5))
        XCTAssertFalse(stored("Hop Lantern").label.contains("Not written yet"))
        XCTAssertGreaterThan(stored("Hop Lantern").frame.minY, stored("Dark Harbor").frame.minY)
        attach("home")
    }

    func testSearchAndScrollSteps() throws {
        launch()
        for name in ["Hop Lantern", "Dark Harbor", "Hop Garden", "Old Pier"] {
            createLabel(name)
            app.buttons["Done"].tap()
            XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
        }
        // Only the label in the center is open.
        func isOpen(_ name: String) -> Bool { stored(name).exists && stored(name).frame.height > 250 }
        func waitUntilOpen(_ name: String) {
            let opened = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { isOpen(name) } }, evaluatedWith: nil)
            wait(for: [opened], timeout: 5)
            attach(name)
        }
        waitUntilOpen("Old Pier")
        let center = stored("Old Pier").frame.minY
        func scroll(_ distance: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
                withVelocity: .slow, thenHoldForDuration: 0.3
            )
        }
        // It stops with a label in the center, not wherever the finger leaves it. A slow drag can
        // still turn into a flick that passes more than one.
        scroll(100)
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
        sleep(2)
        let open = ["Hop Garden", "Dark Harbor", "Hop Lantern"].filter(isOpen)
        XCTAssertEqual(open.count, 1)
        XCTAssertFalse(isOpen("Old Pier"))
        let name = try XCTUnwrap(open.first)
        // The first two sit a little higher or lower, to make room for the title.
        XCTAssertEqual(stored(name).frame.minY, center, accuracy: 20)
        attach("scrolled")
        stored(name).tap()
        XCTAssertTrue(app.buttons["Write to tag"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[name].exists)
        app.buttons["All labels"].tap()
        waitUntilOpen(name)

        app.buttons["Search"].tap()
        XCTAssertTrue(app.textFields["Search beers"].waitForExistence(timeout: 5))
        app.textFields["Search beers"].typeText("hop")
        XCTAssertTrue(stored("Dark Harbor").waitForNonExistence(timeout: 5))
        XCTAssertLessThan(stored("Hop Garden").frame.minY, stored("Hop Lantern").frame.minY)
        XCTAssertTrue(stored("Hop Garden").isHittable)
        XCTAssertTrue(stored("Hop Lantern").isHittable)
        attach("results")
        app.textFields["Search beers"].typeText("zz")
        XCTAssertTrue(app.staticTexts["No beer matches “hopzz”"].waitForExistence(timeout: 5))
        attach("no results")
        app.textFields["Search beers"].typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + " lan")
        XCTAssertTrue(stored("Hop Garden").waitForNonExistence(timeout: 5))
        app.buttons["Close search"].tap()
        waitUntilOpen("Hop Lantern")
        XCTAssertTrue(stored("Dark Harbor").isHittable)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))

        app.buttons["Search"].tap()
        app.textFields["Search beers"].typeText("pier")
        XCTAssertTrue(stored("Hop Lantern").waitForNonExistence(timeout: 5))
        stored("Old Pier").tap()
        XCTAssertTrue(app.buttons["Write to tag"].waitForExistence(timeout: 5))
    }

    func testBreweryAndStyle() {
        launch()
        app.buttons["New label"].tap()
        type("Hop Lantern\n", into: "Beer name")
        // Return goes on to the next field.
        app.textFields["Brewery"].typeText("North Pier Brewing\n")
        app.textFields["Style"].typeText("West Coast IPA")
        attach("fields")
        app.textFields["Style"].typeText("\n")
        XCTAssertTrue(app.staticTexts["How strong is it?"].waitForExistence(timeout: 5))
        type("65", into: "IBU")
        type("6,8", into: "Alcohol %")
        next()
        XCTAssertTrue(app.staticTexts["Add a logo"].waitForExistence(timeout: 5))
        next()
        XCTAssertTrue(app.staticTexts["Label saved"].waitForExistence(timeout: 5))
        attach("label")
        app.buttons["Done"].tap()

        // The next beer from the same brewery takes one tap.
        app.buttons["New label"].tap()
        type("Fog", into: "Beer name")
        app.textFields["Brewery"].tap()
        XCTAssertTrue(app.buttons["North Pier Brewing"].waitForExistence(timeout: 5))
        attach("suggestion")
        app.buttons["North Pier Brewing"].tap()
        XCTAssertEqual(app.textFields["Brewery"].value as? String, "North Pier Brewing")
        type("Stout", into: "Style")
        finishSteps()
        XCTAssertTrue(app.staticTexts["Label saved"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        launch(reset: false)
        XCTAssertTrue(stored("Fog").waitForExistence(timeout: 5))
        XCTAssertTrue(stored("Fog").label.contains("North Pier Brewing, Stout"))
        attach("home with styles")
        app.buttons["Search"].tap()
        app.textFields["Search beers"].typeText("ipa")
        XCTAssertTrue(stored("Fog").waitForNonExistence(timeout: 5))
        XCTAssertTrue(stored("Hop Lantern").isHittable)
        attach("found by style")
    }

    func testNegative() {
        launch()
        createLabel()
        let plain = preview
        app.swipeUp()
        app.switches["Negative"].switches.firstMatch.tap()
        app.swipeDown()
        let negative = preview
        XCTAssertNotEqual(negative, plain)
        attach("negative")

        launch(reset: false)
        stored("Hop Lantern").tap()
        XCTAssertTrue(app.buttons["All labels"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["Negative"].value as? String, "1")
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.textFields["Beer name"].waitForExistence(timeout: 5))
        finishSteps()
        XCTAssertTrue(app.staticTexts["Label saved"].waitForExistence(timeout: 5))
        XCTAssertEqual(preview, negative)
    }

    func testEditAndDelete() {
        launch()
        createLabel()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.textFields["Beer name"].waitForExistence(timeout: 5))
        type(" X", into: "Beer name")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
        attach("discard")
        app.buttons["Discard changes"].tap()
        XCTAssertTrue(app.staticTexts["Hop Lantern"].waitForExistence(timeout: 5))

        app.buttons["Edit"].tap()
        XCTAssertTrue(app.textFields["Beer name"].waitForExistence(timeout: 5))
        type(" Y", into: "Beer name")
        finishSteps()
        XCTAssertTrue(app.staticTexts["Label saved"].waitForExistence(timeout: 5))
        app.buttons["All labels"].tap()
        XCTAssertTrue(stored("Hop Lantern Y").waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "Stored label").count, 1)

        stored("Hop Lantern Y").tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Delete label"].waitForExistence(timeout: 5))
        app.buttons["Delete label"].tap()
        XCTAssertTrue(app.staticTexts["No labels yet"].waitForExistence(timeout: 5))
        launch(reset: false)
        XCTAssertTrue(app.staticTexts["No labels yet"].waitForExistence(timeout: 5))
    }

    func testUnfinishedLabel() {
        launch()
        app.buttons["New label"].tap()
        type("Hop Lantern", into: "Beer name")
        next()
        XCTAssertTrue(app.staticTexts["Step 2 of 3"].waitForExistence(timeout: 5))

        launch(reset: false)
        app.buttons["New label"].tap()
        XCTAssertTrue(app.buttons["Continue it"].waitForExistence(timeout: 5))
        attach("unfinished")
        app.buttons["Continue it"].tap()
        XCTAssertTrue(app.staticTexts["Step 2 of 3"].waitForExistence(timeout: 5))
        app.buttons["Back"].tap()
        XCTAssertTrue(app.textFields["Beer name"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Beer name"].value as? String, "Hop Lantern")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["No labels yet"].waitForExistence(timeout: 5))
        app.buttons["New label"].tap()
        app.buttons["Start over"].tap()
        XCTAssertTrue(app.textFields["Beer name"].waitForExistence(timeout: 5))
        // An empty field reports its placeholder as its value, so check that it counts as empty.
        XCTAssertFalse(app.buttons["Next step"].isEnabled)
    }

    func testLogoDescription() {
        launch(extra: ["-simulateImages", "YES"])
        startLabel()
        chooseLogo("Choose logo", from: "Create with AI")
        let alert = app.alerts["What should the logo show?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertFalse(alert.buttons["Create"].isEnabled)
        alert.textFields.firstMatch.typeText("A bear on a bicycle")
        attach("describe")
        alert.buttons["Create"].tap()
        let sent = "A bear on a bicycle + simple bold logo with thick black lines on a plain white background"
        XCTAssertTrue(app.staticTexts[sent].waitForExistence(timeout: 5))
        app.swipeDown(velocity: .fast)

        // The description stays, so it can be changed for another try.
        XCTAssertTrue(app.staticTexts[sent].waitForNonExistence(timeout: 5))
        chooseLogo("Choose logo", from: "Create with AI")
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertEqual(alert.textFields.firstMatch.value as? String, "A bear on a bicycle")
    }

    func testPhotoLogo() {
        launch()
        startLabel()
        let plain = preview
        chooseLogo("Choose logo", from: "Photo library")
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        // The picker runs in another process, and its images never count as hittable.
        sleep(4)
        attach("picker")
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 10))
        let lineArt = preview
        XCTAssertNotEqual(lineArt, plain)
        app.buttons["Photo"].tap()
        let dots = preview
        XCTAssertNotEqual(dots, lineArt)
        attach("photo")

        launch(reset: false)
        app.buttons["New label"].tap()
        app.buttons["Continue it"].tap()
        XCTAssertTrue(app.buttons["Replace"].waitForExistence(timeout: 5))
        XCTAssertEqual(preview, dots)
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.buttons["Choose logo"].waitForExistence(timeout: 2))
        XCTAssertEqual(preview, plain)
    }

    /// Needs `taptag-logo.png` (an image) and `taptag-broken.png` (not one) in the
    /// Simulator's "On My iPhone" folder; see README.md.
    func testFilesLogo() throws {
        launch()
        startLabel()
        let plain = preview
        func pick(_ name: String, from button: String) throws {
            chooseLogo(button, from: "Files")
            if app.buttons["Browse"].waitForExistence(timeout: 8) { app.buttons["Browse"].firstMatch.tap() }
            let local = app.cells.matching(NSPredicate(format: "label CONTAINS 'On My iPhone'")).firstMatch
            if local.waitForExistence(timeout: 4) { local.tap() }
            let file = app.cells.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            if !file.waitForExistence(timeout: 8) {
                attach("files")
                throw XCTSkip("\(name) isn't in the Files app")
            }
            file.tap()
        }
        try pick("taptag-logo", from: "Choose logo")
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 10))
        let logo = preview
        XCTAssertNotEqual(logo, plain)
        try pick("taptag-broken", from: "Replace")
        XCTAssertTrue(app.staticTexts["That file couldn't be read as an image."].waitForExistence(timeout: 10))
        attach("unreadable")
        // The error moves the preview by part of a pixel, so its edges are drawn differently.
        XCTAssertGreaterThan(difference(logo, plain), 0.05)
        XCTAssertLessThan(difference(preview, logo), 0.01)
    }

    func testSuccessfulWrite() {
        launch()
        createLabel()
        write()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sending label'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Refreshing the screen. Keep holding…"].waitForExistence(timeout: 10))
        attach("refreshing")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Label written'")).firstMatch.waitForExistence(timeout: 12))
        attach("succeeded")
    }

    func testLostContactDetailsAndRetry() {
        launch(tag: "lostContact")
        createLabel()
        write()
        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 10))
        app.buttons["Show details"].tap()
        let details = app.staticTexts["Failure details"]
        XCTAssertTrue(details.waitForExistence(timeout: 2))
        XCTAssertTrue(details.label.contains("Step: sendImage"))
        XCTAssertTrue(app.buttons["Copy"].isHittable)
        app.buttons["Copy"].tap()
        attach("failed")
        app.buttons["Try again"].tap()
        XCTAssertTrue(app.staticTexts["Hold the iPhone against the tag…"].waitForExistence(timeout: 2))
    }

    func testUnconfirmedRefresh() {
        launch(tag: "unconfirmed")
        createLabel()
        write()
        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'confirm that its screen refreshed'")).firstMatch.exists)
    }

    func testUnsupportedTagAndCancel() {
        launch(tag: "unsupported")
        createLabel()
        write()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'supported Waveshare module'")).firstMatch.waitForExistence(timeout: 5))

        launch(tag: "cancelled", reset: false)
        stored("Hop Lantern").tap()
        write()
        XCTAssertTrue(app.staticTexts["Hold the iPhone against the tag…"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Hold the iPhone against the tag…"].waitForNonExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Try again"].exists)
    }

    func testWithoutNFC() {
        launch(tag: nil)
        createLabel()
        XCTAssertFalse(app.buttons["Write to tag"].isEnabled)
        XCTAssertTrue(app.staticTexts["This device can't write NFC tags. You can still create labels."].exists)
        attach("no-nfc")
    }
}
