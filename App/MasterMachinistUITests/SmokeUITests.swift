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
        addTool("endMill", in: app)
        let name = app.textFields["tool-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        clearAndType(name, "Half inch EM", in: app)
        clearAndType(app.textFields["field-Diameter"], "0.5", in: app)
        // A new end mill starts with 4 flutes. This one is a 2 flute.
        hideKeyboard(app)
        let flutes = app.textFields["field-Flutes"]
        XCTAssertTrue(flutes.waitForExistence(timeout: 5))
        flutes.tap()
        flutes.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3))
        flutes.typeText("2")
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
        // From RPM: SFM and IPM follow. The number pad covers the RPM row, so move the form up first.
        moveForm(from: sfm, by: -120)
        replaceText(rpm, "5000")
        hideKeyboard(app)
        XCTAssertEqual(sfm.value as? String, "800.0", "Typing RPM alone should not change SFM")
        app.buttons["calc-RPM"].tap()
        XCTAssertEqual(sfm.value as? String, "654.5")
        XCTAssertEqual(ipm.value as? String, "40.00")
        // Back to 800 SFM from the SFM calculator, with SFM clear of the title bar.
        for _ in 0..<4 where sfm.frame.minY < 200 { moveForm(from: rpm, by: 120) }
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
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '6,112 rpm'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '48.90 ipm'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'DOC 0.2500 in'")).firstMatch.waitForExistence(timeout: 5), "The material DOC was not saved")
        capture("05-end-mill-saved", app: app)

        // The in | mm switch is the first row, and it is the one choice for the whole app.
        let units = app.descendants(matching: .any)["unit-switch"].firstMatch
        XCTAssertTrue(units.waitForExistence(timeout: 5), "No in | mm switch on the tool page.")
        units.buttons["mm"].tap()
        app.buttons["Edit"].tap()
        let saveEdited = app.buttons["save-tool"]
        XCTAssertTrue(saveEdited.waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["field-DOC"].exists, "DOC should not be on the end mill form")
        XCTAssertFalse(app.textFields["field-WOC"].exists, "WOC should not be on the end mill form")
        XCTAssertTrue(saveEdited.isEnabled, "Save stayed disabled while editing the metric tool.")
        saveEdited.tap()
        let editorClosed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: saveEdited)
        XCTAssertEqual(XCTWaiter().wait(for: [editorClosed], timeout: 5), .completed)
        let metric = app.descendants(matching: .any)["unit-switch"].firstMatch.buttons["mm"]
        XCTAssertTrue(metric.waitForExistence(timeout: 5))
        XCTAssertTrue(metric.isSelected, "Edit and save changed the app's unit.")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '12.700 mm'")).firstMatch.waitForExistence(timeout: 5))
        capture("05b-metric-kept", app: app)
        // Back to inches for the rest of the test.
        app.descendants(matching: .any)["unit-switch"].firstMatch.buttons["in"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '0.5000 in'")).firstMatch.waitForExistence(timeout: 5))

        // The CI simulator is slow: a back tap made while the screen is still busy can be dropped, so tap until the list shows.
        XCTAssertTrue(tap(app.navigationBars.buttons["My Tools"], until: app.buttons["add-tool"]), "Back to the library did not happen")
        addTool("tap", in: app)
        let tapName = app.textFields["tool-name"]
        XCTAssertTrue(tapName.waitForExistence(timeout: 5))
        clearAndType(tapName, "Quarter twenty", in: app)
        clearAndType(app.textFields["field-Major Ø"], "0.25", in: app)
        clearAndType(app.textFields["field-TPI"], "20", in: app)
        hideKeyboard(app)
        app.buttons["save-tool"].tap()
        XCTAssertTrue(app.buttons["tool-favorite"].waitForExistence(timeout: 5), "The tap was not saved")
        // The tap drills section is tall, so Add material can start below the screen. Scroll to it first.
        XCTAssertTrue(scrollTo(addMaterial, in: app), "No Add material on the tap")
        if !addMaterial.isHittable { app.collectionViews.firstMatch.swipeUp() }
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
        // The notes live in ⋯: hidden at first, Show notes brings them, Hide notes puts them away.
        let chartMore = app.buttons["chart-more"]
        XCTAssertTrue(chartMore.waitForExistence(timeout: 5), "No ⋯ on the tap chart")
        let chartNote = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "checked against OSG USA")).firstMatch
        XCTAssertFalse(chartNote.exists, "The chart notes should start hidden")
        chartMore.tap()
        let showNotes = app.buttons["Show notes"]
        XCTAssertTrue(showNotes.waitForExistence(timeout: 5), "No Show notes in ⋯")
        showNotes.tap()
        XCTAssertTrue(chartNote.waitForExistence(timeout: 5), "Notes should show")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "tool maker's data")).firstMatch.exists)
        chartMore.tap()
        let hideNotes = app.buttons["Hide notes"]
        XCTAssertTrue(hideNotes.waitForExistence(timeout: 5), "No Hide notes in ⋯")
        hideNotes.tap()
        XCTAssertTrue(chartNote.waitForNonExistence(timeout: 10), "Notes should hide")
        // The chart is read-only reference: there is no way to add a row.
        XCTAssertFalse(app.buttons["Add thread"].exists, "The tap chart should not offer to add rows")
        app.descendants(matching: .any)["chart-system"].firstMatch.buttons["Metric"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        clearAndType(search, "m12x1.75", in: app)
        hideKeyboard(app)
        XCTAssertTrue(app.staticTexts["M12 × 1.75"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["10.2 mm"].waitForExistence(timeout: 5))
        capture("08-chart-m12", app: app)

        // A fine (UNF) size is found from the inch Coarse tab.
        app.descendants(matching: .any)["chart-system"].firstMatch.buttons["Inch"].tap()
        replaceText(search, "10-32")
        hideKeyboard(app)
        XCTAssertTrue(findText("#10-32 UNF", in: app), "10-32 UNF was not found from the UNC tab")
        XCTAssertTrue(findText("#21", in: app))
        XCTAssertTrue(findText("0.1590 · 76.4%", in: app), "The chart row should show the drill diameter before its thread %")
        capture("08a-chart-10-32-from-unc", app: app)
        // On its own tab (Inch, Fine) the row shows only the size.
        app.descendants(matching: .any)["chart-pitch"].firstMatch.buttons["Fine"].tap()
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

        endSearch(app)
        goToLibrary("drillChart", in: app)
        let drillSearch = app.searchFields.firstMatch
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
        endSearch(app)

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
        XCTAssertTrue(app.buttons["library-type"].waitForExistence(timeout: 5), "No Tool type button on My Tools")
        XCTAssertTrue(app.staticTexts["Half inch EM"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Quarter twenty"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["#10-32 UNF"].waitForExistence(timeout: 5), "The tap added from the chart is not in the Library")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Straight Tap'")).firstMatch.exists, "The tap type is missing from the Library list")
        XCTAssertTrue(findText("#7 drill", in: app), "The drill added from the drill chart is not in the Library")
        XCTAssertFalse(app.staticTexts["Tap drill chart"].exists, "The Library should not link to the chart")
        capture("09-relaunch", app: app)

        // Sort the Library by size from ⋯.
        app.buttons["library-more"].tap()
        let bySize = app.buttons["Size"]
        XCTAssertTrue(bySize.waitForExistence(timeout: 5), "The ⋯ menu did not open")
        bySize.tap()
        XCTAssertTrue(waitForGone(bySize, timeout: 5), "The ⋯ menu did not close")
        app.buttons["library-more"].tap()
        XCTAssertTrue(app.buttons["Size"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Size"].isSelected, "Size is not the picked sort")
        app.buttons["Size"].tap()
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
        XCTAssertTrue(tap(app.buttons["machine-MakinoF5"], until: app.segmentedControls["codes-filter"].buttons["G"]), "Makino F5 did not open")
        app.segmentedControls["codes-filter"].buttons["G"].tap()
        XCTAssertTrue(app.buttons["code-row-G0"].waitForExistence(timeout: 5), "Makino G codes did not load from the CSV")
        capture("20-codes-list", app: app)

        // Open M6 from the M tab.
        let mTab = app.segmentedControls["codes-filter"].buttons["M"]
        XCTAssertTrue(mTab.waitForExistence(timeout: 5), "No M tab")
        mTab.tap()
        let m6 = app.buttons["code-row-M6"]
        XCTAssertTrue(scrollTo(m6, in: app), "No M6 on the M tab")
        XCTAssertTrue(tap(m6, until: app.staticTexts["code-detail-code"]), "M6 did not open")
        capture("21-code-detail", app: app)

        let star = app.buttons["code-favorite"]
        XCTAssertTrue(star.waitForExistence(timeout: 5))
        if star.label == "Favorite" { star.tap() }
        XCTAssertEqual(star.label, "Unfavorite")
        XCTAssertTrue(app.buttons["Makino F5"].exists, "The back link should say Makino F5")
        XCTAssertTrue(tap(app.navigationBars.buttons.element(boundBy: 0), until: app.buttons["codes-options"]), "Back from M6 did not happen")

        // Favorites only lives in ⋯.
        let options = app.buttons["codes-options"]
        options.tap()
        let favoritesOnly = app.buttons["Favorites only"].firstMatch
        XCTAssertTrue(favoritesOnly.waitForExistence(timeout: 5), "No Favorites only in ⋯")
        favoritesOnly.tap()
        XCTAssertTrue(app.buttons["code-row-M6"].waitForExistence(timeout: 5), "Starred M6 not in Favorites")
        XCTAssertFalse(app.buttons["code-row-M3"].exists, "An unstarred code shows with Favorites only")
        options.tap()
        XCTAssertTrue(app.buttons["Favorites only"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Favorites only"].firstMatch.tap()

        // Parameters: found by number, opened from the search results.
        let params = app.segmentedControls["codes-filter"].buttons["Params"]
        XCTAssertTrue(params.waitForExistence(timeout: 5), "No Params tab on the Makino F5")
        params.tap()
        XCTAssertTrue(app.buttons["code-row-1320"].waitForExistence(timeout: 5), "Makino parameters did not load from the CSV")
        capture("21c-params-list", app: app)
        let p1300 = app.buttons["code-row-1300"]
        XCTAssertTrue(scrollTo(p1300, in: app), "No parameter 1300")
        XCTAssertTrue(tap(p1300, until: app.staticTexts["code-detail-code"]), "Parameter 1300 did not open")
        capture("21d-params-detail", app: app)
        XCTAssertTrue(tap(app.navigationBars.buttons.element(boundBy: 0), until: app.buttons["codes-options"]), "Back from 1300 did not happen")

        // Milltronics VM: its own G codes, with every letter explained.
        XCTAssertTrue(tap(app.navigationBars.buttons.element(boundBy: 0), until: app.buttons["machine-MilltronicsVM"]), "Back to G-Code did not happen")
        XCTAssertTrue(tap(app.buttons["machine-MilltronicsVM"], until: app.segmentedControls["codes-filter"].buttons["Probe"]), "Milltronics VM did not open")
        app.segmentedControls["codes-filter"].buttons["G"].tap()
        let g83 = app.buttons["code-row-G83"]
        XCTAssertTrue(scrollTo(g83, in: app), "No G83 for the Milltronics VM")
        XCTAssertTrue(tap(g83, until: app.staticTexts["code-detail-code"]), "G83 did not open")
        XCTAssertTrue(app.descendants(matching: .any)["letter-V"].firstMatch.waitForExistence(timeout: 5), "G83's V letter is not explained")
        capture("21b-letters", app: app)

        // TRL16: lathe codes, found with search.
        XCTAssertTrue(tap(app.navigationBars.buttons.element(boundBy: 0), until: app.buttons["codes-options"]), "Back from G83 did not happen")
        XCTAssertTrue(tap(app.navigationBars.buttons.element(boundBy: 0), until: app.buttons["machine-TRL16"]), "Back to G-Code did not happen")
        XCTAssertTrue(tap(app.buttons["machine-TRL16"], until: app.segmentedControls["codes-filter"].buttons["M"]), "TRL16 did not open")
        let lathe = app.searchFields.firstMatch
        XCTAssertTrue(lathe.waitForExistence(timeout: 5), "No search bar on the TRL16 codes")
        lathe.tap()
        lathe.typeText("G71")
        XCTAssertTrue(app.buttons["code-row-G71"].waitForExistence(timeout: 5), "No G71 for the TRL16")
    }

    /// Settings > Export: pick categories, then items, then the share sheet. Each list's ⋯ menu opens it for that list.
    func testExportScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let export = app.buttons["settings-export"]
        XCTAssertTrue(export.waitForExistence(timeout: 5), "No Export to a file in Settings")
        capture("ie-01-settings", app: app)
        let run = app.buttons["export-run"]
        XCTAssertTrue(tap(export, until: run), "The Export screen did not open")
        // No tools yet, so every other category starts picked: three of My shop's, three machines' codes, and NX.
        let materials = app.buttons["pick-materials"]
        XCTAssertTrue(materials.waitForExistence(timeout: 5))
        XCTAssertEqual(materials.value as? String, "All picked")
        app.buttons["pick-codes-TRL16"].tap()
        XCTAssertEqual(app.buttons["pick-codes-TRL16"].value as? String, "Not picked")

        // Turn one material off.
        let firstItem = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'item-'")).firstMatch
        XCTAssertTrue(tap(app.buttons["open-materials"], until: firstItem), "The materials did not open")
        firstItem.tap()
        XCTAssertEqual(firstItem.value as? String, "Not picked")
        capture("ie-03-export-items", app: app)
        app.buttons["items-done"].tap()
        XCTAssertTrue(materials.waitForExistence(timeout: 5))
        XCTAssertEqual(materials.value as? String, "Some picked")
        capture("ie-02-export", app: app)
        let csv = app.buttons["Spreadsheets (CSV)"]
        XCTAssertTrue(scrollTo(csv, in: app), "No file type choice")
        csv.tap()
        run.tap()
        let share = app.otherElements["ActivityListView"]
        XCTAssertTrue(share.waitForExistence(timeout: 15), "The share sheet did not open")
        Thread.sleep(forTimeInterval: 3) // let the sheet finish sliding up
        capture("ie-03b-share", app: app)
        app.terminate()

        // From the NX Shortcuts ⋯ menu only that list starts picked.
        app.launch()
        goToLibrary("nxShortcuts", in: app)
        app.buttons["nx-more"].tap()
        let menuExport = app.buttons["Export shortcuts"]
        XCTAssertTrue(menuExport.waitForExistence(timeout: 5), "No Export shortcuts in the menu")
        XCTAssertTrue(app.buttons["Import shortcuts"].exists)
        capture("ie-04-menu", app: app)
        menuExport.tap()
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        XCTAssertEqual(run.label, "Export 1 category")
        app.buttons["export-close"].tap()

        // Import opens the iPhone's Files screen. It belongs to another app, so this only takes its picture.
        app.tabBars.buttons["Settings"].tap()
        let importRow = app.buttons["settings-import"]
        XCTAssertTrue(importRow.waitForExistence(timeout: 5))
        importRow.tap()
        sleep(4)
        capture("ie-06-files", app: app)
    }

    /// The whole import: several files, a code file with no machine in its name, choices, the result, and Undo.
    func testImportScreensAndUndo() throws {
        let shortcuts = "Group,Keys,Command\nFile,Ctrl+Alt+9,Save\nMine,Ctrl+Alt+8,Sample from file\n"
        let files = [
            "tools": ["MyTools.csv": "Type,Name,T number,Diameter in,Flutes,Material,Operation,Machine,Surface speed sfm,Feed in per tooth or rev\n"
                + "endMill,Imported EM,4,0.375,3,Sample aluminum,profile,Makino F5,900,0.003\nendMill,Imported EM,4,0.375,3,Sample steel,,,350,0.002\ndrill,Imported drill,12,0.201,,,,,,\n"],
            "codes-MakinoF5": ["GCodes.csv": "Code,Name,Group\nG0,Rapid from file,Motion\n"],
            "nxShortcuts": ["NXShortcuts.csv": shortcuts],
            "machines": ["Wrong.csv": shortcuts],
            "backup": ["Sample-backup.json": #"{"format":"mastermachinist.library","version":5,"tools":[],"customMaterials":[],"manufacturers":["Sample Maker A","Sample Maker B"]}"#],
        ]
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launchEnvironment["UITEST_IMPORT_FILES"] = String(data: try JSONEncoder().encode(files), encoding: .utf8)
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let run = app.buttons["import-run"]
        let importRow = app.buttons["settings-import"]
        XCTAssertTrue(importRow.waitForExistence(timeout: 5))
        XCTAssertTrue(tap(importRow, until: run), "The Import screen did not open")
        XCTAssertEqual(run.label, "Choose a file first")
        for id in ["tools", "materials", "machines", "manufacturers", "codes-MakinoF5"] {
            XCTAssertTrue(app.buttons["choose-\(id)"].exists, "No Choose file for \(id)")
        }
        capture("ic-1-import-list", app: app)

        // A file for each category. A wrong one says why and is not used.
        XCTAssertTrue(tap(app.buttons["choose-tools"], until: app.buttons["pick-tools"]), "My Tools did not take its file")
        XCTAssertEqual(run.label, "Import 2 changes")
        let wrong = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'is an NX Shortcuts file, not Machines'")).firstMatch
        XCTAssertTrue(tap(app.buttons["choose-machines"], until: wrong), "The wrong file does not say why")
        XCTAssertTrue(app.buttons["choose-machines"].exists)
        let chooseCodes = app.buttons["choose-codes-MakinoF5"]
        XCTAssertTrue(scrollTo(chooseCodes, in: app))
        XCTAssertTrue(tap(chooseCodes, until: app.buttons["pick-codes-MakinoF5"]), "Makino F5 did not take its file")
        let chooseNX = app.buttons["choose-nxShortcuts"]
        XCTAssertTrue(scrollTo(chooseNX, in: app))
        XCTAssertTrue(tap(chooseNX, until: app.buttons["pick-nxShortcuts"]), "NX Shortcuts did not take its file")
        XCTAssertEqual(run.label, "Import 5 changes")
        app.swipeDown()
        capture("ic-2-files-chosen", app: app)

        // NX: one different, one new. Keep mine for the different one, then go back to the file's.
        let openNX = app.buttons["open-nxShortcuts"]
        XCTAssertTrue(scrollTo(openNX, in: app))
        let choice = app.buttons["choice-Save"]
        XCTAssertTrue(tap(openNX, until: choice), "The NX shortcuts in the file did not open")
        capture("ie-10-import-items", app: app)
        choice.tap()
        app.buttons["Keep mine"].firstMatch.tap()
        let done = app.buttons["items-done"]
        XCTAssertEqual(done.label, "Done · 1 change")
        done.tap()
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        XCTAssertEqual(run.label, "Import 4 changes")
        app.swipeDown()
        let openCodes = app.buttons["open-codes-MakinoF5"]
        XCTAssertTrue(scrollTo(openCodes, in: app))
        XCTAssertTrue(tap(openCodes, until: app.buttons["choice-G codes"]), "The Makino F5 files did not open")
        capture("ie-11-import-codes", app: app)
        done.tap()
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        run.tap()
        let close = app.buttons["result-done"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "No Import finished screen")
        capture("ie-12-result", app: app)
        close.tap()

        let undo = app.buttons["settings-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "No Undo last import in Settings")
        capture("ie-13-settings-undo", app: app)
        XCTAssertTrue(tap(app.buttons["settings-restore"], until: app.buttons["restore-MakinoF5-gCode"]), "The imported file is not offered for restore")
        capture("ie-14-restore", app: app)
        goToLibrary("tools", in: app)
        let tool = app.staticTexts["Imported EM"]
        XCTAssertTrue(tool.waitForExistence(timeout: 5), "The imported tool is not in My Tools")
        XCTAssertTrue(app.staticTexts["Imported drill"].exists)
        capture("ie-15-tools", app: app)

        app.tabBars.buttons["Settings"].tap()
        if !undo.waitForExistence(timeout: 3) { app.buttons["back-link"].firstMatch.tap() }
        let confirm = app.buttons["Undo import"].firstMatch
        XCTAssertTrue(tap(undo, until: confirm), "Undo did not ask first")
        confirm.tap()
        XCTAssertTrue(waitForGone(undo, timeout: 10), "Undo is still offered")
        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(waitForGone(tool, timeout: 10), "Undo left the imported tool")

        // One backup for everything, then a file of its own for one category.
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(tap(importRow, until: run), "The Import screen did not open again")
        let backup = app.buttons["choose-backup"]
        XCTAssertTrue(scrollTo(backup, in: app), "No row for one backup file")
        backup.tap()
        let makers = app.buttons["pick-manufacturers"]
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Sample-backup.json'")).firstMatch.waitForExistence(timeout: 10), "The backup's name does not show")
        app.swipeDown()
        XCTAssertTrue(makers.waitForExistence(timeout: 5), "The backup did not fill Manufacturers")
        XCTAssertEqual(run.label, "Import 2 changes")
        XCTAssertTrue(tap(app.buttons["choose-tools"], until: app.buttons["pick-tools"]), "My Tools did not take its file with a backup")
        XCTAssertEqual(run.label, "Import 4 changes")
        capture("ic-4-backup", app: app)
        XCTAssertTrue(tap(app.buttons["open-tools"], until: app.buttons["file-remove"]), "My Tools does not show its file")
        capture("ic-3-category", app: app)
        XCTAssertTrue(tap(app.buttons["file-remove"], until: app.buttons["choose-tools"]), "Removing the file did not empty My Tools")
        XCTAssertEqual(run.label, "Import 2 changes")
        app.buttons["import-cancel"].tap()
    }

    func testNXShortcutsAddEditDelete() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        let tab = app.tabBars.buttons["Library"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        let row = app.buttons["library-nxShortcuts"]
        XCTAssertTrue(scrollTo(row, in: app), "No NX Shortcuts on the Library list")
        let save = app.buttons["nx-row-Save"]
        XCTAssertTrue(tap(row, until: save), "NX Shortcuts did not open with the defaults")
        capture("nx-1-list", app: app)

        // Search by keys.
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("ctrl+b")
        XCTAssertTrue(app.buttons["nx-row-Hide"].waitForExistence(timeout: 5), "Search did not find Ctrl+B")
        capture("nx-2-search", app: app)
        endSearch(app)

        // Add one.
        app.buttons["nx-add"].tap()
        let keys = app.textFields["nx-keys"]
        XCTAssertTrue(keys.waitForExistence(timeout: 5), "No new shortcut form")
        XCTAssertFalse(app.buttons["nx-save"].isEnabled, "Save should wait for keys and a command")
        keys.tap()
        keys.typeText("Ctrl+Shift+E")
        let command = app.textFields["nx-command"]
        command.tap()
        command.typeText("Export Parasolid")
        capture("nx-3-new", app: app)
        app.buttons["nx-save"].tap()
        let added = app.buttons["nx-row-Export Parasolid"]
        XCTAssertTrue(scrollTo(added, in: app), "The new shortcut is not on the list")

        // Edit it.
        added.tap()
        let editCommand = app.textFields["nx-command"]
        XCTAssertTrue(editCommand.waitForExistence(timeout: 5), "No edit form")
        replaceText(editCommand, "Export STEP")
        capture("nx-4-edit", app: app)
        app.buttons["nx-save"].tap()
        let renamed = app.buttons["nx-row-Export STEP"]
        XCTAssertTrue(scrollTo(renamed, in: app), "The edit was not saved")

        // Delete it from the edit screen.
        renamed.tap()
        let delete = app.buttons["nx-delete"]
        XCTAssertTrue(scrollTo(delete, in: app), "No delete button")
        delete.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(waitForGone(renamed, timeout: 5), "The shortcut was not deleted")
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
        addTool("endMill", in: app)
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
        // No hidden decimals: the filled-in FPT is the 4 decimals shown, so IPM = 7639 × 4 × 0.0041.
        XCTAssertEqual(app.textFields["field-FPT"].value as? String, "0.0041")
        XCTAssertEqual(app.textFields["field-IPM"].value as? String, "125.28")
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

    /// One material saved for two operations on an end mill, then used on Speed & Feed.
    func testMaterialOperations() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        goToLibrary("tools", in: app)
        addTool("endMill", in: app)
        clearAndType(app.textFields["tool-name"], "Half carbide", in: app)
        clearAndType(app.textFields["field-Diameter"], "0.5", in: app)
        hideKeyboard(app)
        let addMaterial = app.buttons["add-material"]
        XCTAssertTrue(tap(app.buttons["save-tool"], until: addMaterial), "The tool was not saved")
        let doc = app.textFields["field-DOC"]
        let woc = app.textFields["field-WOC"]

        for (operation, depth, width) in [("Facing", "0.0500", "0.3500"), ("Slot", "0.2500", "0.5000")] {
            XCTAssertTrue(tap(addMaterial, until: app.buttons["material-choose"]))
            app.buttons["material-choose"].tap()
            let aluminum = app.buttons["pick-material-al-6061"]
            XCTAssertTrue(aluminum.waitForExistence(timeout: 5))
            aluminum.tap()
            pickMaterialOperation(operation, in: app)
            if operation == "Slot" { pickFromForm("material-machine", "TRM20", in: app) }
            capture("op-1-form-\(operation)", app: app)
            XCTAssertTrue(scrollTo(woc, in: app), "No WOC")
            XCTAssertEqual(doc.value as? String, depth, "\(operation) DOC")
            XCTAssertEqual(woc.value as? String, width, "\(operation) WOC")
            XCTAssertTrue(tap(app.buttons["save-material"], until: addMaterial), "The material was not saved")
        }
        let facing = app.buttons["tool-material-Aluminum 6061-T6 · Facing"]
        let slot = app.buttons["tool-material-Aluminum 6061-T6 · Slot · TRM20"]
        XCTAssertTrue(facing.waitForExistence(timeout: 5), "No Facing row")
        XCTAssertTrue(slot.exists, "No Slot row")
        capture("op-2-tool-page", app: app)

        // Typed numbers are kept when the operation changes.
        XCTAssertTrue(tap(slot, until: app.textFields["field-SFM"]))
        replaceText(app.textFields["field-SFM"], "2000")
        hideKeyboard(app)
        app.buttons["calc-SFM"].tap()
        // 15,279 RPM is past the TRM20's 10,000: one tap holds it there.
        let hold = app.buttons["material-use-max-rpm"]
        XCTAssertTrue(hold.waitForExistence(timeout: 5), "No warning past the machine's max RPM")
        XCTAssertTrue(app.staticTexts["RPM 15,279, TRM20 max 10,000"].exists, "The red line does not show the numbers")
        capture("op-3-over-max", app: app)
        hold.tap()
        XCTAssertTrue(waitForGone(hold, timeout: 5), "The RPM was not held at the machine's max")
        XCTAssertEqual(app.textFields["field-RPM"].value as? String, "10000")
        XCTAssertTrue(app.staticTexts["RPM held at 10,000, calculated 15,279"].exists, "The calculated RPM is not shown after holding")
        capture("op-3-held", app: app)
        pickMaterialOperation("Adaptive", in: app)
        XCTAssertTrue(app.staticTexts["material-kept-numbers"].waitForExistence(timeout: 5), "No note that the numbers were kept")
        XCTAssertEqual(app.textFields["field-SFM"].value as? String, "1309.0")
        capture("op-3-kept-numbers", app: app)
        app.buttons["Cancel"].firstMatch.tap()

        // Copy the Slot to the Makino: the same numbers, a new row.
        XCTAssertTrue(tap(slot, until: app.textFields["field-SFM"]))
        let copy = app.buttons["material-copy"]
        for _ in 0..<6 where !(copy.exists && copy.isHittable) { app.swipeUp() }
        capture("op-7-copy-button", app: app)
        copy.tap()
        XCTAssertTrue(app.navigationBars["Copy material"].waitForExistence(timeout: 10), "The copy did not open")
        XCTAssertFalse(app.buttons["save-material"].isEnabled, "An unchanged copy should not save")
        pickFromForm("material-machine", "Makino F5", in: app)
        capture("op-8-copy-form", app: app)
        XCTAssertTrue(tap(app.buttons["save-material"], until: app.buttons["tool-material-Aluminum 6061-T6 · Slot · Makino F5"]), "The copy was not saved")
        XCTAssertTrue(slot.exists, "The original is gone")
        capture("op-9-after-copy", app: app)

        // Speed & Feed starts with the first saved material and names its operation.
        let open = app.buttons["tool-open-speed-feed"]
        XCTAssertTrue(scrollTo(open, in: app), "No Open in Speed & Feed button")
        open.tap()
        let chip = app.buttons["sf-chip-material"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "Speed & Feed did not open")
        XCTAssertTrue(chip.label.contains("Facing"), "The Material button does not name the operation (\(chip.label))")
        chip.tap()
        let picker = app.descendants(matching: .any)["sf-material"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "No material picker")
        picker.tap()
        let slotItem = app.buttons["Aluminum 6061-T6 · Slot · TRM20"].firstMatch
        XCTAssertTrue(slotItem.waitForExistence(timeout: 5), "No Slot in the material picker")
        capture("op-4-speed-feed-picker", app: app)
        slotItem.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'sf-chip-material' AND label CONTAINS 'Slot'")).firstMatch.waitForExistence(timeout: 5), "Slot was not picked")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'sf-chip-machine' AND label CONTAINS 'TRM20'")).firstMatch.waitForExistence(timeout: 5), "The material's machine was not picked")
        capture("op-5-speed-feed-machine", app: app)
    }

    /// Typed numbers on Speed & Feed become a new tool, then a second save replaces them.
    func testSaveToTool() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        app.tabBars.buttons["CNC"].tap()
        let section = app.buttons["cnc-speedFeed"]
        XCTAssertTrue(section.waitForExistence(timeout: 5), "No Speed & Feed on CNC")
        section.tap()
        clearAndType(app.textFields["field-Diameter"], "0.5", in: app)
        clearAndType(app.textFields["field-Flutes"], "4", in: app)
        clearAndType(app.textFields["field-Surface speed"], "1000", in: app)
        clearAndType(app.textFields["field-Chip load"], "0.004", in: app)
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].firstMatch.tap() }

        let save = app.buttons["sf-save-to-tool"]
        XCTAssertTrue(scrollTo(save, in: app), "No Save to tool button")
        let confirm = app.buttons["save-tool-confirm"]
        XCTAssertTrue(tap(save, until: confirm), "Save to tool did not open")
        XCTAssertFalse(confirm.isEnabled, "It should ask for a material first")
        let material = app.textFields["save-tool-material"]
        material.tap()
        material.typeText("6061")
        hideKeyboard(app)
        pickFromForm("save-tool-operation", "Facing", in: app)
        capture("save-1-new-tool", app: app)
        XCTAssertEqual(confirm.label, "Save")
        confirm.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'sf-chip-material' AND label CONTAINS 'Facing'")).firstMatch.waitForExistence(timeout: 10), "The saved material was not picked")
        XCTAssertEqual(app.staticTexts["sf-tile-rpm"].label, "7,639")
        capture("save-2-saved", app: app)

        // A new speed for the same material and operation replaces the old one.
        let speed = app.textFields["field-Surface speed"]
        XCTAssertTrue(scrollTo(speed, in: app), "No Surface speed")
        typeNumber(speed, "800", shows: "800", in: app)
        XCTAssertTrue(scrollTo(save, in: app), "No Save to tool button")
        XCTAssertTrue(tap(save, until: confirm), "Save to tool did not open again")
        XCTAssertEqual(confirm.label, "Replace")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '1000' AND label CONTAINS '800'")).firstMatch.waitForExistence(timeout: 5), "Old and new speeds are not side by side")
        capture("save-3-replace", app: app)
        confirm.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "identifier == 'sf-tile-rpm' AND label == '6,112'")).firstMatch.waitForExistence(timeout: 10), "The new speed is not in use")

        // One tool with one material in My Tools.
        goToLibrary("tools", in: app)
        XCTAssertTrue(app.staticTexts["0.5 in end mill"].waitForExistence(timeout: 5), "The new tool is not in My Tools")
        capture("save-4-my-tools", app: app)
    }

    /// Opens the Operation drop-down on the material form and picks one.
    private func pickMaterialOperation(_ name: String, in app: XCUIApplication) {
        pickFromForm("material-operation", name, in: app)
    }

    private func pickFromForm(_ identifier: String, _ name: String, in app: XCUIApplication) {
        let menu = app.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "No \(identifier) on the material form")
        menu.tap()
        let item = app.buttons[name].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "No \(name) in the \(identifier) list")
        item.tap()
    }

    func testMachineAndFeedFitsMachine() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()

        // A 1/2 in carbide end mill with 6061 from the Materials list: 7,639 RPM free.
        goToLibrary("tools", in: app)
        addTool("endMill", in: app)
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

        // Speed & Feed: Mill, pick the tool from the Tool button; its only material is picked for it.
        app.tabBars.buttons["CNC"].tap()
        let section = app.buttons["cnc-speedFeed"]
        XCTAssertTrue(section.waitForExistence(timeout: 5), "No Speed & Feed on CNC")
        section.tap()
        let toolChip = app.buttons["sf-chip-tool"]
        XCTAssertTrue(toolChip.waitForExistence(timeout: 5), "No Tool button")
        XCTAssertFalse(app.buttons["sf-tool"].exists, "The tool part should start folded")
        toolChip.tap()
        let toolPicker = app.buttons["sf-tool"]
        XCTAssertTrue(toolPicker.waitForExistence(timeout: 5), "No tool picker")
        toolPicker.tap()
        let half = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Half carbide'")).firstMatch
        XCTAssertTrue(half.waitForExistence(timeout: 5), "The tool is not in the picker")
        half.tap()
        XCTAssertTrue(toolChip.waitForExistence(timeout: 5))
        toolChip.tap()

        // 7,639 RPM is past the 6,000 RPM machine: shown red, not changed.
        let rpmTile = app.staticTexts["sf-tile-rpm"]
        XCTAssertTrue(rpmTile.waitForExistence(timeout: 5), "No RPM tile")
        XCTAssertEqual(rpmTile.label, "7,639")
        let capacity = app.descendants(matching: .any)["sf-capacity"].firstMatch
        XCTAssertTrue(capacity.waitForExistence(timeout: 5), "No capacity card")
        capture("19-machine-feed", app: app)

        // Fit to machine holds it at 6,000.
        app.buttons["sf-fit"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "identifier == 'sf-tile-rpm' AND label == '6,000'")).firstMatch.waitForExistence(timeout: 5),
                      "Fit to machine did not hold RPM at 6,000 (\(rpmTile.label))")
        XCTAssertTrue(app.descendants(matching: .any)["sf-fitted"].firstMatch.exists, "No fitted note")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'calculated 7,639'")).firstMatch.exists, "The fitted note does not show the calculated RPM")
        capture("op-6-fitted", app: app)

        // Type an RPM; the put-back button lights up and puts it back.
        let rpm = app.textFields["field-RPM"]
        XCTAssertTrue(scrollTo(rpm, in: app), "No RPM field")
        replaceText(rpm, "5000")
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].firstMatch.tap() }
        let putBack = app.buttons["reset-rpm"]
        XCTAssertTrue(putBack.isEnabled, "The put-back button should light up after typing")
        putBack.tap()
        XCTAssertEqual(rpm.value as? String, "6000")

        // Every title opens its info card.
        let info = app.buttons["info-RPM"].firstMatch
        XCTAssertTrue(scrollTo(info, in: app), "No RPM info button")
        info.tap()
        XCTAssertTrue(app.staticTexts["info-sheet-title"].waitForExistence(timeout: 5), "No info card")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '× 12 ÷ (3.1416 × 0.5000) = 7,639'")).firstMatch.exists, "No numbers on the info card")
        app.buttons["info-done"].tap()
    }

    /// The pictured Speed & Feed screens, each saved as a screenshot named like the picture.
    func testSpeedFeedScreens() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        app.tabBars.buttons["CNC"].tap()
        let section = app.buttons["cnc-speedFeed"]
        XCTAssertTrue(section.waitForExistence(timeout: 5), "No Speed & Feed on CNC")
        section.tap()

        // 1. Mill, nothing picked: type the numbers.
        let diameter = app.textFields["field-Diameter"]
        XCTAssertTrue(diameter.waitForExistence(timeout: 5), "No Diameter field")
        clearAndType(diameter, "0.5", in: app)
        clearAndType(app.textFields["field-Flutes"], "4", in: app)
        clearAndType(app.textFields["field-Surface speed"], "1000", in: app)
        clearAndType(app.textFields["field-Chip load"], "0.004", in: app)
        hideKeyboard(app)
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].firstMatch.tap() }
        let rpmTile = app.staticTexts["sf-tile-rpm"]
        // The tiles sit near the top; scroll back up to read them.
        func rpmShown() -> String {
            for _ in 0..<8 where !(rpmTile.exists && rpmTile.isHittable) {
                app.collectionViews.firstMatch.swipeDown()
            }
            return rpmTile.label
        }
        XCTAssertEqual(rpmShown(), "7,639")
        XCTAssertEqual(app.staticTexts["sf-tile-feed"].label, "122.2")
        app.collectionViews.firstMatch.swipeDown()
        capture("sf-1-mill-typed", app: app)

        // 2. The Machine button lists mills only.
        app.buttons["sf-chip-machine"].tap()
        XCTAssertTrue(app.buttons["sf-machine-Makino F5"].waitForExistence(timeout: 5), "No Makino under Mill")
        XCTAssertFalse(app.buttons["sf-machine-TRL16"].exists, "A lathe is listed under Mill")
        capture("sf-2-mill-machines", app: app)

        // 3. TRM20 (10,000 RPM) with a 1/4 in, 3 flute end mill: red.
        app.buttons["sf-machine-TRM20"].tap()
        app.buttons["sf-chip-machine"].tap()
        XCTAssertTrue(scrollTo(diameter, in: app), "No Diameter field")
        typeNumber(diameter, "0.25", shows: "0.2500", in: app)
        typeNumber(app.textFields["field-Flutes"], "3", shows: "3", in: app)
        XCTAssertEqual(rpmShown(), "15,279")
        XCTAssertTrue(app.descendants(matching: .any)["sf-capacity"].firstMatch.waitForExistence(timeout: 5), "No red capacity card")
        app.collectionViews.firstMatch.swipeDown()
        capture("sf-3-over-machine", app: app)

        // 4. Tap: imperial thread, pick 1/4-20 UNC.
        pickOperation("Tap", in: app)
        let size = app.buttons["sf-thread-size"]
        XCTAssertTrue(scrollTo(size, in: app), "No thread size")
        size.tap()
        let quarter = app.buttons["1/4-20 UNC"]
        XCTAssertTrue(quarter.waitForExistence(timeout: 5), "No 1/4-20 UNC size")
        quarter.tap()
        XCTAssertEqual(app.textFields["field-Pitch"].value as? String, "0.0500")
        XCTAssertTrue(scrollTo(app.textFields["field-Tap drill"], in: app), "No Tap drill field")
        XCTAssertEqual(app.textFields["field-Tap drill"].value as? String, "0.2013")
        let speed = app.textFields["field-Surface speed"]
        XCTAssertTrue(scrollTo(speed, in: app), "No Surface speed field")
        clearAndType(speed, "60", in: app)
        hideKeyboard(app)
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].firstMatch.tap() }
        XCTAssertEqual(rpmShown(), "917")
        XCTAssertTrue(scrollTo(app.textFields["field-Pitch"], in: app))
        capture("sf-4-tap-imperial", app: app)

        // 5. Metric thread: M10 × 1.5.
        let metric = app.segmentedControls["sf-thread-standard"].buttons["Metric"]
        XCTAssertTrue(scrollTo(metric, in: app), "No Imperial | Metric switch")
        metric.tap()
        XCTAssertTrue(scrollTo(size, in: app), "No thread size")
        size.tap()
        let m10 = app.buttons["M10 × 1.5"]
        XCTAssertTrue(m10.waitForExistence(timeout: 5), "No M10 × 1.5 size")
        m10.tap()
        XCTAssertEqual(app.textFields["field-Pitch"].value as? String, "1.500")
        XCTAssertTrue(scrollTo(app.textFields["field-Tap drill"], in: app), "No Tap drill field")
        XCTAssertEqual(app.textFields["field-Tap drill"].value as? String, "8.539")
        capture("sf-5-tap-metric", app: app)

        // 6. Lathe: TRL16 only; a 1/2-13 thread.
        let kindButton = app.buttons["sf-kind"]
        XCTAssertTrue(kindButton.waitForExistence(timeout: 5), "No Machine type button")
        kindButton.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'sf-kind' AND value == 'Lathe'")).firstMatch.waitForExistence(timeout: 5), "Machine type did not switch to Lathe")
        app.buttons["sf-chip-machine"].tap()
        XCTAssertTrue(app.buttons["sf-machine-TRL16"].waitForExistence(timeout: 5), "No TRL16 under Lathe")
        XCTAssertFalse(app.buttons["sf-machine-Makino F5"].exists, "A mill is listed under Lathe")
        app.buttons["sf-machine-TRL16"].tap()
        app.buttons["sf-chip-machine"].tap()
        pickOperation("Turn", in: app)
        let part = app.textFields["field-Part diameter"]
        XCTAssertTrue(scrollTo(part, in: app), "No Part diameter")
        clearAndType(part, "0.5", in: app)
        clearAndType(app.textFields["field-Surface speed"], "600", in: app)
        clearAndType(app.textFields["field-Feed/rev"], "0.008", in: app)
        hideKeyboard(app)
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].firstMatch.tap() }
        XCTAssertEqual(rpmShown(), "4,584")
        app.collectionViews.firstMatch.swipeDown()
        capture("sf-6-lathe-over", app: app)
        app.buttons["sf-fit"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "identifier == 'sf-tile-rpm' AND label == '4,000'")).firstMatch.waitForExistence(timeout: 5), "Lathe fit did not hold 4,000")

        pickOperation("Thread", in: app)
        let imperial = app.segmentedControls["sf-thread-standard"].buttons["Imperial"]
        XCTAssertTrue(scrollTo(imperial, in: app), "No Imperial | Metric switch on the lathe")
        imperial.tap()
        XCTAssertTrue(scrollTo(size, in: app), "No thread size on the lathe")
        size.tap()
        let half = app.buttons["1/2-13 UNC"]
        XCTAssertTrue(half.waitForExistence(timeout: 5), "No 1/2-13 UNC size")
        half.tap()
        XCTAssertEqual(app.textFields["field-Pitch"].value as? String, "0.0769")
        XCTAssertTrue(scrollTo(app.textFields["field-Minor dia"], in: app), "No Minor dia field")
        XCTAssertEqual(app.textFields["field-Thread depth"].value as? String, "0.0472")
        XCTAssertEqual(app.textFields["field-Minor dia"].value as? String, "0.4056")
        capture("sf-7-lathe-thread", app: app)

        // 7. An info card.
        app.collectionViews.firstMatch.swipeDown()
        let info = app.buttons["info-RPM"].firstMatch
        XCTAssertTrue(scrollTo(info, in: app), "No RPM info")
        info.tap()
        XCTAssertTrue(app.staticTexts["info-sheet-title"].waitForExistence(timeout: 5), "No info card")
        capture("sf-8-info-rpm", app: app)
        app.buttons["info-done"].tap()
    }

    /// Opens every screen drawn in the v4 layout pictures and saves a screenshot of each, named like the picture,
    /// so the build can be compared side by side with the pictures.
    func testLayoutScreens() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        XCTAssertTrue(app.buttons["library-tools"].waitForExistence(timeout: 10))

        // A starred 1/2" 4 flute carbide end mill in 6061, like the pictures.
        goToLibrary("tools", in: app)
        addTool("endMill", in: app)
        let name = app.textFields["tool-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        clearAndType(name, "1/2\" 4FL end mill", in: app)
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
        app.buttons["tool-favorite"].tap()
        capture("v4-library-4-tool", app: app)
        XCTAssertTrue(tap(app.navigationBars.buttons["My Tools"], until: app.buttons["add-tool"]))
        capture("v4-library-2-my-tools", app: app)
        app.buttons["library-more"].tap()
        XCTAssertTrue(app.buttons["Size"].waitForExistence(timeout: 5))
        capture("v4-library-3-my-tools-menu", app: app)
        app.buttons["Name"].tap()

        app.tabBars.buttons["Library"].tap()
        goToLibrary("tools", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["library-materials"].waitForExistence(timeout: 5))
        capture("v4-library-1-library", app: app)

        goToLibrary("materials", in: app)
        capture("v4-library-5-materials", app: app)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Aluminum 6061-T6'")).firstMatch
        if row.waitForExistence(timeout: 5) {
            row.tap()
            sleep(1)
            capture("v4-library-6-material", app: app)
        }

        goToLibrary("machines", in: app)
        capture("v4-library2-1-machines", app: app)
        if tap(app.buttons["machine-row-Makino F5"], until: app.textFields["field-Max RPM"]) {
            capture("v4-library2-2-makino", app: app)
        }
        goToLibrary("manufacturers", in: app)
        let newMaker = app.textFields["new-manufacturer"]
        XCTAssertTrue(newMaker.waitForExistence(timeout: 5), "Manufacturers did not open from Library")
        newMaker.tap()
        newMaker.typeText("Test Maker")
        app.buttons["add-manufacturer"].tap()
        XCTAssertTrue(app.staticTexts["Test Maker"].waitForExistence(timeout: 5), "The new manufacturer is not on the list")
        hideKeyboard(app)
        capture("v4-library2-5-manufacturers", app: app)
        // Its ⋯ menu starts the export with only this list picked.
        let exportMakers = app.buttons["Export list"]
        XCTAssertTrue(tap(app.buttons["manufacturers-more"], until: exportMakers), "No Export list in the menu")
        XCTAssertTrue(app.buttons["Import list"].exists)
        capture("v4-library2-6-manufacturers-menu", app: app)
        exportMakers.tap()
        let runExport = app.buttons["export-run"]
        XCTAssertTrue(runExport.waitForExistence(timeout: 10), "The Export screen did not open")
        XCTAssertEqual(runExport.label, "Export 1 category")
        app.buttons["export-close"].tap()
        XCTAssertTrue(waitForGone(runExport, timeout: 5), "The Export screen did not close")
        goToLibrary("tapChart", in: app)
        capture("v4-library2-3-tap-chart", app: app)
        goToLibrary("drillChart", in: app)
        capture("v4-library2-4-drill-chart", app: app)

        // CNC.
        app.tabBars.buttons["CNC"].tap()
        XCTAssertTrue(app.buttons["cnc-speedFeed"].waitForExistence(timeout: 5))
        capture("v4-cnc-1-cnc", app: app)
        app.buttons["cnc-speedFeed"].tap()
        let toolChip = app.buttons["sf-chip-tool"]
        if toolChip.waitForExistence(timeout: 5) {
            toolChip.tap()
            let toolPicker = app.buttons["sf-tool"]
            if toolPicker.waitForExistence(timeout: 5) {
                toolPicker.tap()
                let half = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '1/2'")).firstMatch
                if half.waitForExistence(timeout: 5) { half.tap() }
            }
            if toolChip.waitForExistence(timeout: 5) { toolChip.tap() }
        }
        sleep(1)
        capture("v4-cnc-2-speed-feed", app: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(tap(app.buttons["cnc-gcode"], until: app.buttons["machine-MakinoF5"]))
        capture("v4-cnc-3-gcode", app: app)
        XCTAssertTrue(tap(app.buttons["machine-MakinoF5"], until: app.segmentedControls["codes-filter"].buttons["G"]))
        app.segmentedControls["codes-filter"].buttons["G"].tap()
        XCTAssertTrue(app.buttons["code-row-G0"].waitForExistence(timeout: 5))
        capture("v4-cnc-4-makino", app: app)
        app.buttons["codes-options"].tap()
        XCTAssertTrue(app.buttons["Favorites only"].firstMatch.waitForExistence(timeout: 5))
        capture("v4-cnc-5-makino-menu", app: app)
        app.buttons["Favorites only"].firstMatch.tap()
        app.buttons["codes-options"].tap()
        app.buttons["Favorites only"].firstMatch.tap()
        let g83 = app.buttons["code-row-G83"]
        if scrollTo(g83, in: app), tap(g83, until: app.staticTexts["code-detail-code"]) {
            capture("v4-cnc-6-g83", app: app)
            _ = tap(app.navigationBars.buttons.element(boundBy: 0), until: app.buttons["codes-options"])
        }
        tapTab("codes-filter", "Macro", in: app)
        // The laser call is far down the Probe tab, so search for it: dragging through a long list can stall a slow simulator.
        let codeSearch = app.searchFields.firstMatch
        XCTAssertTrue(codeSearch.waitForExistence(timeout: 5), "No search bar on the Makino codes")
        codeSearch.tap()
        codeSearch.typeText("G65 P9862 B3")
        let laser = app.buttons["code-row-G65 P9862 B3"]
        XCTAssertTrue(tap(laser, until: app.staticTexts["code-detail-code"]), "The laser call did not open from search")
        capture("v4-cnc2-3-macro-detail", app: app)
        XCTAssertTrue(tap(app.navigationBars.buttons.element(boundBy: 0), until: laser), "Back from the laser call did not happen")
        endSearch(app)
        XCTAssertTrue(app.buttons["codes-options"].waitForExistence(timeout: 5), "Search did not close")
        tapTab("codes-filter", "G", in: app)
        _ = tap(app.navigationBars.buttons.element(boundBy: 0), until: app.buttons["machine-MilltronicsVM"])
        if tap(app.buttons["machine-MilltronicsVM"], until: app.segmentedControls["codes-filter"].buttons["Probe"]) {
            app.segmentedControls["codes-filter"].buttons["Probe"].tap()
            sleep(1)
            capture("v4-cnc2-1-milltronics", app: app)
            _ = tap(app.navigationBars.buttons.element(boundBy: 0), until: app.buttons["machine-TRL16"])
        }
        if tap(app.buttons["machine-TRL16"], until: app.segmentedControls["codes-filter"].buttons["M"]) {
            capture("v4-cnc2-2-trl16", app: app)
        }

        // Math and Comparator.
        app.tabBars.buttons["Math"].tap()
        XCTAssertTrue(app.buttons["math-triangle"].waitForExistence(timeout: 5))
        capture("v4-other-1-math", app: app)
        app.buttons["math-triangle"].tap()
        clearAndType(app.textFields["box-a"], "4", in: app)
        clearAndType(app.textFields["box-b"], "3", in: app)
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].tap() }
        capture("v4-other-2-right-triangle", app: app)
        app.tabBars.buttons["Comparator"].tap()
        XCTAssertTrue(app.buttons["comparator-circle"].waitForExistence(timeout: 5))
        capture("v4-other-3-comparator", app: app)
        app.buttons["comparator-circle"].tap()
        for (key, value) in [("p1x", "2"), ("p1y", "0.5"), ("p2x", "1"), ("p2y", "1.5"), ("p3x", "0"), ("p3y", "0.5")] {
            if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].tap() }
            clearAndType(app.textFields["box-\(key)"], value, in: app)
        }
        if app.buttons["keyboard-done"].exists { app.buttons["keyboard-done"].tap() }
        capture("v4-other-4-circle", app: app)

        // Settings.
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["settings-export"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings-manufacturers"].exists, "Manufacturers is still in Settings")
        capture("v4-other-5-settings", app: app)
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
        addTool("endMill", in: app)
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

    /// Taps + on My Tools, then the tool type in the icon sheet. The editor opens once the sheet closes.
    private func addTool(_ type: String, in app: XCUIApplication) {
        let add = app.buttons["add-tool"]
        XCTAssertTrue(add.waitForExistence(timeout: 5), "No + on My Tools")
        let tile = app.buttons["new-type-\(type)"]
        XCTAssertTrue(tap(add, until: tile), "The tool type sheet did not open")
        if !tile.isHittable { app.swipeUp() }
        tile.tap()
    }

    func testLibraryToolTypes() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        goToLibrary("tools", in: app)
        XCTAssertTrue(app.buttons["library-machine"].waitForExistence(timeout: 5), "No Machine type button on My Tools")

        // A bull nose with a corner radius and a T number.
        let add = app.buttons["add-tool"]
        XCTAssertTrue(tap(add, until: app.buttons["new-type-bullNose"]), "The tool type sheet did not open")
        XCTAssertTrue(app.buttons["new-type-tSlot"].exists, "Mill types are missing from the sheet")
        capture("lib-2-type-picker", app: app)
        app.buttons["new-type-bullNose"].tap()
        let name = app.textFields["tool-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "The editor did not open after picking a type")
        clearAndType(name, "3/8 3FL bull nose", in: app)
        clearAndType(app.textFields["tool-number"], "14", in: app)
        clearAndType(app.textFields["field-Diameter"], "0.375", in: app)
        clearAndType(app.textFields["field-Corner R"], "0.03", in: app)
        hideKeyboard(app)
        capture("lib-8-editor", app: app)
        let addMaterial = app.buttons["add-material"]
        XCTAssertTrue(tap(app.buttons["save-tool"], until: addMaterial), "The bull nose was not saved")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '0.0300 in'")).firstMatch.waitForExistence(timeout: 5), "The corner radius is not on the tool page")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Bull nose'")).firstMatch.exists, "The type is not in the tool header")
        addMaterial.tap()
        let choose = app.buttons["material-choose"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        let aluminum = app.buttons["pick-material-al-6061"]
        XCTAssertTrue(aluminum.waitForExistence(timeout: 5))
        aluminum.tap()
        XCTAssertTrue(tap(app.buttons["save-material"], until: addMaterial), "The material was not saved")
        capture("lib-4-tool-page", app: app)

        XCTAssertTrue(tap(app.navigationBars.buttons["My Tools"], until: add))
        XCTAssertTrue(app.staticTexts["3/8 3FL bull nose"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["T14"].exists, "The T number is not on the row")
        capture("lib-1-mill-list", app: app)
        app.buttons["library-type"].tap()
        let all = app.buttons["All mill tools"]
        XCTAssertTrue(all.waitForExistence(timeout: 5), "The Tool type list did not open")
        capture("lib-3-type-menu", app: app)
        all.tap()

        // Flip to Lathe: the bull nose hides, and an OD turning tool goes in with its insert and nose radius.
        app.buttons["library-machine"].tap()
        XCTAssertTrue(waitForGone(app.staticTexts["3/8 3FL bull nose"], timeout: 5), "The mill tool still shows under Lathe")
        XCTAssertTrue(tap(add, until: app.buttons["new-type-odTurn"]), "The sheet did not open on lathe types")
        app.buttons["new-type-odTurn"].tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        clearAndType(name, "CNMG 432 rougher", in: app)
        hideKeyboard(app)
        let insert = app.buttons["field-Insert"]
        XCTAssertTrue(insert.waitForExistence(timeout: 5), "No Insert choice on the OD turn tool")
        insert.tap()
        let shape = app.buttons["C 80°"]
        XCTAssertTrue(shape.waitForExistence(timeout: 5), "The insert list did not open")
        shape.tap()
        clearAndType(app.textFields["field-Nose R"], "0.0313", in: app)
        hideKeyboard(app)
        XCTAssertTrue(tap(app.buttons["save-tool"], until: addMaterial), "The lathe tool was not saved")
        XCTAssertTrue(app.staticTexts["C 80°"].waitForExistence(timeout: 5), "The insert shape is not on the tool page")
        addMaterial.tap()
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        XCTAssertTrue(aluminum.waitForExistence(timeout: 5))
        aluminum.tap()
        XCTAssertFalse(app.textFields["field-RPM"].exists, "A lathe tool's material should not ask for RPM")
        pickMaterialOperation("Finish", in: app)
        XCTAssertTrue(tap(app.buttons["save-material"], until: addMaterial), "The lathe material was not saved")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'in/rev'")).firstMatch.waitForExistence(timeout: 5), "No feed per rev on the lathe material row")
        capture("lib-5-lathe-tool", app: app)

        // Open in Speed & Feed switches it to Lathe.
        let open = app.buttons["tool-open-speed-feed"]
        XCTAssertTrue(scrollTo(open, in: app), "No Open in Speed & Feed button")
        open.tap()
        let kind = app.buttons["sf-kind"]
        XCTAssertTrue(kind.waitForExistence(timeout: 5), "Speed & Feed did not open")
        XCTAssertEqual(kind.value as? String, "Lathe")
        let materialChip = app.buttons["sf-chip-material"]
        XCTAssertTrue(materialChip.label.contains("Finish"), "The tool's saved material is not used (\(materialChip.label))")
        capture("lib-7-open-speed-feed", app: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(tap(app.navigationBars.buttons["My Tools"], until: add))
        XCTAssertTrue(app.staticTexts["CNMG 432 rougher"].waitForExistence(timeout: 5))
        capture("lib-6-lathe-list", app: app)
        // Leave My Tools on Mill for the next run.
        app.buttons["library-machine"].tap()
    }

    func testFilterToolsByManufacturer() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-uiTestResetStore"]
        app.launch()
        goToLibrary("tools", in: app)

        // An OSG end mill and an end mill with no manufacturer.
        let add = app.buttons["add-tool"]
        let name = app.textFields["tool-name"]
        let addMaterial = app.buttons["add-material"]
        for (tool, maker) in [("Half OSG", "OSG"), ("Plain half", "")] {
            addTool("endMill", in: app)
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            if !maker.isEmpty { addManufacturer(maker, in: app) }
            clearAndType(name, tool, in: app)
            clearAndType(app.textFields["field-Diameter"], "0.5", in: app)
            hideKeyboard(app)
            XCTAssertTrue(tap(app.buttons["save-tool"], until: addMaterial), "\(tool) was not saved")
            XCTAssertTrue(tap(app.navigationBars.buttons["My Tools"], until: add))
        }
        let osg = app.staticTexts["Half OSG"]
        let plain = app.staticTexts["Plain half"]
        XCTAssertTrue(osg.waitForExistence(timeout: 5))
        XCTAssertTrue(plain.exists)

        pickFromForm("library-maker", "OSG (1)", in: app)
        XCTAssertTrue(waitForGone(plain, timeout: 5), "A tool from no manufacturer still shows under OSG")
        XCTAssertTrue(osg.exists)
        capture("maker-1-osg", app: app)

        pickFromForm("library-maker", "Not set (1)", in: app)
        XCTAssertTrue(waitForGone(osg, timeout: 5), "The OSG tool still shows under Not set")
        XCTAssertTrue(plain.exists)

        // Nothing from OSG on the lathe: the empty list offers the way back.
        pickFromForm("library-maker", "OSG (1)", in: app)
        app.buttons["library-machine"].tap()
        let showAll = app.buttons["library-all-makers"]
        XCTAssertTrue(showAll.waitForExistence(timeout: 5), "No Show all manufacturers button")
        capture("maker-2-empty", app: app)
        showAll.tap()
        app.buttons["library-machine"].tap()
        XCTAssertTrue(osg.waitForExistence(timeout: 5))
        XCTAssertTrue(plain.waitForExistence(timeout: 5))
        app.buttons["library-maker"].tap()
        XCTAssertTrue(app.buttons["All manufacturers"].waitForExistence(timeout: 5))
        capture("maker-3-menu", app: app)
        app.buttons["All manufacturers"].tap()

        // Two lathe tools, then the same filter in Speed & Feed on the lathe.
        app.buttons["library-machine"].tap()
        for (tool, maker) in [("Kenna rougher", "Kennametal"), ("Plain rougher", "")] {
            addTool("odTurn", in: app)
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            if !maker.isEmpty { addManufacturer(maker, in: app) }
            clearAndType(name, tool, in: app)
            hideKeyboard(app)
            XCTAssertTrue(tap(app.buttons["save-tool"], until: addMaterial), "\(tool) was not saved")
            XCTAssertTrue(tap(app.navigationBars.buttons["My Tools"], until: add))
        }
        // Leave My Tools on Mill for the next run.
        app.buttons["library-machine"].tap()
        app.tabBars.buttons["CNC"].tap()
        let section = app.buttons["cnc-speedFeed"]
        XCTAssertTrue(section.waitForExistence(timeout: 5), "No Speed & Feed on CNC")
        section.tap()
        let kind = app.buttons["sf-kind"]
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        if kind.value as? String != "Lathe" { kind.tap() }
        let maker = app.descendants(matching: .any)["sf-lathe-manufacturer"].firstMatch
        XCTAssertTrue(tap(app.buttons["sf-chip-tool"], until: maker), "No manufacturer filter for lathe tools")
        pickFromForm("sf-lathe-manufacturer", "Kennametal", in: app)
        capture("maker-4-lathe-filter", app: app)
        let toolMenu = app.buttons["sf-lathe-tool"]
        let kenna = app.buttons["Kenna rougher (OD turn)"]
        XCTAssertTrue(tap(toolMenu, until: kenna), "The Kennametal tool is not offered")
        XCTAssertFalse(app.buttons["Plain rougher (OD turn)"].exists, "A tool from no manufacturer still shows under Kennametal")
        capture("maker-5-lathe-tools", app: app)
        kenna.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'sf-chip-tool' AND label CONTAINS 'Kenna'")).firstMatch.waitForExistence(timeout: 5), "The lathe tool was not picked")
    }

    /// Adds a manufacturer from the tool form's picker, which also picks it.
    private func addManufacturer(_ maker: String, in app: XCUIApplication) {
        app.descendants(matching: .any)["tool-manufacturer"].firstMatch.tap()
        let newMaker = app.textFields["new-manufacturer"]
        XCTAssertTrue(newMaker.waitForExistence(timeout: 5))
        newMaker.tap()
        newMaker.typeText(maker)
        app.buttons["add-manufacturer"].tap()
        XCTAssertTrue(app.textFields["tool-name"].waitForExistence(timeout: 5))
    }

    /// Drags a form slowly and holds at the end, so it moves by that much and does not coast.
    private func moveForm(from element: XCUIElement, by distance: CGFloat) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .slow, thenHoldForDuration: 0.3)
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
        // A row can exist while it is still under the floating tab bar, where a tap would hit the tab bar.
        // Speed & Feed keeps its top part pinned; a list row can slide under it and still count as hittable.
        let header = app.descendants(matching: .any)["sf-header"].firstMatch
        let found = element.waitForExistence(timeout: 2)
        // Looked up once: it searches everything on screen, and on a slow simulator it timed out when repeated after each drag.
        let hasHeader = header.exists
        func underHeader() -> Bool {
            guard hasHeader, element.exists else { return false }
            if !element.identifier.isEmpty,
               header.descendants(matching: .any).matching(identifier: element.identifier).count > 0 { return false }
            return element.frame.minY < header.frame.maxY + 2
        }
        func clear() -> Bool {
            guard element.exists, element.isHittable, !underHeader() else { return false }
            let bar = app.tabBars.firstMatch
            guard bar.exists, bar.frame.height > 0 else { return true }
            // Behind a sheet the tab bar still exists but covers nothing; without this every scroll in a sheet runs to the end.
            guard bar.buttons.firstMatch.isHittable else { return true }
            return element.frame.maxY < bar.frame.minY - 4
        }
        if found && clear() { return true }
        let list = app.collectionViews.firstMatch.exists ? app.collectionViews.firstMatch : app.tables.firstMatch
        // Short drags, so a row near the top is not scrolled past (rows off screen are not loaded).
        for _ in 0..<40 {
            // Above the visible rows (under the pinned top): drag the other way.
            let up = underHeader()
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.5 : 0.7))
            let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.75 : 0.4))
            start.press(forDuration: 0.05, thenDragTo: end)
            if clear() { return true }
        }
        if element.exists { return true }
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

    /// Replaces a filled number box, closes the keyboard, and checks what the box shows.
    /// Opens the Operation drop-down on Speed & Feed and picks a cut.
    private func pickOperation(_ name: String, in app: XCUIApplication) {
        let done = app.buttons["keyboard-done"].firstMatch
        if done.exists && done.isHittable { done.tap() }
        let menu = app.buttons["sf-operation"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "No Operation drop-down")
        menu.tap()
        let item = app.buttons[name].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "No \(name) in the Operation drop-down")
        item.tap()
    }

    private func typeNumber(_ element: XCUIElement, _ text: String, shows: String, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        let done = app.buttons["keyboard-done"].firstMatch
        if done.exists && done.isHittable { done.tap() }
        for _ in 0..<2 {
            let current = element.value as? String ?? ""
            // Tap at the right end so the cursor sits after the last digit, then delete back to empty.
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
            element.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
            element.typeText(text)
            if done.exists && done.isHittable { done.tap() } else { hideKeyboard(app) }
            if element.value as? String == shows { return }
        }
        XCTAssertEqual(element.value as? String, shows)
    }

    private func clearAndType(_ element: XCUIElement, _ text: String, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        // An open keyboard can cover the next box on a drawing, so close it first.
        let done = app.buttons["keyboard-done"].firstMatch
        if done.exists && done.isHittable { done.tap() }
        element.tap()
        element.typeText(String(repeating: XCUIKeyboardKey.rightArrow.rawValue, count: 8))
        element.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8))
        element.typeText(text)
    }

    /// Taps a gray tab (segmented control button), scrolling the list back to the top first if the tabs scrolled away.
    private func tapTab(_ control: String, _ name: String, in app: XCUIApplication) {
        let button = app.segmentedControls[control].buttons[name]
        let list = app.collectionViews.firstMatch
        for _ in 0..<40 where !(button.exists && button.isHittable) {
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No \(name) tab")
        button.tap()
    }

    /// Closes the search keyboard, then leaves search (Cancel, or the round close button on newer iOS).
    private func endSearch(_ app: XCUIApplication) {
        for key in ["search", "Search", "Suchen"] where app.keyboards.buttons[key].exists {
            app.keyboards.buttons[key].tap()
            break
        }
        for name in ["Cancel", "Close"] {
            let button = app.buttons[name].firstMatch
            if button.exists && button.isHittable {
                button.tap()
                return
            }
        }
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
