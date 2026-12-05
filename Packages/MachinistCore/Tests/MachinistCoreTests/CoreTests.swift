import XCTest
import MachinistCore

final class CoreTests: XCTestCase {
    func testExactSpeedFactorMatchesMockupEndMill() {
        let inputs = CuttingInputs(surfaceFeetPerMinute: 800, chipInches: 0.004)
        let derived = CuttingMath.derive(
            kind: .endMill,
            diameterInches: 0.5,
            flutes: 4,
            pitchInches: 0,
            inputs: inputs
        )
        XCTAssertEqual(derived.rpm, 6112)
        XCTAssertEqual(ShopFormat.rpm(derived.rpm), "6,112")
        XCTAssertEqual(ShopFormat.feed(derived.inchesPerMinute, unit: .inch), "97.79")
        XCTAssertEqual(ShopFormat.chip(0.004, unit: .inch), "0.0040")
        XCTAssertEqual(ShopFormat.surface(800, unit: .inch), "800")

        let cases: [(Double, Double, Int, String)] = [
            (250, 0.0020, 1910, "15.28"),
            (150, 0.0015, 1146, "6.88"),
            (100, 0.0010, 764, "3.06"),
        ]
        for item in cases {
            let cut = CuttingMath.derive(
                kind: .endMill,
                diameterInches: 0.5,
                flutes: 4,
                pitchInches: 0,
                inputs: CuttingInputs(surfaceFeetPerMinute: item.0, chipInches: item.1)
            )
            XCTAssertEqual(cut.rpm, item.2)
            XCTAssertEqual(ShopFormat.feed(cut.inchesPerMinute, unit: .inch), item.3)
        }
    }

    func testUsesTwelveOverPiNotTheShopRounding() {
        let exact = 800 * 12 / (Double.pi * 0.5)
        let roundedConstant = 800 * 3.82 / 0.5
        XCTAssertEqual(exact, 19200 / Double.pi, accuracy: 1e-9)
        XCTAssertNotEqual(exact, roundedConstant, accuracy: 0.1)
        XCTAssertEqual(ShopMath.wholeRPM(exact), 6112)
        XCTAssertEqual(ShopMath.wholeRPM(roundedConstant), 6112)
    }

    func testRPMRoundTrip() {
        let diameters = [0.125, 0.25, 0.5, 1.0, 6 / 25.4]
        let speeds = [100.0, 764.0, 1910.0, 6112.0, 10000.0]
        for diameter in diameters {
            for rpm in speeds {
                let sfm = ShopMath.surfaceFeetPerMinute(rpm: rpm, diameterInches: diameter)!
                let back = ShopMath.rpm(surfaceFeetPerMinute: sfm, diameterInches: diameter)!
                XCTAssertEqual(ShopMath.wholeRPM(back), Int(rpm))
            }
        }
    }

    func testMetricSpeedIsTheSameRPM() {
        let sfm = 250.0
        let inches = 0.5
        let inchRPM = ShopMath.rpm(surfaceFeetPerMinute: sfm, diameterInches: inches)!
        let smm = UnitConversion.metersPerMinute(surfaceFeetPerMinute: sfm)
        let mm = UnitConversion.millimeters(inches: inches)
        let metricRPM = smm * 1000 / (Double.pi * mm)
        XCTAssertEqual(inchRPM, metricRPM, accuracy: 1e-6)
        XCTAssertEqual(ShopFormat.surface(sfm, unit: .metric), "76.2")
        let chipMM = UnitConversion.millimeters(inches: 0.004)
        XCTAssertEqual(chipMM, 0.1016, accuracy: 1e-9)
        XCTAssertEqual(ShopFormat.chip(0.004, unit: .metric), "0.1016")
    }

    func testDrillFeedAndTapRigidFeed() {
        let drill = CuttingMath.derive(
            kind: .drill,
            diameterInches: 0.5,
            flutes: 0,
            pitchInches: 0,
            inputs: CuttingInputs(surfaceFeetPerMinute: 100, chipInches: 0.006)
        )
        XCTAssertEqual(drill.rpm, 764)
        XCTAssertEqual(drill.inchesPerMinute!, 764 * 0.006, accuracy: 1e-9)

        let tap = CuttingMath.derive(
            kind: .tap,
            diameterInches: 0.25,
            flutes: 0,
            pitchInches: 0.05,
            inputs: CuttingInputs(surfaceFeetPerMinute: 50, chipInches: 0)
        )
        XCTAssertEqual(tap.rpm, 764)
        XCTAssertEqual(tap.rigidTapInchesPerMinute!, 38.2, accuracy: 1e-9)
        XCTAssertEqual(ShopFormat.feed(tap.rigidTapInchesPerMinute, unit: .inch), "38.20")
        XCTAssertEqual(ShopFormat.length(0.05, unit: .inch), "0.050")
    }

    func testEditingOneFieldUpdatesTheLinkedField() {
        var inputs = CuttingInputs(surfaceFeetPerMinute: 800, chipInches: 0.004)
        inputs = CuttingMath.apply(
            .rpm(3000),
            kind: .endMill,
            diameterInches: 0.5,
            flutes: 4,
            pitchInches: 0,
            current: inputs
        )
        let afterRPM = CuttingMath.derive(kind: .endMill, diameterInches: 0.5, flutes: 4, pitchInches: 0, inputs: inputs)
        XCTAssertEqual(afterRPM.rpm, 3000)
        XCTAssertEqual(inputs.chipInches, 0.004, accuracy: 1e-12)
        XCTAssertEqual(afterRPM.inchesPerMinute!, 48, accuracy: 1e-9)

        inputs = CuttingMath.apply(
            .feed(24, .inch),
            kind: .endMill,
            diameterInches: 0.5,
            flutes: 4,
            pitchInches: 0,
            current: inputs
        )
        XCTAssertEqual(inputs.chipInches, 24 / (3000 * 4), accuracy: 1e-12)

        inputs = CuttingMath.apply(
            .surfaceSpeed(30, .metric),
            kind: .endMill,
            diameterInches: 0.5,
            flutes: 4,
            pitchInches: 0,
            current: inputs
        )
        XCTAssertEqual(inputs.surfaceFeetPerMinute, 30 / 0.3048, accuracy: 1e-9)
    }

