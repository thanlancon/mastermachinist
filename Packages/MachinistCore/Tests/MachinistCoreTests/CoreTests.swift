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
        XCTAssertEqual(ShopFormat.chip(0.004, unit: .metric), "0.102")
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
        XCTAssertEqual(ShopFormat.length(0.05, unit: .inch), "0.0500")
        XCTAssertEqual(ShopFormat.length(0.5, unit: .metric), "12.700")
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

    func testTapDrillLinksBothWays() {
        let major = 0.25
        let pitch = 1.0 / 20.0
        let cut = ShopMath.drillDiameter(major: major, pitch: pitch, percent: 75)!
        XCTAssertEqual(ShopFormat.fixed(cut, fractionDigits: 4), "0.2013")
        let cutPercent = ShopMath.percentOfThread(major: major, pitch: pitch, drill: 0.201)!
        XCTAssertEqual(ShopFormat.percent(cutPercent), "75.4%")
        XCTAssertEqual(UnitConversion.millimeters(inches: 0.2215), 5.6261, accuracy: 0.0001)
        XCTAssertEqual(ShopFormat.drillSize(0.2215, unit: .metric), "5.626")

        let back = ShopMath.drillDiameter(major: major, pitch: pitch, percent: cutPercent)!
        XCTAssertEqual(back, 0.201, accuracy: 1e-12)

        let found = TapChart.tapDrill(majorInches: major, pitchInches: pitch, percent: 75, family: .inch)!
        XCTAssertEqual(found.drill.name, "#7")
        XCTAssertEqual(ShopFormat.percent(found.percent), "75.4%")
        XCTAssertNil(TapChart.tapDrill(majorInches: major, pitchInches: 0, percent: 75, family: .inch))
    }

    func testOneDrillFormatEverywhere() {
        XCTAssertEqual(ShopFormat.drill(name: "#7", inches: 0.201, unit: .inch), "#7 · 0.2010 in")
        XCTAssertEqual(ShopFormat.drill(name: "#7", inches: 0.201, unit: .metric), "#7 · 5.105 mm")
        XCTAssertEqual(ShopFormat.drill(name: "10.2 mm", inches: 10.2 / 25.4, unit: .metric), "10.200 mm")
        XCTAssertEqual(ShopFormat.drill(name: "10.2 mm", inches: 10.2 / 25.4, unit: .inch), "10.2 mm · 0.4016 in")
        XCTAssertEqual(ShopFormat.drill(name: "", inches: 0.25, unit: .inch), "0.2500 in")
        XCTAssertEqual(ShopFormat.drill(name: "#7", inches: nil, unit: .inch), "—")
        XCTAssertEqual(ShopFormat.lengthDigits(.inch), 4)
        XCTAssertEqual(ShopFormat.lengthDigits(.metric), 3)
        XCTAssertEqual(ShopFormat.calculatedHole(0.2013, metric: false), "0.2013")
        XCTAssertEqual(ShopFormat.calculatedHole(10.2 / 25.4, metric: true), "10.200")
    }

    func testThreadNames() {
        XCTAssertEqual(ThreadName.display(size: "1/4-20", series: .unc), "1/4-20 UNC")
        XCTAssertEqual(ThreadName.display(size: "#10-32", series: .unf), "#10-32 UNF")
        XCTAssertEqual(ThreadName.display(size: "M8 × 1.25", series: .metricCoarse), "M8 × 1.25")
        XCTAssertEqual(ThreadName.display(size: "1/4-20 UNC", series: .unc), "1/4-20 UNC")
        XCTAssertEqual(ThreadName.display(size: "3/4-16 UNF", series: nil), "3/4-16 UNF")
        XCTAssertEqual(ThreadName.split("1/4-20 UNC").size, "1/4-20")
        XCTAssertEqual(ThreadName.split("1/4-20 UNC").series, .unc)
        XCTAssertEqual(ThreadName.split("#10-32 unf").series, .unf)
        XCTAssertNil(ThreadName.split("M8 × 1.25").series)
        XCTAssertEqual(ThreadName.split("M8 × 1.25").size, "M8 × 1.25")
        XCTAssertEqual(ThreadSeries.choices(for: .inch), [.unc, .unf])
        XCTAssertEqual(ThreadSeries.choices(for: .metric), [.metricCoarse, .metricFine])
    }

    func testMetricCutFormulaMatchesTheInchForm() {
        let major = 8.0
        let pitch = 1.25
        let mm = ShopMath.drillDiameter(major: major, pitch: pitch, percent: 75)!
        let inches = ShopMath.drillDiameter(
            major: major / 25.4,
            pitch: pitch / 25.4,
            percent: 75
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
        XCTAssertEqual(rows.count, 64)
        let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        for expected in fixture.rows {
            guard let row = byID[expected.id] else {
                XCTFail("Missing row \(expected.id)")
                continue
            }
            XCTAssertEqual(row.designation, expected.designation, expected.id)
            XCTAssertEqual(row.series.rawValue, expected.series, expected.id)
            XCTAssertEqual(expected.style, "cut", expected.id)
            XCTAssertEqual(row.calculatedHoleInches, expected.calcInches, accuracy: 1e-8, expected.id)
            XCTAssertEqual(row.drill.name, expected.drillName, expected.id)
            XCTAssertEqual(row.drill.inches, expected.drillInches, accuracy: 1e-8, expected.id)
            XCTAssertEqual(row.actualPercent, expected.actualPercent, accuracy: 1e-6, expected.id)
        }
    }

    func testMockupChartRows() {
        let rows = TapChart.shippedRows().filter { $0.series == .unc }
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
        let rows = TapChart.shippedRows()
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
        let rows = Dictionary(uniqueKeysWithValues: TapChart.shippedRows().map { ($0.designation, $0) })
        for (designation, drill) in agreed {
            XCTAssertEqual(rows[designation]?.drill.name, drill, designation)
            let row = rows[designation]!
            let computed = ShopMath.percentOfThread(
                major: row.majorInches,
                pitch: row.pitchInches,
                drill: row.drill.inches
            )
            XCTAssertEqual(row.actualPercent, computed ?? -1, accuracy: 1e-9, designation)
        }
    }

    func testPublishedDrillsAndComputedPercents() {
        let rows = Dictionary(uniqueKeysWithValues: TapChart.shippedRows().map { ($0.id, $0) })
        XCTAssertEqual(rows.count, 64)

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

        XCTAssertTrue(ShopCopy.chartNote.contains("OSG and Tapmatic"))
        XCTAssertTrue(ShopCopy.chartNote.contains("not cutting speeds"))
        XCTAssertTrue(ShopCopy.chartNote.contains("75% thread"))
        XCTAssertFalse(ShopCopy.chartNote.contains("A-XPF"))
        XCTAssertTrue(ShopCopy.chartFootnote.contains("75% hole"))
        XCTAssertFalse(ShopCopy.chartFootnote.contains("printed hole"))
        XCTAssertFalse(ShopCopy.chartNote.contains("0.1 mm metric"))
        XCTAssertFalse(ShopCopy.chartNote.contains("metric drill is kept"))
        XCTAssertFalse(ShopCopy.chartMetricNote.contains("A-XPF"))
        XCTAssertFalse(ShopCopy.chartMetricFootnote.contains("75% hole"))
        XCTAssertFalse(ShopCopy.chartMetricNote.contains("List 26250"))
        XCTAssertFalse(ShopCopy.chartNote.contains("target 65%"))
        XCTAssertFalse(ShopCopy.chartFootnote.contains("75% thread target"))
        XCTAssertFalse(ShopCopy.chartNote.contains("hide"))
        XCTAssertFalse(ShopCopy.chartFootnote.contains("hide"))
        XCTAssertFalse(ShopCopy.chartNote.lowercased().contains("form tap"))
        XCTAssertFalse(ShopCopy.chartMetricNote.lowercased().contains("form"))
    }

    func testInchRowsUseUSNumberLetterAndFractionDrills() {
        let rows = TapChart.shippedRows()
        let inch = rows.filter { $0.family == .inch }
        XCTAssertEqual(inch.count, 36)
        // Every inch row uses a US number, letter, or fraction drill.
        for row in inch {
            XCTAssertFalse(row.drill.name.hasSuffix(" mm"), row.id)
            let stock = DrillCatalog.nearest(toInches: row.drill.inches, family: .inch)
            XCTAssertEqual(stock.name, row.drill.name, row.id)
            XCTAssertEqual(stock.inches, row.drill.inches, accuracy: 1e-9, row.id)
        }
        let metric = rows.filter { $0.family == .metric }
        XCTAssertEqual(metric.count, 28)
        XCTAssertTrue(metric.allSatisfy { $0.drill.name.hasSuffix(" mm") })

        let cut = Dictionary(uniqueKeysWithValues: rows.map { ($0.designation, $0) })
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

    func testTieBreakPicksTheLargerDrill() {
        let halfway = (0.201 + 0.204) / 2
        let drill = DrillCatalog.nearest(toInches: halfway, family: .inch)
        XCTAssertGreaterThanOrEqual(drill.inches, halfway)
    }

    func testQuarterInchPrefersTheFractionOverLetterE() {
        let drill = DrillCatalog.nearest(toInches: 0.250, family: .inch)
        XCTAssertEqual(drill.name, "1/4")
    }

    func testChartIsReadOnlyCutTapsOnly() {
        let rows = TapChart.rows
        XCTAssertEqual(rows.count, 64)
        XCTAssertEqual(Set(rows.map(\.id)).count, 64)
        XCTAssertTrue(rows.allSatisfy { !$0.id.contains("form") })
        let quarter = rows.first { $0.id == "unc-cut-1_4-20" }!
        XCTAssertEqual(quarter.size, "1/4-20")
        XCTAssertEqual(quarter.designation, "1/4-20 UNC")
        XCTAssertEqual(quarter.unit, .inch)
        let m8 = rows.first { $0.id == "mc-cut-M8x1.25" }!
        XCTAssertEqual(m8.size, "M8 × 1.25")
        XCTAssertEqual(m8.designation, "M8 × 1.25")
        XCTAssertEqual(m8.unit, .metric)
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
        tool.notes = "line one\nline two"
        tool.materials = [MaterialSnapshot(
            id: materialID,
            name: "Aluminum 6061",
            group: "Aluminum",
            surfaceFeetPerMinute: 800,
            chipInches: 0.004,
            notes: "ran fine",
            sortIndex: 0,
            depthOfCutInches: 0.25,
            widthOfCutInches: 0.1
        )]
        var tap = ToolSnapshot(id: UUID(uuidString: "BBBBBBBB-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!, kind: .tap, name: "Quarter tap")
        tap.threadSize = "1/4-20"
        tap.threadSeries = .unc
        tap.majorDiameterInches = 0.25
        tap.pitchInches = 0.05
        tap.threadPercent = 78.5
        tap.type = .threadMill
        let original = LibrarySnapshot(
            exportedAt: "2026-12-04T00:00:00Z",
            defaultUnit: .inch,
            customMaterials: [CustomMaterialSnapshot(id: UUID(uuidString: "99999999-8888-7777-6666-555555555555")!, group: "Aluminum", name: "MIC-6")],
            tools: [tool, tap]
        )
        let json = try BackupCodec.encodeJSON(original)
        let decoded = try BackupCodec.decode(data: json)
        XCTAssertEqual(decoded, original)

        let csv = BackupCodec.encodeCSV(original)
        XCTAssertFalse(csv.contains("form"))
        XCTAssertFalse(csv.contains("chart"))
        let fromCSV = try BackupCodec.decode(data: Data(csv.utf8))
        XCTAssertEqual(fromCSV.tools.count, 2)
        XCTAssertEqual(fromCSV.tools[0].name, original.tools[0].name)
        XCTAssertEqual(fromCSV.tools[0].notes, "line one\nline two")
        XCTAssertEqual(fromCSV.tools[0].materials[0].surfaceFeetPerMinute, 800, accuracy: 1e-6)
        XCTAssertEqual(fromCSV.tools[0].materials[0].chipInches, 0.004, accuracy: 1e-9)
        XCTAssertEqual(fromCSV.tools[0].materials[0].depthOfCutInches, 0.25, accuracy: 1e-12)
        XCTAssertEqual(fromCSV.tools[0].materials[0].widthOfCutInches, 0.1, accuracy: 1e-12)
        XCTAssertEqual(fromCSV.tools[1], tap)
        XCTAssertEqual(fromCSV.tools[1].tapType, .threadMill)
        XCTAssertEqual(fromCSV.tools[1].threadPercent, 78.5, accuracy: 1e-12)
        XCTAssertEqual(fromCSV.customMaterials.first?.name, "MIC-6")
        XCTAssertEqual(fromCSV.defaultUnit, .inch)
    }

    /// Backups from 1.0 to 1.4 (version 1) still import: the cut drill becomes the thread % it gives,
    /// "1/4-20 UNC" splits into size and type, and form tap and chart data are dropped.
    func testVersionOneBackupsStillImport() throws {
        let json = #"""
        {"format":"mastermachinist.library","version":1,"defaultUnit":"inch","customMaterials":[],
         "chart":{"hiddenIDs":["unc-cut-4-40"],"overrides":[],"customRows":[]},
         "tools":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","kind":"tap","name":"Quarter","toolNumber":"","maker":"",
           "notes":"","isFavorite":false,"diameterInches":0,"fluteCount":0,"coating":"","depthOfCutInches":0,
           "widthOfCutInches":0,"pointAngleDegrees":118,"peckInches":0,"threadDesignation":"1/4-20 UNC",
           "threadsPerInch":20,"pitchInches":0.05,"majorDiameterInches":0.25,"includesCut":true,"includesForm":true,
           "cutDrillInches":0.201,"cutDrillName":"#7","formDrillInches":0.228,"formDrillName":"#1",
           "createdAt":"","updatedAt":"",
           "materials":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC96400","name":"304","group":"","surfaceFeetPerMinute":20,
             "chipInches":0,"notes":"","sortIndex":0,"drillInches":0.199,"drillName":"#8"}]}]}
        """#
        let library = try BackupCodec.decode(data: Data(json.utf8))
        XCTAssertEqual(library.version, LibrarySnapshot.formatVersion)
        let tap = library.tools[0]
        XCTAssertEqual(tap.threadSize, "1/4-20")
        XCTAssertEqual(tap.threadSeries, .unc)
        XCTAssertEqual(tap.threadName, "1/4-20 UNC")
        XCTAssertEqual(tap.threadPercent, 75.4, accuracy: 1e-9)
        XCTAssertEqual(tap.tapDrills?.inch.drill.name, "#7")
        XCTAssertEqual(tap.tapType, .straight)
        XCTAssertEqual(tap.threadsPerInch, 20, accuracy: 1e-9)
        XCTAssertEqual(tap.materials[0].threadPercent ?? 0, 78.5, accuracy: 1e-9)

        let csv = """
        # MasterMachinist CSV version 1.
        record_type,id,kind,name,thread,tpi,pitch_in,major_in,includes_cut,includes_form,cut_drill_in,cut_drill_name,form_drill_in,form_drill_name,material_id,material,material_drill_in,material_drill_name,chart_hidden
        tool,6F9619FF-8B86-D011-B42D-00C04FC964FF,tap,Ten,#10-32 UNF,32,0.03125,0.19,true,false,0.159,#21,,,6F9619FF-8B86-D011-B42D-00C04FC96400,6061,0.161,#20,
        chart,unc-cut-4-40,,,,,,,,,,,,,,,,,true
        """
        let fromCSV = try BackupCodec.decode(data: Data(csv.utf8))
        XCTAssertEqual(fromCSV.tools.count, 1)
        XCTAssertEqual(fromCSV.tools[0].threadSize, "#10-32")
        XCTAssertEqual(fromCSV.tools[0].threadSeries, .unf)
        XCTAssertEqual(fromCSV.tools[0].threadPercent, 76.4, accuracy: 1e-9)
        XCTAssertEqual(fromCSV.tools[0].tapDrills?.inch.drill.name, "#21")
        XCTAssertEqual(fromCSV.tools[0].materials[0].threadPercent ?? 0, 71.4, accuracy: 1e-9)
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
        let existing = LibrarySnapshot(defaultUnit: .inch, tools: [kept, existingTool])
        let incoming = LibrarySnapshot(defaultUnit: .metric, tools: [incomingTool, added])
        let merged = LibraryMerge.apply(existing: existing, incoming: incoming, mode: .merge)
        XCTAssertEqual(merged.defaultUnit, .inch)
        XCTAssertEqual(merged.tools.map(\.name).sorted(), ["Added", "Kept", "Old"])
        XCTAssertEqual(merged.tools.first { $0.id == shared }?.materials.first?.name, "4140 steel")

        let replaced = LibraryMerge.apply(existing: existing, incoming: incoming, mode: .replace)
        XCTAssertEqual(replaced.defaultUnit, .metric)
        XCTAssertEqual(replaced.tools.map(\.name).sorted(), ["Added", "New"])
    }

    func testRejectsTheWrongFile() {
        XCTAssertThrowsError(try BackupCodec.decode(data: Data())) { error in
            XCTAssertEqual(error as? BackupError, .empty)
        }
        XCTAssertThrowsError(try BackupCodec.decode(data: Data("hello".utf8)))
        let wrong = #"{"format":"other","version":1,"defaultUnit":"inch","customMaterials":[],"tools":[]}"#
        XCTAssertThrowsError(try BackupCodec.decode(data: Data(wrong.utf8))) { error in
            XCTAssertEqual(error as? BackupError, .unrecognizedFormat)
        }
        let future = #"{"format":"mastermachinist.library","version":9,"defaultUnit":"inch","customMaterials":[],"tools":[]}"#
        XCTAssertThrowsError(try BackupCodec.decode(data: Data(future.utf8))) { error in
            XCTAssertEqual(error as? BackupError, .unsupportedVersion(9))
        }
    }

    func testSearchDuplicateAndValidation() {
        var tool = ToolSnapshot(id: UUID(), kind: .tap, name: "Quarter tap")
        tool.threadSize = "1/4-20"
        tool.threadSeries = .unc
        tool.majorDiameterInches = 0.25
        tool.pitchInches = 0.05
        tool.materials = [MaterialSnapshot(id: UUID(), name: "4140 steel", notes: "watch the chips")]
        let drills = try! XCTUnwrap(tool.tapDrills)
        XCTAssertTrue(LibraryText.matches(tool, query: "4140"))
        XCTAssertTrue(LibraryText.matches(tool, query: "1/4-20"))
        XCTAssertTrue(LibraryText.matches(tool, query: "1/4-20 unc"))
        XCTAssertTrue(LibraryText.matches(tool, query: "#7"))
        XCTAssertTrue(LibraryText.matches(tool, query: drills.metric.drill.name))
        XCTAssertTrue(LibraryText.matches(tool, query: "straight tap"))
        let metricThread = ToolSnapshot(id: UUID(), kind: .tap, name: "M12 × 1.75")
        XCTAssertTrue(LibraryText.matches(metricThread, query: "m12x1.75"))
        XCTAssertTrue(LibraryText.matches(metricThread, query: "m12*1.75"))
        XCTAssertFalse(LibraryText.matches(tool, query: "titanium"))
        XCTAssertEqual(LibraryText.subtitle(for: tool, unit: .inch), "Straight Tap · 1/4-20 UNC · Drill #7 or \(drills.metric.drill.name) · 1 material")
        var named = tool
        named.name = "1/4-20 UNC"
        named.tapType = .threadMill
        named.majorDiameterInches = 0
        XCTAssertEqual(LibraryText.subtitle(for: named, unit: .inch), "Thread Milling Tap · No tap drill · 1 material")
        var mill = ToolSnapshot(id: UUID(), kind: .endMill, name: "Half")
        mill.diameterInches = 0.5
        mill.fluteCount = 4
        XCTAssertEqual(LibraryText.subtitle(for: mill, unit: .inch), "0.5000 in · 4 flutes · 0 materials")
        XCTAssertEqual(LibraryText.subtitle(for: mill, unit: .metric), "12.700 mm · 4 flutes · 0 materials")
        let copy = LibraryText.duplicate(tool, newToolID: UUID(), newMaterialIDs: [UUID()], now: "now")!
        XCTAssertEqual(copy.name, "Quarter tap copy")
        XCTAssertFalse(copy.isFavorite)
        XCTAssertNotEqual(copy.id, tool.id)
        XCTAssertNotEqual(copy.materials[0].id, tool.materials[0].id)
        XCTAssertEqual(copy.materials[0].name, "4140 steel")

        var blank = ToolSnapshot(id: UUID(), kind: .tap, name: " ")
        XCTAssertFalse(LibraryText.toolIssues(blank).isEmpty)
        blank.name = "M8"
        blank.majorDiameterInches = 8 / 25.4
        blank.pitchInches = 1.25 / 25.4
        XCTAssertTrue(LibraryText.toolIssues(blank).isEmpty)
    }

    func testLibrarySortOrders() {
        var small = ToolSnapshot(id: UUID(), kind: .drill, name: "b small", diameterInches: 0.1, createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-03-01T00:00:00Z")
        small.fluteCount = 0
        let big = ToolSnapshot(id: UUID(), kind: .endMill, name: "a big", diameterInches: 0.5, createdAt: "2026-02-01T00:00:00Z", updatedAt: "2026-02-01T00:00:00Z")
        var coarse = ToolSnapshot(id: UUID(), kind: .tap, name: "c coarse", createdAt: "2026-01-15T00:00:00Z", updatedAt: "2026-01-15T00:00:00Z")
        coarse.majorDiameterInches = 0.25
        coarse.pitchInches = 1.0 / 20
        var fine = coarse
        fine.id = UUID()
        fine.name = "d fine"
        fine.pitchInches = 1.0 / 28
        let tools = [fine, big, small, coarse]
        XCTAssertEqual(LibraryText.sorted(tools, by: .name).map(\.name), ["a big", "b small", "c coarse", "d fine"])
        XCTAssertEqual(LibraryText.sorted(tools, by: .size).map(\.name), ["b small", "c coarse", "d fine", "a big"])
        XCTAssertEqual(LibraryText.sorted(tools, by: .newest).map(\.name).first, "a big")
        XCTAssertEqual(LibraryText.sorted(tools, by: .recentlyEdited).map(\.name).first, "b small")
        XCTAssertEqual(LibrarySort.allCases.map(\.title), ["Name", "Size", "Newest", "Recently edited"])
    }

    func testCopySaysSpeedsAreStartingPoints() {
        XCTAssertTrue(ShopCopy.disclaimer.contains("starting points"))
        XCTAssertTrue(ShopCopy.disclaimer.contains("tool maker's data"))
        XCTAssertTrue(ShopCopy.chartNote.contains("not cutting speeds"))
        XCTAssertTrue(ShopCopy.noRecommendedSpeeds.contains("Materials list"))
        XCTAssertFalse(MaterialCatalog.presets.contains { $0.name.contains("SFM") })
    }

    func testToolDefaultsComeFromTheMaterialsList() throws {
        let aluminum = try XCTUnwrap(CutMaterialLibrary.preset(id: "al-6061"))
        // 1/2 in 3-flute carbide end mill: the Feeds Profile cut (WOC 0.4 D, DOC 1 D).
        let mill = try XCTUnwrap(ToolSpeedDefaultsMath.defaults(kind: .endMill, diameterInches: 0.5, flutes: 3, pitchInches: 0, toolMaterial: .carbide, material: aluminum))
        XCTAssertEqual(mill.surfaceFeetPerMinute, 1000)
        let thinning = 0.5 / (2 * (0.2 * 0.5 - 0.2 * 0.2).squareRoot())
        // Rounded to the 4 decimals shown.
        XCTAssertEqual(mill.chipInches, (0.004 * thinning * 10_000).rounded() / 10_000, accuracy: 1e-12)
        XCTAssertEqual(mill.widthOfCutInches ?? 0, 0.2, accuracy: 1e-12)
        XCTAssertEqual(mill.depthOfCutInches ?? 0, 0.5, accuracy: 1e-12)
        XCTAssertEqual(CuttingMath.derive(kind: .endMill, diameterInches: 0.5, flutes: 3, pitchInches: 0,
                                          inputs: CuttingInputs(surfaceFeetPerMinute: mill.surfaceFeetPerMinute, chipInches: mill.chipInches)).rpm, 7639)
        // HSS uses the HSS speed.
        let hssMill = try XCTUnwrap(ToolSpeedDefaultsMath.defaults(kind: .endMill, diameterInches: 0.5, flutes: 3, pitchInches: 0, toolMaterial: .hss, material: aluminum))
        XCTAssertEqual(hssMill.surfaceFeetPerMinute, 400)

        // 1/4 in HSS drill: half the 1/2 in feed, peck 1 D.
        let drill = try XCTUnwrap(ToolSpeedDefaultsMath.defaults(kind: .drill, diameterInches: 0.25, flutes: 0, pitchInches: 0, toolMaterial: .hss, material: aluminum))
        XCTAssertEqual(drill.surfaceFeetPerMinute, 250)
        XCTAssertEqual(drill.chipInches, 0.004, accuracy: 1e-12)
        XCTAssertEqual(drill.peckInches, 0.25)
        XCTAssertNil(drill.widthOfCutInches)

        // Taps use the tapping speed; carbide runs twice it.
        let tap = try XCTUnwrap(ToolSpeedDefaultsMath.defaults(kind: .tap, diameterInches: 0.25, flutes: 0, pitchInches: 0.05, toolMaterial: .hss, material: aluminum))
        XCTAssertEqual(tap.surfaceFeetPerMinute, 60)
        XCTAssertEqual(tap.chipInches, 0)
        XCTAssertEqual(ToolSpeedDefaultsMath.defaults(kind: .tap, diameterInches: 0.25, flutes: 0, pitchInches: 0.05, toolMaterial: .carbide, material: aluminum)?.surfaceFeetPerMinute, 120)

        // No size yet: nothing to fill.
        XCTAssertNil(ToolSpeedDefaultsMath.defaults(kind: .endMill, diameterInches: 0, flutes: 3, pitchInches: 0, toolMaterial: .carbide, material: aluminum))

        // A saved material finds its source by id, or by the same name.
        let book = CutMaterialBook()
        XCTAssertEqual(ToolSpeedDefaultsMath.source(id: "al-6061", name: "", in: book)?.id, "al-6061")
        XCTAssertEqual(ToolSpeedDefaultsMath.source(id: "", name: "aluminum 6061-t6", in: book)?.id, "al-6061")
        XCTAssertNil(ToolSpeedDefaultsMath.source(id: "", name: "Unobtainium", in: book))
    }

    func testToolMaterialAndSourceRoundTripInJSONAndCSV() throws {
        var tool = ToolSnapshot(id: UUID(), kind: .endMill, name: "Half", diameterInches: 0.5, fluteCount: 3, toolMaterial: .hss)
        tool.materials = [MaterialSnapshot(id: UUID(), name: "Aluminum 6061-T6", surfaceFeetPerMinute: 400, chipInches: 0.004, sourceID: "al-6061")]
        let library = LibrarySnapshot(defaultUnit: .inch, customMaterials: [], tools: [tool])
        let json = try JSONDecoder().decode(LibrarySnapshot.self, from: JSONEncoder().encode(library))
        XCTAssertEqual(json.tools.first?.toolMaterial, .hss)
        XCTAssertEqual(json.tools.first?.materials.first?.sourceID, "al-6061")
        let csv = try BackupCodec.decodeCSV(BackupCodec.encodeCSV(library))
        XCTAssertEqual(csv.tools.first?.toolMaterial, .hss)
        XCTAssertEqual(csv.tools.first?.materials.first?.sourceID, "al-6061")
        // Older backups have neither: carbide and no source.
        let old = try JSONDecoder().decode(ToolSnapshot.self, from: Data(#"{"id":"0B6F3C2E-6D0A-4C47-9E4B-1F2A3B4C5D6E","kind":"drill","materials":[{"id":"7A1B2C3D-4E5F-4A6B-8C7D-9E0F1A2B3C4D","name":"4140"}]}"#.utf8))
        XCTAssertEqual(old.toolMaterial, .carbide)
        XCTAssertEqual(old.materials.first?.sourceID, "")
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
        XCTAssertEqual(ShopFormat.length(0.5, unit: .inch, locale: de), "0,5000")
        XCTAssertEqual(ShopFormat.surface(800, unit: .metric, locale: de), "243,8")
        for locale in [us, de] {
            for value in [0.25, 0.125, 1.5, 12.7, 0.004, 800.0] {
                let text = ShopFormat.trimmed(value, maxDigits: 4, minDigits: 1, locale: locale)
                let parsed = ShopFormat.parseDecimal(text, locale: locale)
                XCTAssertEqual(parsed ?? -1, value, accuracy: 0.0001, "\(locale.identifier) \(text)")
            }
        }
    }

    func testQuarterTwentyFindsNumberSeven() {
        let found = TapChart.tapDrill(majorInches: 0.25, pitchInches: 1.0 / 20.0, percent: 75, family: .inch)
        XCTAssertEqual(found?.drill.name, "#7")
        XCTAssertEqual(ShopFormat.percent(found?.percent), "75.4%")
        XCTAssertEqual(found?.drill.inches ?? 0, 0.201, accuracy: 0.0001)
        let metric = TapChart.tapDrill(majorInches: 8 / 25.4, pitchInches: 1.25 / 25.4, percent: 75, family: .metric)
        XCTAssertTrue(metric?.drill.name.hasSuffix(" mm") ?? false)
    }

    func testFocusRoundTripKeepsDrillAndSurfaceSpeed() {
        let us = Locale(identifier: "en_US")
        let found = TapChart.tapDrill(majorInches: 0.086, pitchInches: 1.0 / 56.0, percent: 75, family: .inch)
        XCTAssertEqual(found?.drill.name, "#50")
        let percent = found?.percent ?? 0
        let shownPercent = ShopFormat.trimmed(percent, maxDigits: 1, minDigits: 1, locale: us)
        XCTAssertEqual(shownPercent, "69.0")
        XCTAssertNil(NumberEntry.editedValue(text: shownPercent, displayed: shownPercent, locale: us))
        let roundedPercent = ShopFormat.parseDecimal(shownPercent, locale: us) ?? 0
        let again = TapChart.tapDrill(majorInches: 0.086, pitchInches: 1.0 / 56.0, percent: roundedPercent, family: .inch)
        XCTAssertEqual(again?.drill.name, "#50")
        XCTAssertEqual(ShopFormat.percent(again?.percent), "69.0%")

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

    /// Every inch row: the drill is the stock drill nearest the 75% hole,
    /// and the shown percent is recomputed from that drill with the basic major and pitch.
    func testEveryInchRowDrillIsNearestAndPercentMatchesFormula() {
        let inch = TapChart.rows.filter { $0.family == .inch }
        XCTAssertEqual(inch.count, 36)
        for row in inch {
            let hole = row.majorInches - 75 * row.pitchInches / 76.98
            XCTAssertEqual(row.calculatedHoleInches, hole, accuracy: 1e-12, row.id)
            let nearest = DrillCatalog.nearest(toInches: hole, family: .inch)
            XCTAssertEqual(row.drill.name, nearest.name, row.id)
            let percent = (row.majorInches - row.drill.inches) * 76.98 / row.pitchInches
            XCTAssertEqual(row.actualPercent, percent, accuracy: 1e-9, row.id)
        }
    }

    func testMaterialThreadPercentAndCutsRoundTripInJSONAndCSV() throws {
        let material = MaterialSnapshot(id: UUID(), name: "304", surfaceFeetPerMinute: 20, threadPercent: 71.4)
        let plain = MaterialSnapshot(id: UUID(), name: "6061", surfaceFeetPerMinute: 50)
        var tool = ToolSnapshot(id: UUID(), kind: .tap, name: "10-32")
        tool.majorDiameterInches = 0.19
        tool.pitchInches = 1.0 / 32
        tool.materials = [material, plain]
        var drill = ToolSnapshot(id: UUID(), kind: .drill, name: "#7 drill", diameterInches: 0.201)
        drill.materials = [MaterialSnapshot(id: UUID(), name: "4140", depthOfCutInches: 0.75, peckInches: 0.1)]
        let library = LibrarySnapshot(defaultUnit: .inch, customMaterials: [], tools: [tool, drill])

        let json = try BackupCodec.decodeJSON(BackupCodec.encodeJSON(library))
        XCTAssertEqual(json, library)
        XCTAssertEqual(json.tools.first?.materials.first?.threadPercent ?? 0, 71.4, accuracy: 1e-9)
        XCTAssertNil(json.tools.first?.materials.last?.threadPercent)
        XCTAssertEqual(json.tools[0].threadPercent(for: json.tools[0].materials[1]), 75)
        let ownDrills = TapChart.tapDrills(majorInches: 0.19, pitchInches: 1.0 / 32, percent: json.tools[0].threadPercent(for: json.tools[0].materials[0]))
        XCTAssertEqual(ownDrills?.inch.drill.name, "#20")

        let csv = try BackupCodec.decodeCSV(BackupCodec.encodeCSV(library))
        let byName = Dictionary(uniqueKeysWithValues: (csv.tools.first?.materials ?? []).map { ($0.name, $0) })
        XCTAssertEqual(byName["304"]?.threadPercent ?? 0, 71.4, accuracy: 1e-9)
        XCTAssertNil(byName["6061"]?.threadPercent)
        XCTAssertEqual(csv.tools[1].materials[0].depthOfCutInches, 0.75, accuracy: 1e-12)
        XCTAssertEqual(csv.tools[1].materials[0].peckInches, 0.1, accuracy: 1e-12)

        // A backup written before 1.3 has no drill keys and still reads.
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"6061","group":"","surfaceFeetPerMinute":50,"chipInches":0,"notes":"","sortIndex":0}"#
        let decoded = try JSONDecoder().decode(MaterialSnapshot.self, from: Data(old.utf8))
        XCTAssertNil(decoded.threadPercent)
        XCTAssertEqual(decoded.depthOfCutInches, 0)
    }

    /// A 1.5 or 1.6 backup (version 2) keeps DOC, WOC, and peck on the tool and saves tap drills.
    /// They move to each material, and each drill becomes the thread % it gives.
    func testVersionTwoBackupMovesCutsToMaterialsAndDrillsToPercent() throws {
        let json = #"""
        {"format":"mastermachinist.library","version":2,"defaultUnit":"inch","customMaterials":[],
         "tools":[
          {"id":"6F9619FF-8B86-D011-B42D-00C04FC964F1","kind":"endMill","name":"Half","diameterInches":0.5,"fluteCount":4,
           "depthOfCutInches":0.25,"widthOfCutInches":0.05,"pointAngleDegrees":118,"peckInches":0,"createdAt":"","updatedAt":"",
           "materials":[
             {"id":"6F9619FF-8B86-D011-B42D-00C04FC96401","name":"6061","surfaceFeetPerMinute":800,"chipInches":0.004,"sortIndex":0},
             {"id":"6F9619FF-8B86-D011-B42D-00C04FC96402","name":"4140","surfaceFeetPerMinute":300,"chipInches":0.002,"sortIndex":1}]},
          {"id":"6F9619FF-8B86-D011-B42D-00C04FC964F2","kind":"drill","name":"Q drill","diameterInches":0.332,
           "depthOfCutInches":1,"widthOfCutInches":0,"pointAngleDegrees":135,"peckInches":0.1,
           "materials":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC96403","name":"304","surfaceFeetPerMinute":40,"chipInches":0.003,"sortIndex":0}]},
          {"id":"6F9619FF-8B86-D011-B42D-00C04FC964F3","kind":"tap","name":"Quarter","threadSize":"1/4-20","threadSeries":"unc",
           "majorDiameterInches":0.25,"pitchInches":0.05,"tapDrillInches":0.201,"tapDrillName":"#7",
           "materials":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC96404","name":"304","surfaceFeetPerMinute":20,"tapDrillInches":0.199,"tapDrillName":"#8"}]}
         ]}
        """#
        let library = try BackupCodec.decode(data: Data(json.utf8))
        let mill = library.tools[0]
        XCTAssertEqual(mill.materials.map(\.depthOfCutInches), [0.25, 0.25])
        XCTAssertEqual(mill.materials.map(\.widthOfCutInches), [0.05, 0.05])
        let drill = library.tools[1]
        XCTAssertEqual(drill.materials[0].depthOfCutInches, 1)
        XCTAssertEqual(drill.materials[0].peckInches, 0.1)
        XCTAssertEqual(drill.materials[0].widthOfCutInches, 0)
        let tap = library.tools[2]
        XCTAssertEqual(tap.threadPercent, 75.4, accuracy: 1e-9)
        XCTAssertEqual(tap.materials[0].threadPercent ?? 0, 78.5, accuracy: 1e-9)
        XCTAssertEqual(tap.materials[0].depthOfCutInches, 0)
        // Exported again, nothing old is written.
        let again = String(decoding: try BackupCodec.encodeJSON(library), as: UTF8.self)
        XCTAssertFalse(again.contains("tapDrill"))
        XCTAssertEqual(try BackupCodec.decode(data: Data(again.utf8)), library)
    }

    /// For any thread %, both the nearest inch drill and the nearest millimetre drill are found,
    /// each with the percent it really gives.
    func testTapDrillsGiveInchAndMetricWithOwnPercent() throws {
        let drills = try XCTUnwrap(TapChart.tapDrills(majorInches: 0.25, pitchInches: 0.05, percent: 75))
        XCTAssertEqual(drills.inch.drill.name, "#7")
        XCTAssertEqual(drills.inch.family, .inch)
        XCTAssertTrue(drills.metric.drill.name.hasSuffix(" mm"))
        XCTAssertEqual(drills.metric.family, .metric)
        XCTAssertEqual(drills.both.map(\.family), [.inch, .metric])
        for choice in drills.both {
            let percent = ShopMath.percentOfThread(major: 0.25, pitch: 0.05, drill: choice.drill.inches)
            XCTAssertEqual(choice.percent, percent ?? -1, accuracy: 1e-9)
        }
        XCTAssertNil(TapChart.tapDrills(majorInches: 0.25, pitchInches: 0, percent: 75))
        XCTAssertEqual(TapChart.percent(forDrill: 0.201, majorInches: 0.25, pitchInches: 0.05), 75.4)
        XCTAssertNil(TapChart.percent(forDrill: nil, majorInches: 0.25, pitchInches: 0.05))
        XCTAssertEqual(TapType.straight.title, "Straight Tap")
        XCTAssertEqual(TapType.threadMill.title, "Thread Milling Tap")
    }

    /// Every chart row shows an inch drill and a metric drill. The one in the thread's own family is the
    /// row's published drill; the other is the stock drill nearest the 75% hole.
    func testEveryChartRowHasInchAndMetricDrills() {
        for row in TapChart.rows {
            let own = row.family == .inch ? row.drills.inch : row.drills.metric
            let other = row.family == .inch ? row.drills.metric : row.drills.inch
            XCTAssertEqual(own.drill, row.drill, row.id)
            XCTAssertEqual(own.percent, row.actualPercent, accuracy: 1e-12, row.id)
            XCTAssertNotEqual(other.family, row.family, row.id)
            let nearest = DrillCatalog.nearest(toInches: row.calculatedHoleInches, family: other.family)
            XCTAssertEqual(other.drill, nearest, row.id)
            let percent = ShopMath.percentOfThread(major: row.majorInches, pitch: row.pitchInches, drill: other.drill.inches)
            XCTAssertEqual(other.percent, percent ?? -1, accuracy: 1e-9, row.id)
            XCTAssertTrue(row.drills.metric.drill.name.hasSuffix(" mm"), row.id)
            XCTAssertFalse(row.drills.inch.drill.name.hasSuffix(" mm"), row.id)
        }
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
