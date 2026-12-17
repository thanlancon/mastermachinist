import XCTest

final class SmokeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testLibraryChartAndRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        capture("01-home", app: app)
        XCTAssertTrue(app.buttons["library-tapChart"].waitForExistence(timeout: 5), "No Charts on the Library list")

        goToLibrary("tools", in: app)
        app.buttons["End Mill"].tap()
        app.buttons["add-tool"].tap()
        let name = app.textFields["tool-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        clearAndType(name, "Half inch EM", in: app)
        clearAndType(app.textFields["field-Diameter"], "0.5", in: app)
        hideKeyboard(app)
        capture("02-end-mill-editor", app: app)
        let saveTool = app.buttons["save-tool"]
        XCTAssertTrue(saveTool.waitForExistence(timeout: 5))
        XCTAssertTrue(saveTool.isEnabled, "Save stayed disabled. Diameter field is \(app.textFields["field-Diameter"].value ?? "nil")")
        saveTool.tap()

        let addMaterial = app.buttons["add-material"]
        XCTAssertTrue(addMaterial.waitForExistence(timeout: 5))
        capture("03-end-mill-detail", app: app)
        addMaterial.tap()
        let materialName = app.textFields["material-name"]
        XCTAssertTrue(materialName.waitForExistence(timeout: 5))
        clearAndType(materialName, "6061", in: app)
        // NX style: type a value, then tap the calculator beside it.
        clearAndType(app.textFields["field-SFM"], "800", in: app)
        hideKeyboard(app)
        app.buttons["calc-SFM"].tap()
        clearAndType(app.textFields["field-FPT"], "0.004", in: app)
        hideKeyboard(app)
        app.buttons["calc-FPT"].tap()
        let rpm = app.textFields["field-RPM"]
        let ipm = app.textFields["field-IPM"]
        let sfm = app.textFields["field-SFM"]
        XCTAssertTrue(rpm.waitForExistence(timeout: 5))
        XCTAssertEqual(rpm.value as? String, "6112")
        XCTAssertEqual(ipm.value as? String, "48.90")
        // From RPM: SFM and IPM follow.
        replaceText(rpm, "5000")
        hideKeyboard(app)
        XCTAssertEqual(sfm.value as? String, "800.0", "Typing RPM alone should not change SFM")
        app.buttons["calc-RPM"].tap()
        XCTAssertEqual(sfm.value as? String, "654.5")
        XCTAssertEqual(ipm.value as? String, "40.00")
        // Back to 800 SFM from the SFM calculator.
        replaceText(sfm, "800")
        hideKeyboard(app)
        app.buttons["calc-SFM"].tap()
        XCTAssertEqual(rpm.value as? String, "6112")
        XCTAssertEqual(ipm.value as? String, "48.90")
        capture("04-end-mill-speed", app: app)
        // The material form has its own Inch/Metric switch. It converts what is on screen.
        let materialUnits = app.descendants(matching: .any)["material-units"]
        XCTAssertTrue(materialUnits.waitForExistence(timeout: 5), "No Inch/Metric switch on the material form")
        materialUnits.buttons["Metric"].tap()
        XCTAssertEqual(app.textFields["field-SMM"].value as? String, "243.8")
        XCTAssertEqual(app.textFields["field-RPM"].value as? String, "6112")
        capture("04a-material-metric", app: app)
        materialUnits.buttons["Inch"].tap()
        XCTAssertEqual(app.textFields["field-SFM"].value as? String, "800.0")
        // DOC and WOC belong to the material now.
        let doc = app.textFields["field-DOC"]
        XCTAssertTrue(scrollTo(doc, in: app), "No DOC on the end mill material form")
        XCTAssertTrue(app.textFields["field-WOC"].exists, "No WOC on the end mill material form")
        clearAndType(doc, "0.25", in: app)
        hideKeyboard(app)
        app.buttons["save-material"].tap()
        XCTAssertTrue(app.staticTexts["6,112"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["48.90"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'DOC 0.2500 in'")).firstMatch.waitForExistence(timeout: 5), "The material DOC was not saved")
        capture("05-end-mill-saved", app: app)

        let units = app.descendants(matching: .any)["tool-units"]
        XCTAssertTrue(units.waitForExistence(timeout: 5), "Tool unit picker was not on the detail screen.")
        units.buttons["Metric"].tap()
        app.buttons["Edit"].tap()
        let saveEdited = app.buttons["save-tool"]
        XCTAssertTrue(saveEdited.waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["field-DOC"].exists, "DOC should not be on the end mill form")
        XCTAssertFalse(app.textFields["field-WOC"].exists, "WOC should not be on the end mill form")
        XCTAssertTrue(saveEdited.isEnabled, "Save stayed disabled while editing the metric tool.")
        saveEdited.tap()
        let editorClosed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: saveEdited)
        XCTAssertEqual(XCTWaiter().wait(for: [editorClosed], timeout: 5), .completed)
        let metric = app.descendants(matching: .any)["tool-units"].buttons["Metric"]
        XCTAssertTrue(metric.waitForExistence(timeout: 5))
        XCTAssertTrue(metric.isSelected, "Edit and save dropped the metric unit override.")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '12.700 mm'")).firstMatch.waitForExistence(timeout: 5))
        capture("05b-metric-kept", app: app)

        // The CI simulator is slow: a back tap made while the screen is still busy can be dropped, so tap until the list shows.
        XCTAssertTrue(tap(app.navigationBars.buttons["My Tools"], until: app.descendants(matching: .any)["library-filter"]), "Back to the library did not happen")
        app.descendants(matching: .any)["library-filter"].buttons["Tap"].tap()
        app.buttons["add-tool"].tap()
        let tapName = app.textFields["tool-name"]
        XCTAssertTrue(tapName.waitForExistence(timeout: 5))
        clearAndType(tapName, "Quarter twenty", in: app)
        clearAndType(app.textFields["field-Major Ø"], "0.25", in: app)
        clearAndType(app.textFields["field-TPI"], "20", in: app)
        hideKeyboard(app)
        app.buttons["save-tool"].tap()
        XCTAssertTrue(addMaterial.waitForExistence(timeout: 5))
        // The tap's drill card is tall, so Add material can start below the sub menu bar. Scroll it up first.
        app.scrollViews.firstMatch.swipeUp()
        addMaterial.tap()
        let tapMaterial = app.textFields["material-name"]
        XCTAssertTrue(tapMaterial.waitForExistence(timeout: 5))
        clearAndType(tapMaterial, "4140", in: app)
        clearAndType(app.textFields["field-SFM"], "50", in: app)
        hideKeyboard(app)
        app.buttons["calc-SFM"].tap()
        XCTAssertEqual(app.textFields["field-IPM"].value as? String, "38.20", "Rigid tapping feed should be pitch × RPM")
        capture("06-tap-rigid-feed", app: app)

        // The tap drill comes only from Thread %: there is no drill picker. Both an inch and a metric drill show.
        XCTAssertFalse(app.buttons["material-choose-drill"].exists, "The material form should not offer a drill list")
        let ownPercent = app.switches["material-own-percent"]
        XCTAssertTrue(scrollTo(ownPercent, in: app), "No thread % switch on the tap material")
        let inner = ownPercent.switches.firstMatch
        (inner.exists ? inner : ownPercent).tap()
        let percentField = app.textFields["field-Thread %"]
        XCTAssertTrue(percentField.waitForExistence(timeout: 5), "The thread % switch did not turn on")
        replaceText(percentField, "78.5")
        hideKeyboard(app)
        // 78.5% in 1/4-20 is the #8 drill. The drills sit below the switch, so scroll this form (not the screen behind it).
        ownPercent.swipeUp()
        let eight = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '#8 · 0.1990 in'")).firstMatch
        XCTAssertTrue(eight.waitForExistence(timeout: 5), "Thread % 78.5 did not give the #8 drill")
        XCTAssertTrue(app.descendants(matching: .any)["material-drill-metric"].waitForExistence(timeout: 5), "No metric drill on the tap material")
        capture("06b-material-drill", app: app)
        XCTAssertTrue(tap(app.buttons["save-material"], until: app.staticTexts.matching(NSPredicate(format: "label CONTAINS '38.20'")).firstMatch), "The tap material was not saved")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '78.5%'")).firstMatch.waitForExistence(timeout: 8))
        capture("07-tap-saved", app: app)

        // The tap's own drill card: 75% gives #7, plus the nearest metric drill. The tap type shows in the header.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '#7 · 0.2010 in'")).firstMatch.waitForExistence(timeout: 8), "The tap drill was not worked out from 75% thread")
        XCTAssertTrue(app.descendants(matching: .any)["detail-drill-metric"].exists, "The metric tap drill is missing from the tap details")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Straight Tap'")).firstMatch.exists, "The tap type is missing from the tap details")

        goToLibrary("tapChart", in: app)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "tool maker's data")).firstMatch.waitForExistence(timeout: 5))
        // The notes button hides and shows the description and calculation note.
        let notesToggle = app.buttons["chart-notes-toggle"]
        XCTAssertTrue(notesToggle.waitForExistence(timeout: 5), "No notes button on the tap chart")
        let chartNote = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "checked against OSG USA")).firstMatch
        XCTAssertTrue(chartNote.waitForExistence(timeout: 5), "The chart description should show at first")
        notesToggle.tap()
        XCTAssertTrue(app.buttons["Show notes"].waitForExistence(timeout: 5) || notesToggle.label.contains("Show"), "The button should now say Show notes")
        XCTAssertTrue(chartNote.waitForNonExistence(timeout: 10), "Notes should hide")
        notesToggle.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "checked against OSG USA")).firstMatch.waitForExistence(timeout: 5), "Notes should show again")
        // The chart is read-only reference: there is no way to add a row.
        XCTAssertFalse(app.buttons["Add thread"].exists, "The tap chart should not offer to add rows")
        app.buttons["Metric"].tap()
        let search = app.textFields["chart-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        clearAndType(search, "m12x1.75", in: app)
        hideKeyboard(app)
        XCTAssertTrue(app.staticTexts["M12 × 1.75"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["10.2 mm"].waitForExistence(timeout: 5))
        capture("08-chart-m12", app: app)

        // A UNF size is found from the UNC tab.
        app.buttons["UNC"].tap()
        replaceText(search, "10-32")
        hideKeyboard(app)
        XCTAssertTrue(findText("#10-32 UNF", in: app), "10-32 UNF was not found from the UNC tab")
        XCTAssertTrue(findText("#21", in: app))
        XCTAssertTrue(findText("0.1590 · 76.4%", in: app), "The chart row should show the drill diameter before its thread %")
        capture("08a-chart-10-32-from-unc", app: app)
        // On its own tab the row shows only the size.
        app.buttons["UNF"].tap()
        XCTAssertTrue(findText("#10-32", in: app), "10-32 was not found on the UNF tab")

        // Tap a row for its read-only details.
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "#10-32")).firstMatch
        row.tap()
        let detailDrill = app.descendants(matching: .any)["chart-drill-inch"]
        XCTAssertTrue(detailDrill.waitForExistence(timeout: 5), "The chart row did not open its details")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '#21 · 0.1590 in'")).firstMatch.exists, app.debugDescription)
        XCTAssertTrue(app.descendants(matching: .any)["chart-drill-metric"].exists, "The chart detail has no metric drill")
        capture("08a2-chart-detail", app: app)
        app.buttons["Done"].tap()
        XCTAssertTrue(waitForGone(detailDrill, timeout: 5))

        // Swipe a chart row and add it to the Library.
        row.swipeLeft()
        let add = app.buttons["Add to Library"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let added = app.alerts.firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 5))
        XCTAssertTrue(added.label.contains("Added #10-32 UNF"), added.label)
        added.buttons["OK"].tap()

        goToLibrary("drillChart", in: app)
        let drillSearch = app.textFields["drill-search"]
        XCTAssertTrue(drillSearch.waitForExistence(timeout: 5))
        clearAndType(drillSearch, "#7", in: app)
        hideKeyboard(app)
        let seven = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '0.2010'")).firstMatch
        XCTAssertTrue(seven.waitForExistence(timeout: 5))
        capture("08b-drill-chart", app: app)
        seven.swipeLeft()
        let addDrill = app.buttons["Add to Library"]
        XCTAssertTrue(addDrill.waitForExistence(timeout: 5))
        addDrill.tap()
        let drillAdded = app.alerts.firstMatch
        XCTAssertTrue(drillAdded.waitForExistence(timeout: 5))
        XCTAssertTrue(drillAdded.label.contains("Added #7 drill"), drillAdded.label)
        drillAdded.buttons["OK"].tap()

        // Math: the edge chamfer card gives the tool offset from the edge for a Z depth.
        app.tabBars.buttons["Math"].tap()
        let chamferCard = app.buttons["math-edgeChamfer"]
        XCTAssertTrue(chamferCard.waitForExistence(timeout: 5), "No Edge Chamfer card on the Math screen")
        capture("08c-math-cards", app: app)
        chamferCard.tap()
        // Values are typed right on the drawing; the X offset box shows the calculated value.
        let chamferSize = app.textFields["box-size"]
        XCTAssertTrue(chamferSize.waitForExistence(timeout: 5), "No chamfer box on the drawing")
        clearAndType(chamferSize, "0.02", in: app)
        clearAndType(app.textFields["box-depth"], "0.05", in: app)
        let offset = app.textFields["box-offset"]
        XCTAssertTrue(offset.waitForExistence(timeout: 5), "No X offset box")
        XCTAssertEqual(offset.value as? String, "0.0300")
        // Typing X instead works Z out: the box typed last drives the other.
        clearAndType(offset, "0.04", in: app)
        XCTAssertEqual(app.textFields["box-depth"].value as? String, "0.0600")
        capture("08d-edge-chamfer", app: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Right triangle: two sides give the hypotenuse and the height h to it.
        let triangleCard = app.buttons["math-triangle"]
        XCTAssertTrue(triangleCard.waitForExistence(timeout: 5))
        triangleCard.tap()
        clearAndType(app.textFields["box-a"], "3", in: app)
        clearAndType(app.textFields["box-b"], "4", in: app)
        XCTAssertEqual(app.textFields["box-c"].value as? String, "5.0000")
        XCTAssertEqual(app.textFields["box-h"].value as? String, "2.4000")
        capture("08e-right-triangle", app: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Taper: taper per foot is typed too; with the large end and length it gives the small end.
        let taperCard = app.buttons["math-taper"]
        XCTAssertTrue(taperCard.waitForExistence(timeout: 5), "No Taper card on the Math screen")
        if !taperCard.isHittable { app.swipeUp() }
        taperCard.tap()
        clearAndType(app.textFields["box-large"], "1", in: app)
        clearAndType(app.textFields["box-length"], "4", in: app)
        clearAndType(app.textFields["box-perFoot"], "0.75", in: app)
        XCTAssertEqual(app.textFields["box-small"].value as? String, "0.7500")
        capture("08f-taper", app: app)

        // Comparator: three points on a circle give its diameter and center.
        // The keyboard from the taper card hides the tab bar, so close it first.
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].tap() }
        XCTAssertTrue(app.tabBars.buttons["Comparator"].waitForExistence(timeout: 5), "No Comparator tab")
        app.tabBars.buttons["Comparator"].tap()
        let circleCard = app.buttons["comparator-circle"]
        XCTAssertTrue(circleCard.waitForExistence(timeout: 5), "No 3-point circle card on the Comparator screen")
        capture("08g-comparator-cards", app: app)
        circleCard.tap()
        for (key, value) in [("p1x", "3"), ("p1y", "2"), ("p2x", "1"), ("p2y", "4"), ("p3x", "-1"), ("p3y", "2")] {
            // Close the keyboard first so it never covers the next box.
            if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].tap() }
            clearAndType(app.textFields["box-\(key)"], value, in: app)
        }
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].tap() }
        XCTAssertEqual(app.textFields["box-diameter"].value as? String, "4.0000")
        XCTAssertEqual(app.textFields["box-centerx"].value as? String, "1.0000")
        XCTAssertEqual(app.textFields["box-centery"].value as? String, "2.0000")
        capture("08h-comparator-circle", app: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Line intersection: a square corner at (2, 0).
        let cornerCard = app.buttons["comparator-intersection"]
        XCTAssertTrue(cornerCard.waitForExistence(timeout: 5))
        cornerCard.tap()
        for (key, value) in [("p1x", "5"), ("p1y", "0"), ("p2x", "8"), ("p2y", "0"), ("p3x", "2"), ("p3y", "3"), ("p4x", "2"), ("p4y", "6")] {
            // Close the keyboard first so it never covers the next box.
            if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].tap() }
            clearAndType(app.textFields["box-\(key)"], value, in: app)
        }
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].tap() }
        XCTAssertEqual(app.textFields["box-cornerx"].value as? String, "2.0000")
        XCTAssertEqual(app.textFields["box-cornery"].value as? String, "0.0000")
        XCTAssertEqual(app.textFields["box-angle"].value as? String, "90.00")
        capture("08i-comparator-intersection", app: app)
        app.tabBars.buttons["Library"].tap()

        app.terminate()
        // Relaunch without -uiTestResetStore so the tools saved above persist.
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        goToLibrary("tools", in: app)
        let filter = app.descendants(matching: .any)["library-filter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        filter.buttons["All"].tap()
        XCTAssertTrue(app.staticTexts["Half inch EM"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Quarter twenty"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["#10-32 UNF"].waitForExistence(timeout: 5), "The tap added from the chart is not in the Library")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Straight Tap'")).firstMatch.exists, "The tap type is missing from the Library list")
        XCTAssertTrue(findText("#7 drill", in: app), "The drill added from the drill chart is not in the Library")
        XCTAssertFalse(app.staticTexts["Tap drill chart"].exists, "The Library should not link to the chart")
        capture("09-relaunch", app: app)

        // Sort the Library by size.
        app.buttons["library-sort"].tap()
        let bySize = app.buttons["Size"]
        XCTAssertTrue(bySize.waitForExistence(timeout: 5), "The sort menu did not open")
        bySize.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'BY SIZE'")).firstMatch.waitForExistence(timeout: 5))
        capture("10-sorted-by-size", app: app)
    }

    func testCodesSearchOpenAndStar() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        let cnc = app.tabBars.buttons["CNC"]
        XCTAssertTrue(cnc.waitForExistence(timeout: 5), "No CNC tab")
        XCTAssertFalse(app.tabBars.buttons["Feeds"].exists, "The Feeds tab should be gone")
        cnc.tap()
        XCTAssertTrue(app.buttons["cnc-speedFeed"].waitForExistence(timeout: 5), "No Speed & Feed on CNC")
        capture("20a-cnc", app: app)
        let gcode = app.buttons["cnc-gcode"]
        XCTAssertTrue(tap(gcode, until: app.buttons["machine-MakinoF5"]), "G-Code did not open")
        XCTAssertTrue(app.buttons["machine-MilltronicsVM"].exists, "No Milltronics VM")
        XCTAssertTrue(app.buttons["machine-TRL16"].exists, "No TRL16")
        capture("20b-gcode-machines", app: app)
        XCTAssertTrue(tap(app.buttons["machine-MakinoF5"], until: app.buttons["code-row-G0"]), "Makino G codes did not load from the CSV")
        capture("20-codes-list", app: app)

        let search = app.textFields["codes-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("m06")
        let m6 = app.buttons["code-row-M6"]
        XCTAssertTrue(m6.waitForExistence(timeout: 5), "Search for m06 did not find M6")
        hideKeyboard(app)
        XCTAssertTrue(tap(m6, until: app.staticTexts["code-detail-code"]), "M6 did not open")
        capture("21-code-detail", app: app)

        let star = app.buttons["code-favorite"]
        XCTAssertTrue(star.waitForExistence(timeout: 5))
        if star.label == "Add favorite" { star.tap() }
        XCTAssertEqual(star.label, "Remove favorite")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let clear = app.buttons["Clear search"]
        if clear.waitForExistence(timeout: 3) { clear.tap() }
        let favorites = app.buttons["codes-favorites"]
        XCTAssertTrue(favorites.waitForExistence(timeout: 5))
        favorites.tap()
        let mTab = app.segmentedControls["codes-filter"].buttons["M"]
        XCTAssertTrue(mTab.waitForExistence(timeout: 5), "No M tab")
        mTab.tap()
        XCTAssertTrue(app.buttons["code-row-M6"].waitForExistence(timeout: 5), "Starred M6 not in Favorites")
        favorites.tap()

        // Milltronics VM: its own G codes, with every letter explained.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(tap(app.buttons["machine-MilltronicsVM"], until: app.segmentedControls["codes-filter"].buttons["Probe"]), "Milltronics VM did not open")
        let vmSearch = app.textFields["codes-search"]
        vmSearch.tap()
        vmSearch.typeText("G83")
        let g83 = app.buttons["code-row-G83"]
        XCTAssertTrue(g83.waitForExistence(timeout: 5), "No G83 for the Milltronics VM")
        XCTAssertTrue(tap(g83, until: app.staticTexts["code-detail-code"]), "G83 did not open")
        XCTAssertTrue(app.descendants(matching: .any)["letter-V"].firstMatch.waitForExistence(timeout: 5), "G83's V letter is not explained")
        capture("21b-letters", app: app)

        // TRL16: lathe codes.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(tap(app.buttons["machine-TRL16"], until: app.textFields["codes-search"]), "TRL16 did not open")
        let lathe = app.textFields["codes-search"]
        lathe.tap()
        lathe.typeText("G71")
        XCTAssertTrue(app.buttons["code-row-G71"].waitForExistence(timeout: 5), "No G71 for the TRL16")
    }

    func testSettingsCodeFilesScreen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let link = app.buttons["settings-code-files"]
        XCTAssertTrue(scrollTo(link, in: app), "No G-Code files in Settings")
        XCTAssertTrue(tap(link, until: app.buttons["code-files-MilltronicsVM"]), "G-Code files did not open")
        XCTAssertTrue(tap(app.buttons["code-files-MilltronicsVM"], until: app.buttons["code-file-import-probe"]), "Milltronics VM files did not open")
        XCTAssertTrue(app.buttons["code-file-share-gCode"].exists)
        capture("22-code-files", app: app)
    }

    func testLibraryMaterialsEdit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        goToLibrary("materials", in: app)

        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Aluminum 6061-T6'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "No 6061 in the Materials list")
        capture("14-library-materials", app: app)
        row.tap()

        // The same materials Speed & Feed uses.
        let speed = app.textFields.matching(identifier: "field-Carbide speed").firstMatch
        XCTAssertTrue(speed.waitForExistence(timeout: 5), "No carbide speed field")
        replaceText(speed, "1200")
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].tap() }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    func testMaterialDefaultsFromMaterialsListAndReset() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        goToLibrary("tools", in: app)
        app.buttons["End Mill"].tap()
        app.buttons["add-tool"].tap()
        let name = app.textFields["tool-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        clearAndType(name, "Half carbide", in: app)
        clearAndType(app.textFields["field-Diameter"], "0.5", in: app)
        hideKeyboard(app)
        let toolMaterial = app.descendants(matching: .any)["tool-material"]
        XCTAssertTrue(toolMaterial.waitForExistence(timeout: 5), "No HSS/Carbide choice on the tool")
        XCTAssertTrue(toolMaterial.buttons["Carbide"].isSelected, "A new tool should start as carbide")
        let addMaterial = app.buttons["add-material"]
        XCTAssertTrue(tap(app.buttons["save-tool"], until: addMaterial), "The tool was not saved")
        XCTAssertTrue(app.buttons["tool-favorite"].waitForExistence(timeout: 5), "No star at the top of the tool")

        addMaterial.tap()
        let choose = app.buttons["material-choose"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        let aluminum = app.buttons["pick-material-al-6061"]
        XCTAssertTrue(aluminum.waitForExistence(timeout: 5), "No 6061 in the material picker")
        capture("15-pick-material-defaults", app: app)
        aluminum.tap()

        // 1/2 in carbide end mill in 6061: 1000 SFM, the same RPM as the Feeds tab.
        let sfm = app.textFields["field-SFM"]
        let rpm = app.textFields["field-RPM"]
        XCTAssertTrue(sfm.waitForExistence(timeout: 5))
        XCTAssertEqual(sfm.value as? String, "1000.0")
        XCTAssertEqual(rpm.value as? String, "7639")
        capture("16-material-defaults", app: app)

        // Change the speed, then reset it to the default.
        replaceText(sfm, "800")
        hideKeyboard(app)
        app.buttons["calc-SFM"].tap()
        XCTAssertEqual(rpm.value as? String, "6112")
        let reset = app.buttons["material-reset-defaults"]
        if !reset.waitForExistence(timeout: 3) { rpm.swipeUp() }
        XCTAssertTrue(reset.waitForExistence(timeout: 5), "No Reset to default speeds button")
        reset.tap()
        XCTAssertEqual(sfm.value as? String, "1000.0")
        XCTAssertEqual(rpm.value as? String, "7639")
        XCTAssertTrue(tap(app.buttons["save-material"], until: addMaterial), "The material was not saved")
    }

    func testMachineAndFeedFitsMachine() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()

        // A 1/2 in carbide end mill with 6061 from the Materials list: 7,639 RPM free.
        goToLibrary("tools", in: app)
        app.buttons["End Mill"].tap()
        app.buttons["add-tool"].tap()
        let name = app.textFields["tool-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        // The Manufacturer row sits just under the name, at the top of the form.
        let manufacturer = app.descendants(matching: .any)["tool-manufacturer"].firstMatch
        XCTAssertTrue(manufacturer.waitForExistence(timeout: 5), "No Manufacturer picker on the tool")
        manufacturer.tap()
        let newMaker = app.textFields["new-manufacturer"]
        XCTAssertTrue(newMaker.waitForExistence(timeout: 5))
        newMaker.tap()
        newMaker.typeText("OSG")
        app.buttons["add-manufacturer"].tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let picked = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'OSG'")).firstMatch
        XCTAssertTrue(picked.waitForExistence(timeout: 5), "The new manufacturer was not picked")
        clearAndType(name, "Half carbide", in: app)
        clearAndType(app.textFields["field-Diameter"], "0.5", in: app)
        hideKeyboard(app)
        let addMaterial = app.buttons["add-material"]
        XCTAssertTrue(tap(app.buttons["save-tool"], until: addMaterial), "The tool was not saved")
        addMaterial.tap()
        let choose = app.buttons["material-choose"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        let aluminum = app.buttons["pick-material-al-6061"]
        XCTAssertTrue(aluminum.waitForExistence(timeout: 5))
        aluminum.tap()
        XCTAssertTrue(tap(app.buttons["save-material"], until: addMaterial), "The material was not saved")

        // The shop's machines come with the specs found in the manuals and backups.
        goToLibrary("machines", in: app)
        let makino = app.buttons["machine-row-Makino F5"]
        XCTAssertTrue(makino.waitForExistence(timeout: 5), "No default Makino F5")
        for name in ["TRM20", "MK4II", "TRL16"] {
            XCTAssertTrue(app.buttons["machine-row-\(name)"].exists, "No default \(name)")
        }
        XCTAssertTrue(tap(makino, until: app.textFields["field-Max RPM"]), "The Makino did not open")
        let makinoRPM = (app.textFields["field-Max RPM"].value as? String ?? "").filter(\.isNumber)
        XCTAssertEqual(makinoRPM, "20000", "The Makino's max RPM is not filled")
        let restore = app.buttons["restore-machine-specs"]
        XCTAssertTrue(scrollTo(restore, in: app), "No Restore default specs button")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // A machine that tops out at 6000 RPM.
        let addMachine = app.buttons["add-machine"]
        XCTAssertTrue(addMachine.waitForExistence(timeout: 5))
        addMachine.tap()
        let maxRPM = app.textFields["field-Max RPM"]
        XCTAssertTrue(maxRPM.waitForExistence(timeout: 5), "No machine editor")
        clearAndType(maxRPM, "6000", in: app)
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].firstMatch.tap() }
        capture("18-machine-editor", app: app)
        let use = app.buttons["Use on Speed & Feed"]
        XCTAssertTrue(scrollTo(use, in: app), "No Use on Speed & Feed button")
        use.tap()

        // Speed & Feed: pick the tool; its only material is picked for it.
        app.tabBars.buttons["CNC"].tap()
        let section = app.buttons["cnc-speedFeed"]
        XCTAssertTrue(section.waitForExistence(timeout: 5), "No Speed & Feed on CNC")
        section.tap()
        var toolPicker = app.buttons["mf-tool"]
        if !toolPicker.waitForExistence(timeout: 3) {
            toolPicker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tool'")).firstMatch
        }
        XCTAssertTrue(toolPicker.waitForExistence(timeout: 5), "No tool picker")
        toolPicker.tap()
        let half = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Half carbide'")).firstMatch
        XCTAssertTrue(half.waitForExistence(timeout: 5), "The tool is not in the picker")
        half.tap()

        let rpm = app.textFields["field-RPM"]
        XCTAssertTrue(scrollTo(rpm, in: app), "No RPM field")
        XCTAssertEqual(rpm.value as? String, "6000")
        XCTAssertTrue(app.descendants(matching: .any)["mf-limited"].exists, "No Limited by machine tag")
        XCTAssertEqual(app.staticTexts["ref-rpm"].label, "Material: 7,639 RPM")
        capture("19-machine-feed", app: app)

        // Type an RPM, then reset everything to calculated.
        replaceText(rpm, "5000")
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].firstMatch.tap() }
        XCTAssertTrue(app.buttons["recalc-rpm"].isEnabled, "The recalc button should light up after typing")
        let reset = app.buttons["mf-reset"]
        XCTAssertTrue(scrollTo(reset, in: app), "No Reset all button")
        reset.tap()
        for _ in 0..<4 where !(rpm.exists && rpm.isHittable) {
            app.collectionViews.firstMatch.swipeDown()
        }
        XCTAssertEqual(rpm.value as? String, "6000")
    }

    func testGermanDecimalField() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-ApplePersistenceIgnoreState", "YES",
            "-uiTestResetStore",
            "-AppleLanguages", "(de)",
            "-AppleLocale", "de_DE",
        ]
        app.launch()
        goToLibrary("tools", in: app)
        app.buttons["End Mill"].tap()
        app.buttons["add-tool"].tap()
        let name = app.textFields["tool-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        clearAndType(name, "German EM", in: app)
        clearAndType(app.textFields["field-Diameter"], "0,5", in: app)
        hideKeyboard(app)
        let diameter = app.textFields["field-Diameter"]
        let shown = diameter.value as? String ?? ""
        XCTAssertTrue(shown.contains(","), "Diameter stayed dot-decimal: \(shown)")
        let save = app.buttons["save-tool"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled, "Save stayed disabled. Diameter field is \(shown)")
        save.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '0,5000 in'")).firstMatch.waitForExistence(timeout: 5))
        capture("11-german-decimal", app: app)
    }

    private func waitForGone(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    /// Scrolls the current form or list until the element exists and is hittable.
    /// Taps a button, then waits for the next screen's element. On the slow CI simulator a tap can be dropped,
    /// so it taps again (up to three times) while the button is still there.
    @discardableResult
    /// Opens one row of the Library list, going back to the list first if another Library screen is open.
    private func goToLibrary(_ route: String, in app: XCUIApplication) {
        let tab = app.tabBars.buttons["Library"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "No Library tab")
        tab.tap()
        let row = app.buttons["library-\(route)"]
        for _ in 0..<5 where !row.waitForExistence(timeout: 2) {
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.exists { back.tap() }
        }
        XCTAssertTrue(row.waitForExistence(timeout: 5), "No \(route) on the Library list")
        let open = app.navigationBars.staticTexts.matching(NSPredicate(format: "label != 'Library'")).firstMatch
        XCTAssertTrue(tap(row, until: open), "\(route) did not open")
    }

    private func tap(_ button: XCUIElement, until target: XCUIElement) -> Bool {
        for _ in 0..<3 {
            if button.exists && button.isHittable { button.tap() }
            if target.waitForExistence(timeout: 10) { return true }
        }
        return target.exists
    }

    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        if element.waitForExistence(timeout: 2) { return true }
        let list = app.collectionViews.firstMatch.exists ? app.collectionViews.firstMatch : app.tables.firstMatch
        // Short drags, so a row near the top is not scrolled past (rows off screen are not loaded).
        for _ in 0..<12 {
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            start.press(forDuration: 0.05, thenDragTo: end)
            if element.exists { return true }
        }
        print("scrollTo could not reach \(element). Screen:\n\(app.debugDescription)")
        return false
    }

    /// Finds a text in the list, scrolling down if the row is below the visible area.
    private func findText(_ label: String, in app: XCUIApplication) -> Bool {
        let match = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
        if match.waitForExistence(timeout: 3) { return true }
        let list = app.collectionViews.firstMatch.exists ? app.collectionViews.firstMatch : app.tables.firstMatch
        for _ in 0..<4 {
            list.swipeUp()
            if match.waitForExistence(timeout: 1) { return true }
        }
        print("findText could not find \(label). Screen:\n\(app.debugDescription)")
        return false
    }

    private func capture(_ name: String, app: XCUIApplication) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Puts the cursor at the end of a filled field, deletes everything, then types.
    private func replaceText(_ element: XCUIElement, _ text: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        let current = element.value as? String ?? ""
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        element.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
        element.typeText(text)
        XCTAssertEqual(element.value as? String, text)
    }

    private func clearAndType(_ element: XCUIElement, _ text: String, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        element.tap()
        element.typeText(String(repeating: XCUIKeyboardKey.rightArrow.rawValue, count: 8))
        element.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8))
        element.typeText(text)
    }

    private func hideKeyboard(_ app: XCUIApplication) {
        if app.keyboards.buttons["Return"].exists {
            app.keyboards.buttons["Return"].tap()
            return
        }
        if app.keyboards.buttons["Done"].exists {
            app.keyboards.buttons["Done"].tap()
            return
        }
        if app.keyboards.buttons["Fertig"].exists {
            app.keyboards.buttons["Fertig"].tap()
            return
        }
        let title = app.navigationBars.staticTexts.firstMatch
        if title.exists { title.tap() }
    }
}