    func testZeroDiameterDoesNotProduceNaN() {
        let derived = CuttingMath.derive(
            kind: .endMill,
            diameterInches: 0,
            flutes: 4,
            pitchInches: 0,
            inputs: CuttingInputs(surfaceFeetPerMinute: 100, chipInches: 0.001)
        )
        XCTAssertNil(derived.rpm)
        XCTAssertNil(derived.inchesPerMinute)
        XCTAssertFalse(String(describing: derived).contains("nan"))
    }

    func testCutAndFormDrillLinkBothWays() {
        let major = 0.25
        let pitch = 1.0 / 20.0
        let cut = ShopMath.drillDiameter(major: major, pitch: pitch, percent: 75, style: .cut)!
        XCTAssertEqual(ShopFormat.fixed(cut, fractionDigits: 4), "0.2013")
        let cutPercent = ShopMath.percentOfThread(major: major, pitch: pitch, drill: 0.201, style: .cut)!
        XCTAssertEqual(ShopFormat.percent(cutPercent), "75.4%")

        let form = ShopMath.drillDiameter(major: major, pitch: pitch, percent: 65, style: .form)!
        XCTAssertEqual(form, 0.2279, accuracy: 0.0000001)
        let formPercent = ShopMath.percentOfThread(major: major, pitch: pitch, drill: 0.2215, style: .form)!
        XCTAssertEqual(ShopFormat.percent(formPercent), "83.8%")
        XCTAssertEqual(UnitConversion.millimeters(inches: 0.2215), 5.6261, accuracy: 0.0001)
        XCTAssertEqual(ShopFormat.drillSize(0.2215, unit: .metric), "5.626")

        let back = ShopMath.drillDiameter(major: major, pitch: pitch, percent: cutPercent, style: .cut)!
        XCTAssertEqual(back, 0.201, accuracy: 1e-12)
    }

    func testMetricCutFormulaMatchesTheInchForm() {
        let major = 8.0
        let pitch = 1.25
        let mm = ShopMath.drillDiameter(major: major, pitch: pitch, percent: 75, style: .cut)!
        let inches = ShopMath.drillDiameter(
            major: major / 25.4,
            pitch: pitch / 25.4,
            percent: 75,
            style: .cut
        )! * 25.4
        XCTAssertEqual(mm, inches, accuracy: 1e-9)
        let osg = ShopMath.osgCutDrill(major: major, pitch: pitch, percent: 75)!
        XCTAssertEqual(mm, osg, accuracy: 0.0002)
    }

    func testShippedChartMatchesIndependentFixture() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/expected_chart.json")
        let data = try Data(contentsOf: url)
        let fixture = try JSONDecoder().decode(ExpectedChart.self, from: data)
        let rows = TapChart.shippedRows()
        XCTAssertEqual(rows.count, fixture.rows.count)
        XCTAssertEqual(rows.count, 128)
        let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        for expected in fixture.rows {
            guard let row = byID[expected.id] else {
                XCTFail("Missing row \(expected.id)")
                continue
            }
            XCTAssertEqual(row.designation, expected.designation, expected.id)
            XCTAssertEqual(row.series.rawValue, expected.series, expected.id)
            XCTAssertEqual(row.style.rawValue, expected.style, expected.id)
            XCTAssertEqual(row.calculatedHoleInches, expected.calcInches, accuracy: 1e-8, expected.id)
            XCTAssertEqual(row.drill.name, expected.drillName, expected.id)
            XCTAssertEqual(row.drill.inches, expected.drillInches, accuracy: 1e-8, expected.id)
            XCTAssertEqual(row.actualPercent, expected.actualPercent, accuracy: 1e-6, expected.id)
        }
    }

    func testMockupChartRows() {
        let rows = TapChart.shippedRows().filter { $0.style == .cut && $0.series == .unc }
        func row(_ designation: String) -> TapChartRow {
            rows.first { $0.designation == designation }!
        }
        let expected: [(String, String, String, String)] = [
            ("#4-40 UNC", "0.0876", "#43", "70.8%"),
            ("#6-32 UNC", "0.1076", "#36", "77.6%"),
            ("#8-32 UNC", "0.1336", "#29", "69.0%"),
            ("#10-24 UNC", "0.1494", "#25", "74.8%"),
            ("1/4-20 UNC", "0.2013", "#7", "75.4%"),
            ("5/16-18 UNC", "0.2584", "F", "76.9%"),
            ("3/8-16 UNC", "0.3141", "5/16", "77.0%"),
            ("7/16-14 UNC", "0.3679", "U", "74.9%"),
            ("1/2-13 UNC", "0.4251", "27/64", "78.2%"),
            ("5/8-11 UNC", "0.5364", "17/32", "79.4%"),
            ("3/4-10 UNC", "0.6526", "21/32", "72.2%"),
        ]
        for item in expected {
            let found = row(item.0)
            XCTAssertEqual(ShopFormat.calculatedHole(found.calculatedHoleInches, metric: false), item.1, item.0)
            XCTAssertEqual(found.drill.name, item.2, item.0)
            XCTAssertEqual(ShopFormat.percent(found.actualPercent), item.3, item.0)
        }
    }

    func testOSGPrinted75PercentDiameters() {
        let osg: [(String, Double)] = [
            ("#4-40 UNC", 0.0876), ("#5-40 UNC", 0.1006), ("#6-32 UNC", 0.1076),
            ("#8-32 UNC", 0.1336), ("#10-24 UNC", 0.1494), ("#12-24 UNC", 0.1754),
            ("1/4-20 UNC", 0.2013), ("5/16-18 UNC", 0.2584), ("3/8-16 UNC", 0.3141),
            ("7/16-14 UNC", 0.3679), ("1/2-13 UNC", 0.4251), ("9/16-12 UNC", 0.4813),
            ("5/8-11 UNC", 0.5364), ("3/4-10 UNC", 0.6526), ("7/8-9 UNC", 0.7668),
            ("1-8 UNC", 0.8782),
            ("#4-48 UNF", 0.0917), ("#5-44 UNF", 0.1029), ("#6-40 UNF", 0.1136),
            ("#8-36 UNF", 0.1369), ("#10-32 UNF", 0.1596), ("#12-28 UNF", 0.1812),
            ("1/4-28 UNF", 0.2152), ("5/16-24 UNF", 0.2719), ("3/8-24 UNF", 0.3344),
            ("7/16-20 UNF", 0.3888), ("1/2-20 UNF", 0.4513), ("9/16-18 UNF", 0.5084),
            ("5/8-18 UNF", 0.5709), ("3/4-16 UNF", 0.6891), ("7/8-14 UNF", 0.8054),
            ("1-12 UNF", 0.9188),
        ]
        let rows = TapChart.shippedRows().filter { $0.style == .cut }
        for item in osg {
            let row = rows.first { $0.designation == item.0 }!
            if item.0 == "7/8-9 UNC" {
                XCTAssertEqual(ShopFormat.fixed(row.calculatedHoleInches, fractionDigits: 4), "0.7667")
                XCTAssertEqual(row.calculatedHoleInches, item.1, accuracy: 0.00006)
            } else {
                XCTAssertEqual(ShopFormat.fixed(row.calculatedHoleInches, fractionDigits: 4), ShopFormat.fixed(item.1, fractionDigits: 4), item.0)
            }
            let pitch = row.pitchInches
            let osgHole = row.majorInches - 0.01299 * 75 / (1 / pitch)
            XCTAssertEqual(row.calculatedHoleInches, osgHole, accuracy: 0.00005, item.0)
        }
    }

    func testPublishedCutDrillsThatAgree() {
        let agreed = [
            "#6-32 UNC": "#36", "#8-32 UNC": "#29", "#10-24 UNC": "#25",
            "1/4-20 UNC": "#7", "5/16-18 UNC": "F", "3/8-16 UNC": "5/16",
            "7/16-14 UNC": "U", "1/2-13 UNC": "27/64", "5/8-11 UNC": "17/32",
            "5/16-24 UNF": "I", "1/2-20 UNF": "29/64", "M6 × 1": "5 mm",
            "M8 × 1.25": "6.8 mm", "M10 × 1.5": "8.5 mm", "M3 × 0.5": "2.5 mm",
            "M3.5 × 0.6": "2.9 mm", "M8 × 1": "7 mm", "M12 × 1.5": "10.5 mm",
        ]
        let rows = Dictionary(uniqueKeysWithValues: TapChart.shippedRows().filter { $0.style == .cut }.map { ($0.designation, $0) })
        for (designation, drill) in agreed {
            XCTAssertEqual(rows[designation]?.drill.name, drill, designation)
            let row = rows[designation]!
            let computed = ShopMath.percentOfThread(
                major: row.majorInches,
                pitch: row.pitchInches,
                drill: row.drill.inches,
                style: .cut
            )
            XCTAssertEqual(row.actualPercent, computed ?? -1, accuracy: 1e-9, designation)
        }
    }

    func testPublishedDrillsAndComputedPercents() {
        let rows = Dictionary(uniqueKeysWithValues: TapChart.shippedRows().map { ($0.id, $0) })
        XCTAssertEqual(rows.count, 128)
        XCTAssertTrue(rows.values.allSatisfy { !$0.drillPinned })

        let m12 = rows["mc-cut-M12x1.75"]!
        XCTAssertEqual(m12.drill.name, "10.2 mm")
        XCTAssertEqual(ShopFormat.percent(m12.actualPercent), "79.2%")
        XCTAssertEqual(m12.calculatedHoleInches * 25.4, 10.295, accuracy: 0.001)

        let m25 = rows["mc-cut-M2.5x0.45"]!
        XCTAssertEqual(m25.drill.name, "2.05 mm")
        XCTAssertEqual(ShopFormat.percent(m25.actualPercent), "77.0%")

        let m8 = rows["mc-cut-M8x1.25"]!
        XCTAssertEqual(m8.drill.name, "6.8 mm")
        XCTAssertEqual(ShopFormat.percent(m8.actualPercent), "73.9%")

        let fine = rows["mf-cut-M10x1.25"]!
        XCTAssertEqual(fine.drill.name, "8.75 mm")
        XCTAssertEqual(ShopFormat.percent(fine.actualPercent), "77.0%")
        XCTAssertEqual(rows["mf-cut-M12x1.25"]?.drill.name, "10.75 mm")
        XCTAssertEqual(rows["mf-cut-M6x0.75"]?.drill.name, "5.25 mm")

        XCTAssertEqual(rows["unc-cut-4-40"]?.drill.name, "#43")
        XCTAssertEqual(ShopFormat.percent(rows["unc-cut-4-40"]?.actualPercent), "70.8%")
        XCTAssertEqual(rows["unf-cut-4-48"]?.drill.name, "#42")
        XCTAssertEqual(ShopFormat.percent(rows["unf-cut-4-48"]?.actualPercent), "68.4%")
        XCTAssertEqual(rows["unc-form-1_4-20"]?.drill.name, "#1")
        XCTAssertEqual(ShopFormat.percent(rows["unc-form-1_4-20"]?.actualPercent), "64.7%")
        XCTAssertEqual(rows["unf-form-1_2-20"]?.drill.name, "31/64")
        XCTAssertEqual(ShopFormat.percent(rows["unf-form-1_2-20"]?.actualPercent), "46.0%")
        XCTAssertEqual(rows["unc-form-5_8-11"]?.drill.name, "37/64")
        XCTAssertEqual(rows["unf-form-3-56"]?.drill.name, "#43")
        XCTAssertEqual(rows["unf-form-9_16-18"]?.drill.name, "17/32")
        XCTAssertEqual(rows["unf-form-5_8-18"]?.drill.name, "19/32")
        XCTAssertEqual(rows["mc-form-M6x1"]?.drill.name, "5.55 mm")
        XCTAssertEqual(ShopFormat.percent(rows["mc-form-M6x1"]?.actualPercent), "66.2%")

        XCTAssertTrue(ShopCopy.chartNote.contains("OSG and Tapmatic"))
        XCTAssertTrue(ShopCopy.chartNote.contains("not cutting speeds"))
        XCTAssertTrue(ShopCopy.chartNote.contains("75% thread"))
        XCTAssertFalse(ShopCopy.chartNote.contains("A-XPF"))
        XCTAssertTrue(ShopCopy.chartFootnote.contains("75% hole"))
        XCTAssertFalse(ShopCopy.chartFootnote.contains("printed hole"))
        XCTAssertTrue(ShopCopy.chartFormFootnote.contains("nearest the 65% hole"))
        XCTAssertFalse(ShopCopy.chartNote.contains("0.1 mm metric"))
        XCTAssertFalse(ShopCopy.chartFormFootnote.contains("metric drill is kept"))
        XCTAssertFalse(ShopCopy.chartNote.contains("metric drill is kept"))
        XCTAssertTrue(ShopCopy.chartMetricFormFootnote.contains("6HX"))
        XCTAssertTrue(ShopCopy.chartMetricFormFootnote.contains("M2×0.4"))
        XCTAssertTrue(ShopCopy.chartMetricFormFootnote.contains("1.83 mm"))
        XCTAssertTrue(ShopCopy.chartMetricFormFootnote.contains("M24×2"))
        XCTAssertTrue(ShopCopy.chartMetricNote.contains("0.01 mm midpoint"))
        XCTAssertTrue(ShopCopy.chartMetricNote.contains("no 6HX row"))
        XCTAssertFalse(ShopCopy.chartMetricNote.contains("A-XPF"))
        XCTAssertFalse(ShopCopy.chartMetricFootnote.contains("75% hole"))
        XCTAssertFalse(ShopCopy.chartMetricNote.contains("List 26250"))
        XCTAssertFalse(ShopCopy.chartNote.contains("target 65%"))
        XCTAssertFalse(ShopCopy.chartFootnote.contains("75% thread target"))
        XCTAssertFalse(ShopCopy.chartFormFootnote.contains("target 65%"))
    }

    func testInchRowsUseUSNumberLetterAndFractionDrills() {
        let rows = TapChart.shippedRows()
        let inch = rows.filter { $0.family == .inch }
        XCTAssertEqual(inch.count, 72)
        // Every inch row, cut or form, uses a US number, letter, or fraction drill.
        for row in inch {
            XCTAssertFalse(row.drill.name.hasSuffix(" mm"), row.id)
            let stock = DrillCatalog.nearest(toInches: row.drill.inches, family: .inch)
            XCTAssertEqual(stock.name, row.drill.name, row.id)
            XCTAssertEqual(stock.inches, row.drill.inches, accuracy: 1e-9, row.id)
        }
        let metric = rows.filter { $0.family == .metric }
        XCTAssertEqual(metric.count, 56)
        XCTAssertTrue(metric.allSatisfy { $0.drill.name.hasSuffix(" mm") })

        let cut = Dictionary(uniqueKeysWithValues: rows.filter { $0.style == .cut }.map { ($0.designation, $0) })
        let sanity: [(String, String, String)] = [
            ("1/4-20 UNC", "#7", "75.4%"),
            ("#2-56 UNC", "#50", "69.0%"),
            ("#4-40 UNC", "#43", "70.8%"),
            ("#5-40 UNC", "#38", "72.4%"),
        ]
        for item in sanity {
            XCTAssertEqual(cut[item.0]?.drill.name, item.1, item.0)
            XCTAssertEqual(ShopFormat.percent(cut[item.0]?.actualPercent), item.2, item.0)
        }
    }

    func testOSGUSAPrintedFormTapHoles() {
        let osg: [(String, Double)] = [
            ("#2-56 UNC", 0.0781), ("#3-48 UNC", 0.0898), ("#4-40 UNC", 0.1010),
            ("#5-40 UNC", 0.1140), ("#6-32 UNC", 0.1243), ("#8-32 UNC", 0.1503),
            ("#10-24 UNC", 0.1716), ("#12-24 UNC", 0.1976), ("1/4-20 UNC", 0.2279),
            ("5/16-18 UNC", 0.2879), ("3/8-16 UNC", 0.3474), ("7/16-14 UNC", 0.4059),
            ("1/2-13 UNC", 0.4660), ("9/16-12 UNC", 0.5257), ("5/8-11 UNC", 0.5848),
            ("3/4-10 UNC", 0.7058), ("7/8-9 UNC", 0.8259), ("1-8 UNC", 0.9448),
            ("#2-64 UNF", 0.0791), ("#3-56 UNF", 0.0911), ("#4-48 UNF", 0.1028),
            ("#5-44 UNF", 0.1150), ("#6-40 UNF", 0.1270), ("#8-36 UNF", 0.1518),
            ("#10-32 UNF", 0.1762), ("#12-28 UNF", 0.2002), ("1/4-28 UNF", 0.2342),
            ("5/16-24 UNF", 0.2941), ("3/8-24 UNF", 0.3566), ("7/16-20 UNF", 0.4154),
            ("1/2-20 UNF", 0.4779), ("9/16-18 UNF", 0.5379), ("5/8-18 UNF", 0.6004),
            ("3/4-16 UNF", 0.7224), ("7/8-14 UNF", 0.8434), ("1-12 UNF", 0.9632),
        ]
        let rows = TapChart.shippedRows().filter { $0.style == .form }
        for item in osg {
            let row = rows.first { $0.designation == item.0 }!
            XCTAssertEqual(row.calculatedHoleInches, item.1, accuracy: 0.00015, item.0)
            let anySeries: Set<String> = [
                "5/8-11 UNC", "#3-56 UNF", "1/2-20 UNF", "9/16-18 UNF", "5/8-18 UNF",
            ]
            if !anySeries.contains(item.0) {
                XCTAssertGreaterThanOrEqual(row.actualPercent, 55 - 1e-9, item.0)
                XCTAssertLessThanOrEqual(row.actualPercent, 75 + 1e-9, item.0)
            }
        }
        let expected: [(String, String, String)] = [
            ("#12-24 UNC", "#8", "60.0%"), ("3/8-16 UNC", "S", "63.5%"),
            ("7/16-14 UNC", "13/32", "64.3%"), ("#12-28 UNF", "#7", "61.8%"),
        ]
        let anySeriesPinned: [(String, String, String)] = [
            ("5/8-11 UNC", "37/64", "75.8%"), ("#3-56 UNF", "#43", "82.4%"),
            ("1/2-20 UNF", "31/64", "46.0%"), ("9/16-18 UNF", "17/32", "82.7%"),
            ("5/8-18 UNF", "19/32", "82.7%"),
        ]
        for item in expected + anySeriesPinned {
            let row = rows.first { $0.designation == item.0 }!
            XCTAssertEqual(row.drill.name, item.1, item.0)
            XCTAssertEqual(ShopFormat.percent(row.actualPercent), item.2, item.0)
        }
        let quarter = rows.first { $0.designation == "1/4-20 UNC" }!
        XCTAssertEqual(quarter.drill.name, "#1")
        XCTAssertEqual(ShopFormat.percent(quarter.actualPercent), "64.7%")
    }

    func testTieBreakPicksTheLargerDrill() {
        let halfway = (0.201 + 0.204) / 2
        let drill = DrillCatalog.nearest(toInches: halfway, family: .inch)
        XCTAssertGreaterThanOrEqual(drill.inches, halfway)
    }

    func testQuarterInchPrefersTheFractionOverLetterE() {
        let drill = DrillCatalog.nearest(toInches: 0.250, family: .inch)
        XCTAssertEqual(drill.name, "1/4")
    }

    func testChartOverrideAndCustomRow() {
        var state = ChartSnapshot.empty
        state.hiddenIDs = ["unc-cut-4-40"]
        state.overrides = [ChartOverride(id: "unc-cut-1_4-20", drillInches: 0.201, note: "Shop #7")]
        state.customRows = [CustomChartRow(
            id: "custom-1",
            series: .custom,
            style: .cut,
            designation: "M8 × 1 special",
            majorInches: 8 / 25.4,
            pitchInches: 1 / 25.4,
            targetPercent: 70,
            family: .metric
        )]
        let rows = TapChart.resolve(state)
        XCTAssertTrue(rows.first { $0.id == "unc-cut-4-40" }!.isHidden)
        let quarter = rows.first { $0.id == "unc-cut-1_4-20" }!
        XCTAssertEqual(quarter.drill.name, "#7")
        XCTAssertEqual(quarter.note, "Shop #7")
        XCTAssertTrue(quarter.drillPinned)
        XCTAssertEqual(rows.last?.designation, "M8 × 1 special")
        XCTAssertFalse(rows.last!.isShipped)
    }

    func testJSONAndCSVRoundTrip() throws {
        let toolID = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let materialID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        var tool = ToolSnapshot(id: toolID, kind: .endMill, name: "1/2 in, 4FL \"TiAlN\"")
        tool.toolNumber = "12"
        tool.maker = "Harvey"
        tool.isFavorite = true
        tool.diameterInches = 0.5
        tool.fluteCount = 4
        tool.coating = "TiAlN"
        tool.depthOfCutInches = 0.25
        tool.notes = "line one\nline two"
        tool.materials = [MaterialSnapshot(
            id: materialID,
            name: "Aluminum 6061",
            group: "Aluminum",
            surfaceFeetPerMinute: 800,
            chipInches: 0.004,
            notes: "ran fine",
            sortIndex: 0
        )]
        let original = LibrarySnapshot(
            exportedAt: "2026-12-04T00:00:00Z",
            defaultUnit: .inch,
            customMaterials: [CustomMaterialSnapshot(id: UUID(uuidString: "99999999-8888-7777-6666-555555555555")!, group: "Aluminum", name: "MIC-6")],
            tools: [tool],
            chart: ChartSnapshot(
                hiddenIDs: ["unc-cut-4-40"],
                overrides: [ChartOverride(id: "unc-cut-1_4-20", drillInches: 0.201, note: "pinned")],
                customRows: [CustomChartRow(
                    id: "custom-9",
                    series: .unc,
                    style: .form,
                    designation: "1-14 UNS",
                    majorInches: 1,
                    pitchInches: 1 / 14,
                    targetPercent: 65,
                    note: "added",
                    family: .inch
                )]
            )
        )
        let json = try BackupCodec.encodeJSON(original)
        let decoded = try BackupCodec.decode(data: json)
        XCTAssertEqual(decoded, original)

        let csv = BackupCodec.encodeCSV(original)
        let fromCSV = try BackupCodec.decode(data: Data(csv.utf8))
        XCTAssertEqual(fromCSV.tools.count, 1)
        XCTAssertEqual(fromCSV.tools[0].name, original.tools[0].name)
        XCTAssertEqual(fromCSV.tools[0].notes, "line one\nline two")
        XCTAssertEqual(fromCSV.tools[0].materials[0].surfaceFeetPerMinute, 800, accuracy: 1e-6)
        XCTAssertEqual(fromCSV.tools[0].materials[0].chipInches, 0.004, accuracy: 1e-9)
        XCTAssertEqual(fromCSV.chart.hiddenIDs, ["unc-cut-4-40"])
        XCTAssertEqual(fromCSV.chart.overrides.first?.drillInches ?? 0, 0.201, accuracy: 1e-9)
        XCTAssertEqual(fromCSV.chart.customRows.first?.designation, "1-14 UNS")
        XCTAssertEqual(fromCSV.customMaterials.first?.name, "MIC-6")
        XCTAssertEqual(fromCSV.defaultUnit, .inch)
    }

    func testExcelCSVKeepsUnitPrecisionAndLineEndings() throws {
        let toolID = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let materialID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        var tool = ToolSnapshot(id: toolID, kind: .endMill, name: "Excel end mill")
        tool.diameterInches = 0.0123456789
        tool.fluteCount = 4
        tool.materials = [MaterialSnapshot(
            id: materialID,
            name: "6061",
            surfaceFeetPerMinute: 800,
            chipInches: 0.0123456789,
            notes: "ran fine",
            sortIndex: 0
        )]
        let original = LibrarySnapshot(defaultUnit: .metric, tools: [tool])
        var csv = BackupCodec.encodeCSV(original)
        XCTAssertTrue(csv.contains("default_unit"))
        XCTAssertTrue(csv.contains("metric"))
        csv = "\u{feff}" + csv.replacingOccurrences(of: "\n", with: "\r\n")
        let decoded = try BackupCodec.decode(data: Data(csv.utf8))
        XCTAssertEqual(decoded.defaultUnit, .metric)
        XCTAssertEqual(decoded.tools[0].diameterInches, 0.0123456789)
        XCTAssertEqual(decoded.tools[0].materials[0].chipInches, 0.0123456789)
        XCTAssertEqual(decoded.tools[0].materials[0].notes, "ran fine")
        XCTAssertEqual(decoded.tools[0].name, "Excel end mill")
    }

    func testMergeAndReplace() {
        let kept = ToolSnapshot(id: UUID(), kind: .drill, name: "Kept")
        let shared = UUID()
        var existingTool = ToolSnapshot(id: shared, kind: .tap, name: "Old")
        existingTool.materials = [MaterialSnapshot(id: UUID(), name: "4140 steel", surfaceFeetPerMinute: 40)]
        var incomingTool = ToolSnapshot(id: shared, kind: .tap, name: "New")
        incomingTool.materials = [MaterialSnapshot(id: UUID(), name: "304 stainless", surfaceFeetPerMinute: 20)]
        let added = ToolSnapshot(id: UUID(), kind: .endMill, name: "Added")
        let existing = LibrarySnapshot(
            defaultUnit: .inch,
            tools: [kept, existingTool],
            chart: ChartSnapshot(hiddenIDs: ["a"], overrides: [ChartOverride(id: "a", note: "old")])
        )
        let incoming = LibrarySnapshot(
            defaultUnit: .metric,
            tools: [incomingTool, added],
            chart: ChartSnapshot(hiddenIDs: ["b"], overrides: [ChartOverride(id: "a", note: "new")], customRows: [
                CustomChartRow(id: "c", series: .custom, style: .cut, designation: "X", majorInches: 0.2, pitchInches: 0.05, targetPercent: 70, family: .inch),
            ])
        )
        let merged = LibraryMerge.apply(existing: existing, incoming: incoming, mode: .merge)
        XCTAssertEqual(merged.defaultUnit, .inch)
        XCTAssertEqual(merged.tools.map(\.name).sorted(), ["Added", "Kept", "Old"])
        XCTAssertEqual(merged.tools.first { $0.id == shared }?.materials.first?.name, "4140 steel")
        XCTAssertEqual(Set(merged.chart.hiddenIDs), Set(["a", "b"]))
        XCTAssertEqual(merged.chart.overrides.first { $0.id == "a" }?.note, "old")
        XCTAssertEqual(merged.chart.customRows.count, 1)

        let replaced = LibraryMerge.apply(existing: existing, incoming: incoming, mode: .replace)
        XCTAssertEqual(replaced.defaultUnit, .metric)
        XCTAssertEqual(replaced.tools.map(\.name).sorted(), ["Added", "New"])
        XCTAssertEqual(replaced.chart.hiddenIDs, ["b"])
    }

    func testRejectsTheWrongFile() {
        XCTAssertThrowsError(try BackupCodec.decode(data: Data())) { error in
            XCTAssertEqual(error as? BackupError, .empty)
        }
        XCTAssertThrowsError(try BackupCodec.decode(data: Data("hello".utf8)))
        let wrong = #"{"format":"other","version":1,"defaultUnit":"inch","customMaterials":[],"tools":[],"chart":{"hiddenIDs":[],"overrides":[],"customRows":[]}}"#
        XCTAssertThrowsError(try BackupCodec.decode(data: Data(wrong.utf8))) { error in
            XCTAssertEqual(error as? BackupError, .unrecognizedFormat)
        }
        let future = #"{"format":"mastermachinist.library","version":9,"defaultUnit":"inch","customMaterials":[],"tools":[],"chart":{"hiddenIDs":[],"overrides":[],"customRows":[]}}"#
        XCTAssertThrowsError(try BackupCodec.decode(data: Data(future.utf8))) { error in
            XCTAssertEqual(error as? BackupError, .unsupportedVersion(9))
        }
    }

    func testSearchDuplicateAndValidation() {
        var tool = ToolSnapshot(id: UUID(), kind: .tap, name: "1/4-20 UNC")
        tool.threadDesignation = "1/4-20 UNC"
        tool.includesCut = true
        tool.includesForm = true
        tool.majorDiameterInches = 0.25
        tool.pitchInches = 0.05
        tool.materials = [MaterialSnapshot(id: UUID(), name: "4140 steel", notes: "watch the chips")]
        XCTAssertTrue(LibraryText.matches(tool, query: "4140"))
        XCTAssertTrue(LibraryText.matches(tool, query: "1/4-20"))
        let metricThread = ToolSnapshot(id: UUID(), kind: .tap, name: "M12 × 1.75")
        XCTAssertTrue(LibraryText.matches(metricThread, query: "m12x1.75"))
        XCTAssertTrue(LibraryText.matches(metricThread, query: "m12*1.75"))
        XCTAssertFalse(LibraryText.matches(tool, query: "titanium"))
        XCTAssertEqual(LibraryText.subtitle(for: tool), "Cut & form · 1 material")
        let copy = LibraryText.duplicate(tool, newToolID: UUID(), newMaterialIDs: [UUID()], now: "now")!
        XCTAssertEqual(copy.name, "1/4-20 UNC copy")
        XCTAssertFalse(copy.isFavorite)
        XCTAssertNotEqual(copy.id, tool.id)
        XCTAssertNotEqual(copy.materials[0].id, tool.materials[0].id)
        XCTAssertEqual(copy.materials[0].name, "4140 steel")

        var blank = ToolSnapshot(id: UUID(), kind: .tap, name: " ")
        XCTAssertFalse(LibraryText.toolIssues(blank).isEmpty)
        blank.name = "M8"
        blank.majorDiameterInches = 8 / 25.4
        blank.pitchInches = 1.25 / 25.4
        blank.includesForm = true
        XCTAssertTrue(LibraryText.toolIssues(blank).isEmpty)
    }

    func testCopyDoesNotRecommendSpeeds() {
        XCTAssertTrue(ShopCopy.disclaimer.contains("not recommendations"))
        XCTAssertTrue(ShopCopy.disclaimer.contains("tool maker's data"))
        XCTAssertTrue(ShopCopy.chartNote.contains("not cutting speeds"))
        XCTAssertTrue(ShopCopy.noRecommendedSpeeds.contains("does not ship recommended"))
        XCTAssertFalse(MaterialCatalog.presets.contains { $0.name.contains("SFM") })
    }

    func testParseDecimals() {
        let us = Locale(identifier: "en_US")
        let de = Locale(identifier: "de_DE")
        XCTAssertEqual(ShopFormat.parseDecimal("0.004", locale: us), 0.004)
        XCTAssertEqual(ShopFormat.parseDecimal("6,112", locale: us), 6112)
        XCTAssertEqual(ShopFormat.parseDecimal("1,250", locale: us), 1250)
        XCTAssertEqual(ShopFormat.parseDecimal("1,250.5", locale: us), 1250.5)
        XCTAssertEqual(ShopFormat.parseDecimal("1,250", locale: de), 1.25)
        XCTAssertEqual(ShopFormat.parseDecimal("0,004", locale: de), 0.004)
        XCTAssertEqual(ShopFormat.parseDecimal("12,700", locale: de), 12.7)
        XCTAssertEqual(ShopFormat.parseDecimal("1.250,5", locale: de), 1250.5)
        XCTAssertEqual(ShopFormat.parseDecimal("6.112", locale: de), 6112)
        XCTAssertEqual(ShopFormat.parseDecimal(".25", locale: us), 0.25)
        XCTAssertEqual(ShopFormat.parseDecimal("97.79", locale: us), 97.79)
        XCTAssertEqual(ShopFormat.parseDecimal("0,125", locale: us), 0.125)
        XCTAssertEqual(ShopFormat.parseDecimal("0,004", locale: us), 0.004)
        XCTAssertEqual(ShopFormat.parseDecimal("1,25", locale: us), 1.25)
        XCTAssertEqual(ShopFormat.parseDecimal("0.25", locale: de), 0.25)
        XCTAssertEqual(ShopFormat.parseDecimal("0.125", locale: de), 0.125)
        XCTAssertNil(ShopFormat.parseDecimal("1,2,3", locale: us))
        XCTAssertNil(ShopFormat.parseDecimal("1,25.5", locale: us))
        XCTAssertNil(ShopFormat.parseDecimal("1.2.3", locale: de))
        XCTAssertNil(ShopFormat.parseDecimal("1.25,5", locale: de))
        XCTAssertEqual(ShopFormat.parseDecimal("1,250,000", locale: us), 1250000)
        XCTAssertNil(ShopFormat.parseDecimal("  ", locale: us))
        XCTAssertEqual(ShopFormat.fixed(48.9, fractionDigits: 2, locale: de), "48,90")
        XCTAssertEqual(ShopFormat.percent(75.4, locale: de), "75,4%")
        XCTAssertEqual(ShopFormat.rpm(6112, locale: de), "6.112")
        XCTAssertEqual(ShopFormat.length(0.5, unit: .inch, locale: de), "0,500")
        XCTAssertEqual(ShopFormat.surface(800, unit: .metric, locale: de), "243,8")
        for locale in [us, de] {
            for value in [0.25, 0.125, 1.5, 12.7, 0.004, 800.0] {
                let text = ShopFormat.trimmed(value, maxDigits: 4, minDigits: 1, locale: locale)
                let parsed = ShopFormat.parseDecimal(text, locale: locale)
                XCTAssertEqual(parsed ?? -1, value, accuracy: 0.0001, "\(locale.identifier) \(text)")
            }
        }
    }

    func testQuarterTwentyCutSeedsNumberSeven() {
        let seeded = TapChart.seededDrill(
            majorInches: 0.25,
            pitchInches: 1.0 / 20.0,
            style: .cut,
            targetPercent: 75,
            family: .inch
        )
        XCTAssertEqual(seeded?.name, "#7")
        XCTAssertEqual(ShopFormat.percent(seeded?.percent), "75.4%")
        XCTAssertEqual(seeded?.inches ?? 0, 0.201, accuracy: 0.0001)
    }

    func testFocusRoundTripKeepsSeededDrillAndSurfaceSpeed() {
        let us = Locale(identifier: "en_US")
        let seeded = TapChart.seededDrill(
            majorInches: 0.086,
            pitchInches: 1.0 / 56.0,
            style: .cut,
            targetPercent: 75,
            family: .inch
        )
        XCTAssertEqual(seeded?.name, "#50")
        let percent = seeded?.percent ?? 0
        let shownPercent = ShopFormat.trimmed(percent, maxDigits: 1, minDigits: 1, locale: us)
        XCTAssertEqual(shownPercent, "69.0")
        XCTAssertNil(NumberEntry.editedValue(text: shownPercent, displayed: shownPercent, locale: us))
        XCTAssertEqual(seeded?.name, "#50")
        XCTAssertEqual(ShopFormat.percent(percent), "69.0%")
        let roundedPercent = ShopFormat.parseDecimal(shownPercent, locale: us) ?? 0
        XCTAssertGreaterThan(abs(roundedPercent - percent), 0.0000001)
        let swapped = TapChart.seededDrill(
            majorInches: 0.086,
            pitchInches: 1.0 / 56.0,
            style: .cut,
            targetPercent: roundedPercent,
            family: .inch,
            preferChart: false
        )
        XCTAssertEqual(swapped?.name, "#50")
        XCTAssertEqual(ShopFormat.percent(swapped?.percent), "69.0%")

        let smm = UnitConversion.metersPerMinute(surfaceFeetPerMinute: 800)
        let shownSpeed = ShopFormat.trimmed(smm, maxDigits: 1, minDigits: 1, locale: us)
        XCTAssertEqual(shownSpeed, "243.8")
        XCTAssertNil(NumberEntry.editedValue(text: shownSpeed, displayed: shownSpeed, locale: us))
        let kept = CuttingMath.derive(
            kind: .endMill,
            diameterInches: 0.5,
            flutes: 2,
            pitchInches: 0,
            inputs: CuttingInputs(surfaceFeetPerMinute: 800, chipInches: 0.004)
        )
        XCTAssertEqual(kept.rpm, 6112)
        let roundedSpeed = ShopFormat.parseDecimal(shownSpeed, locale: us) ?? 0
        XCTAssertGreaterThan(abs(roundedSpeed - smm), 0.0000001)
        let moved = CuttingMath.derive(
            kind: .endMill,
            diameterInches: 0.5,
            flutes: 2,
            pitchInches: 0,
            inputs: CuttingInputs(
                surfaceFeetPerMinute: UnitConversion.surfaceFeetPerMinute(metersPerMinute: roundedSpeed),
                chipInches: 0.004
            )
        )
        XCTAssertEqual(moved.rpm, 6111)
    }

    func testDrillSizeChartListsEveryStockDrillInOrder() {
        let inch = DrillSizeChart.inchRows
        XCTAssertEqual(inch.filter { $0.series == .number }.count, 80)
        XCTAssertEqual(inch.filter { $0.series == .letter }.count, 26)
        XCTAssertEqual(inch.filter { $0.series == .fraction }.count, 96)
        XCTAssertEqual(inch.first?.name, "#80")
        XCTAssertEqual(inch.last?.name, "1 1/2")
        for (a, b) in zip(inch, inch.dropFirst()) {
            XCTAssertLessThanOrEqual(a.inches, b.inches, "\(a.name) before \(b.name)")
        }
        let seven = inch.first { $0.name == "#7" }!
        XCTAssertEqual(seven.inches, 0.201, accuracy: 1e-9)
        XCTAssertEqual(seven.millimeters, 5.1054, accuracy: 1e-4)
        XCTAssertEqual(DrillSizeChart.rows([.letter]).first?.name, "A")
        XCTAssertEqual(DrillSizeChart.metricRows.first?.name, "0.3 mm")
        XCTAssertEqual(DrillSizeChart.metricRows.last?.name, "25.0 mm")
    }

    func testDrillSizeChartSearch() {
        let inch = DrillSizeChart.rows([.number, .letter, .fraction])
        XCTAssertEqual(DrillSizeChart.search(inch, query: "#7").map(\.name), ["#7"])
        XCTAssertEqual(DrillSizeChart.search(inch, query: "7").map(\.name), ["#7"])
        XCTAssertEqual(DrillSizeChart.search(inch, query: "f").map(\.name), ["F"])
        XCTAssertTrue(DrillSizeChart.search(inch, query: "1/4").map(\.name).contains("1/4"))
        let near = DrillSizeChart.search(inch, query: "0.201").map(\.name)
        XCTAssertTrue(near.contains("#7"))
        XCTAssertTrue(near.allSatisfy { name in
            abs(inch.first { $0.name == name }!.inches - 0.201) <= 0.0055 + 1e-9
        })
        let metric = DrillSizeChart.search(DrillSizeChart.metricRows, query: "5.1 mm", metric: true).map(\.name)
        XCTAssertTrue(metric.contains("5.1 mm"))
        XCTAssertTrue(DrillSizeChart.search(inch, query: "zz").isEmpty)
    }

    /// Every inch row: the drill is the stock drill nearest its target hole (75% cut, 65% form),
    /// and the shown percent is recomputed from that drill with the basic major and pitch.
    func testEveryInchRowDrillIsNearestAndPercentMatchesFormula() {
        let inch = TapChart.shippedRows().filter { $0.family == .inch }
        XCTAssertEqual(inch.count, 72)
        for row in inch {
            let target = row.style == .cut ? 75.0 : 65.0
            XCTAssertEqual(row.targetPercent, target, row.id)
            let hole = row.style == .cut
                ? row.majorInches - target * row.pitchInches / 76.98
                : row.majorInches - 0.0068 * target * row.pitchInches
            XCTAssertEqual(row.calculatedHoleInches, hole, accuracy: 1e-12, row.id)
            let nearest = DrillCatalog.nearest(toInches: hole, family: .inch)
            XCTAssertEqual(row.drill.name, nearest.name, row.id)
            let percent = row.style == .cut
                ? (row.majorInches - row.drill.inches) * 76.98 / row.pitchInches
                : (row.majorInches - row.drill.inches) / (0.0068 * row.pitchInches)
            XCTAssertEqual(row.actualPercent, percent, accuracy: 1e-9, row.id)
        }
    }


    func testMaterialDrillRoundTripsInJSONAndCSV() throws {
        let material = MaterialSnapshot(id: UUID(), name: "304", surfaceFeetPerMinute: 20, drillInches: 0.161, drillName: "#20")
        let plain = MaterialSnapshot(id: UUID(), name: "6061", surfaceFeetPerMinute: 50)
        var tool = ToolSnapshot(id: UUID(), kind: .tap, name: "10-32")
        tool.majorDiameterInches = 0.19
        tool.pitchInches = 1.0 / 32
        tool.threadsPerInch = 32
        tool.materials = [material, plain]
        let library = LibrarySnapshot(defaultUnit: .inch, customMaterials: [], tools: [tool], chart: .empty)

        let json = try BackupCodec.decodeJSON(BackupCodec.encodeJSON(library))
        XCTAssertEqual(json.tools.first?.materials.first?.drillName, "#20")
        XCTAssertEqual(json.tools.first?.materials.first?.drillInches ?? 0, 0.161, accuracy: 1e-9)
        XCTAssertNil(json.tools.first?.materials.last?.drillInches)

        let csv = try BackupCodec.decodeCSV(BackupCodec.encodeCSV(library))
        let byName = Dictionary(uniqueKeysWithValues: (csv.tools.first?.materials ?? []).map { ($0.name, $0) })
        XCTAssertEqual(byName["304"]?.drillName, "#20")
        XCTAssertEqual(byName["304"]?.drillInches ?? 0, 0.161, accuracy: 1e-9)
        XCTAssertNil(byName["6061"]?.drillInches)

        // A backup written before 1.3 has no drill keys and still reads.
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"6061","group":"","surfaceFeetPerMinute":50,"chipInches":0,"notes":"","sortIndex":0}"#
        let decoded = try JSONDecoder().decode(MaterialSnapshot.self, from: Data(old.utf8))
        XCTAssertNil(decoded.drillInches)
    }


    func testCommonEndMillSizes() {
        XCTAssertEqual(EndMillSizes.inch.first?.name, "1/32 in")
        XCTAssertEqual(EndMillSizes.inch.first { $0.name == "1/2 in" }?.inches ?? 0, 0.5, accuracy: 1e-12)
        XCTAssertEqual(EndMillSizes.inch.last?.name, "1 1/2 in")
        XCTAssertEqual(EndMillSizes.metric.first?.name, "1 mm")
        XCTAssertEqual(EndMillSizes.metric.first { $0.name == "12 mm" }?.millimeters ?? 0, 12, accuracy: 1e-9)
        XCTAssertTrue(EndMillSizes.metric.contains { $0.name == "2.5 mm" })
    }

}

private struct ExpectedChart: Decodable {
    var rows: [ExpectedRow]
}

private struct ExpectedRow: Decodable {
    var id: String
    var series: String
    var style: String
    var designation: String
    var calcInches: Double
    var drillName: String
    var drillInches: Double
    var actualPercent: Double

}
