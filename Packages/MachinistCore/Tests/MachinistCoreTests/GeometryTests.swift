import XCTest
import MachinistCore

final class GeometryTests: XCTestCase {
    func testRightTriangleFromAnyTwo() throws {
        let fromSides = try XCTUnwrap(ShopGeometry.rightTriangle(a: 3, b: 4, c: 0, theta: 0))
        XCTAssertEqual(fromSides.c, 5, accuracy: 1e-12)
        XCTAssertEqual(fromSides.theta, 53.130102, accuracy: 1e-6)
        XCTAssertEqual(fromSides.otherAngle, 36.869898, accuracy: 1e-6)
        XCTAssertEqual(fromSides.area, 6, accuracy: 1e-12)
        let fromHyp = try XCTUnwrap(ShopGeometry.rightTriangle(a: 3, b: 0, c: 5, theta: 0))
        XCTAssertEqual(fromHyp.b, 4, accuracy: 1e-12)
        let fromOpposite = try XCTUnwrap(ShopGeometry.rightTriangle(a: 0, b: 4, c: 5, theta: 0))
        XCTAssertEqual(fromOpposite.a, 3, accuracy: 1e-12)
        let fromAngle = try XCTUnwrap(ShopGeometry.rightTriangle(a: 0, b: 0, c: 2, theta: 30))
        XCTAssertEqual(fromAngle.b, 1, accuracy: 1e-12)
        XCTAssertEqual(fromAngle.a, 3.0.squareRoot(), accuracy: 1e-12)
        let fromAdjacent = try XCTUnwrap(ShopGeometry.rightTriangle(a: 1, b: 0, c: 0, theta: 45))
        XCTAssertEqual(fromAdjacent.b, 1, accuracy: 1e-12)
        let fromOppositeAngle = try XCTUnwrap(ShopGeometry.rightTriangle(a: 0, b: 1, c: 0, theta: 45))
        XCTAssertEqual(fromOppositeAngle.c, 2.0.squareRoot(), accuracy: 1e-12)
        XCTAssertNil(ShopGeometry.rightTriangle(a: 3, b: 0, c: 0, theta: 0))
        XCTAssertNil(ShopGeometry.rightTriangle(a: 5, b: 0, c: 3, theta: 0), "The hypotenuse must be the longest side")
    }

    func testBoltCircle() throws {
        let holes = ShopGeometry.boltCircle(diameter: 4, count: 4, startAngle: 0)
        XCTAssertEqual(holes.count, 4)
        XCTAssertEqual(holes[0].x, 2, accuracy: 1e-12)
        XCTAssertEqual(holes[0].y, 0, accuracy: 1e-12)
        XCTAssertEqual(holes[1].x, 0, accuracy: 1e-12)
        XCTAssertEqual(holes[1].y, 2, accuracy: 1e-12)
        XCTAssertEqual(holes[2].angle, 180, accuracy: 1e-12)
        let offset = ShopGeometry.boltCircle(diameter: 2, count: 6, startAngle: 30, centerX: 10, centerY: -5)
        XCTAssertEqual(offset[0].x, 10 + cos(.pi / 6), accuracy: 1e-12)
        XCTAssertEqual(offset[0].y, -5 + 0.5, accuracy: 1e-12)
        XCTAssertEqual(ShopGeometry.boltSpacing(diameter: 2, count: 6) ?? 0, 1, accuracy: 1e-12)
        XCTAssertTrue(ShopGeometry.boltCircle(diameter: 0, count: 4, startAngle: 0).isEmpty)
    }

    func testCountersink() throws {
        // A 90° tool: depth is half the diameter.
        XCTAssertEqual(ShopGeometry.countersinkDepth(diameter: 0.5, toolAngle: 90) ?? 0, 0.25, accuracy: 1e-12)
        XCTAssertEqual(ShopGeometry.countersinkDepth(diameter: 0.5, toolAngle: 90, tipDiameter: 0.1) ?? 0, 0.2, accuracy: 1e-12)
        XCTAssertEqual(ShopGeometry.countersinkDiameter(depth: 0.25, toolAngle: 90) ?? 0, 0.5, accuracy: 1e-12)
        // 82° flat-head countersink.
        let depth = try XCTUnwrap(ShopGeometry.countersinkDepth(diameter: 0.5, toolAngle: 82))
        XCTAssertEqual(depth, 0.25 / tan(41 * .pi / 180), accuracy: 1e-12)
        XCTAssertEqual(ShopGeometry.countersinkDiameter(depth: depth, toolAngle: 82) ?? 0, 0.5, accuracy: 1e-12)
        XCTAssertNil(ShopGeometry.countersinkDepth(diameter: 0.5, toolAngle: 180))
    }

    func testEdgeChamfer() throws {
        // 90° tool, sharp tip, 0.02 chamfer, tip 0.05 deep: the cone is 0.05 wide at the top, so the center is 0.03 off the edge.
        let chamfer = try XCTUnwrap(ShopGeometry.edgeChamfer(size: 0.02, toolAngle: 90, tipDiameter: 0, depth: 0.05))
        XCTAssertEqual(chamfer.offset, 0.03, accuracy: 1e-12)
        XCTAssertEqual(chamfer.minimumDepth, 0.02, accuracy: 1e-12)
        XCTAssertEqual(chamfer.faceWidth, 0.02 * 2.0.squareRoot(), accuracy: 1e-12)
        XCTAssertFalse(chamfer.tipCutsChamfer)
        // A flat tip adds half its diameter.
        let flat = try XCTUnwrap(ShopGeometry.edgeChamfer(size: 0.02, toolAngle: 90, tipDiameter: 0.04, depth: 0.05))
        XCTAssertEqual(flat.offset, 0.05, accuracy: 1e-12)
        // Too shallow: the tip is above the bottom of the chamfer.
        let shallow = try XCTUnwrap(ShopGeometry.edgeChamfer(size: 0.02, toolAngle: 90, tipDiameter: 0, depth: 0.01))
        XCTAssertTrue(shallow.tipCutsChamfer)
        XCTAssertEqual(shallow.offset, -0.01, accuracy: 1e-12)
        // A 60° tool makes a steeper, deeper chamfer for the same size.
        let sixty = try XCTUnwrap(ShopGeometry.edgeChamfer(size: 0.02, toolAngle: 60, tipDiameter: 0, depth: 0.1))
        XCTAssertEqual(sixty.minimumDepth, 0.02 / tan(.pi / 6), accuracy: 1e-12)
        XCTAssertEqual(sixty.offset, 0.1 * tan(.pi / 6) - 0.02, accuracy: 1e-12)
    }

    func testSineBarAndTaper() throws {
        XCTAssertEqual(ShopGeometry.sineBarStack(length: 5, angle: 30) ?? 0, 2.5, accuracy: 1e-12)
        XCTAssertEqual(ShopGeometry.sineBarAngle(length: 5, stack: 2.5) ?? 0, 30, accuracy: 1e-12)
        XCTAssertNil(ShopGeometry.sineBarAngle(length: 5, stack: 6))
        let taper = try XCTUnwrap(ShopGeometry.taper(large: 1, small: 0.75, length: 3))
        XCTAssertEqual(taper.perUnit, 0.25 / 3, accuracy: 1e-12)
        XCTAssertEqual(taper.perFoot, 1, accuracy: 1e-12)
        XCTAssertEqual(taper.includedAngle, 2 * atan(0.125 / 3) * 180 / .pi, accuracy: 1e-12)
        XCTAssertEqual(taper.halfAngle, taper.includedAngle / 2, accuracy: 1e-12)
        XCTAssertNil(ShopGeometry.taper(large: 0.5, small: 1, length: 3))
    }

    func testThreeWire() throws {
        // 1/4-20: P = 0.05. Best wire 0.02887. Basic pitch diameter 0.2175 (class 2A max).
        let pitch = 0.05
        let wire = try XCTUnwrap(ShopGeometry.bestWire(pitch: pitch))
        XCTAssertEqual(wire, 0.57735 * pitch, accuracy: 1e-6)
        let m = try XCTUnwrap(ShopGeometry.overWires(pitchDiameter: 0.2175, pitch: pitch, wire: wire))
        XCTAssertEqual(m, 0.2175 + 3 * wire - 0.866025 * pitch, accuracy: 1e-6)
        XCTAssertEqual(ShopGeometry.pitchDiameter(overWires: m, pitch: pitch, wire: wire) ?? 0, 0.2175, accuracy: 1e-12)
    }

    func testArcAndCircle() throws {
        let half = try XCTUnwrap(ShopGeometry.arc(radius: 1, angle: 180))
        XCTAssertEqual(half.chord, 2, accuracy: 1e-12)
        XCTAssertEqual(half.sagitta, 1, accuracy: 1e-12)
        XCTAssertEqual(half.arcLength, .pi, accuracy: 1e-12)
        let fromChord = try XCTUnwrap(ShopGeometry.arc(chord: 2, sagitta: 1))
        XCTAssertEqual(fromChord.radius, 1, accuracy: 1e-12)
        XCTAssertEqual(fromChord.angle, 180, accuracy: 1e-9)
        let shallow = try XCTUnwrap(ShopGeometry.arc(chord: 1, sagitta: 0.1))
        XCTAssertEqual(shallow.radius, (0.25 + 0.01) / 0.2, accuracy: 1e-12)
        let deep = try XCTUnwrap(ShopGeometry.arc(chord: 1, sagitta: 2))
        XCTAssertGreaterThan(deep.angle, 180)
        let circle = try XCTUnwrap(ShopGeometry.circle(x1: 1, y1: 0, x2: 0, y2: 1, x3: -1, y3: 0))
        XCTAssertEqual(circle.centerX, 0, accuracy: 1e-12)
        XCTAssertEqual(circle.centerY, 0, accuracy: 1e-12)
        XCTAssertEqual(circle.radius, 1, accuracy: 1e-12)
        XCTAssertEqual(circle.diameter, 2, accuracy: 1e-12)
        XCTAssertNil(ShopGeometry.circle(x1: 0, y1: 0, x2: 1, y2: 1, x3: 2, y3: 2))
    }

    func testConversions() {
        XCTAssertEqual(ShopGeometry.fraction(0.203125).text, "13/64")
        XCTAssertEqual(ShopGeometry.fraction(0.5).text, "1/2")
        XCTAssertEqual(ShopGeometry.fraction(1.5).text, "1 1/2")
        XCTAssertEqual(ShopGeometry.fraction(2).text, "2")
        XCTAssertEqual(ShopGeometry.fraction(0.201).text, "13/64")
        XCTAssertEqual(ShopGeometry.fraction(0.201).error, 0.203125 - 0.201, accuracy: 1e-12)
        XCTAssertEqual(ShopGeometry.fraction(-0.25).text, "-1/4")
        let dms = ShopGeometry.dms(30.5125)
        XCTAssertEqual(dms.degrees, 30)
        XCTAssertEqual(dms.minutes, 30)
        XCTAssertEqual(dms.seconds, 45, accuracy: 1e-6)
        XCTAssertEqual(ShopGeometry.decimalDegrees(degrees: 30, minutes: 30, seconds: 45), 30.5125, accuracy: 1e-12)
    }

    func testRightTriangleHeightToHypotenuse() throws {
        // 3-4-5: h = 3·4/5 = 2.4, pieces 9/5 and 16/5.
        let t = try XCTUnwrap(ShopGeometry.rightTriangle(a: 3, b: 4, c: 0, theta: 0))
        XCTAssertEqual(t.h, 2.4, accuracy: 1e-12)
        XCTAssertEqual(t.segmentA, 1.8, accuracy: 1e-12)
        XCTAssertEqual(t.segmentB, 3.2, accuracy: 1e-12)
        XCTAssertEqual(t.segmentA + t.segmentB, t.c, accuracy: 1e-12)
        // h with each other value gives the same triangle back.
        for solved in [
            ShopGeometry.rightTriangle(a: 3, b: 0, c: 0, theta: 0, h: 2.4),
            ShopGeometry.rightTriangle(a: 0, b: 4, c: 0, theta: 0, h: 2.4),
            ShopGeometry.rightTriangle(a: 0, b: 0, c: 0, theta: t.theta, h: 2.4),
        ] {
            let s = try XCTUnwrap(solved)
            XCTAssertEqual(s.a, 3, accuracy: 1e-9)
            XCTAssertEqual(s.b, 4, accuracy: 1e-9)
            XCTAssertEqual(s.c, 5, accuracy: 1e-9)
        }
        // C and h: the triangle with θ at most 45° (A is the long side).
        let fromC = try XCTUnwrap(ShopGeometry.rightTriangle(a: 0, b: 0, c: 5, theta: 0, h: 2.4))
        XCTAssertEqual(fromC.a, 4, accuracy: 1e-9)
        XCTAssertEqual(fromC.b, 3, accuracy: 1e-9)
        XCTAssertNil(ShopGeometry.rightTriangle(a: 0, b: 0, c: 4, theta: 0, h: 2.4))
        XCTAssertNil(ShopGeometry.rightTriangle(a: 2, b: 0, c: 0, theta: 0, h: 2.4))
    }

    func testEdgeChamferDepthFromOffsetAndConeCheck() throws {
        // 90° tool, sharp tip, C 0.02, Z 0.05: X = 0.05 − 0.02 = 0.03, and back.
        let z = try XCTUnwrap(ShopGeometry.edgeChamferDepth(size: 0.02, toolAngle: 90, tipDiameter: 0, offset: 0.03))
        XCTAssertEqual(z, 0.05, accuracy: 1e-12)
        XCTAssertNil(ShopGeometry.edgeChamferDepth(size: 0.02, toolAngle: 90, tipDiameter: 0.1, offset: 0))
        let chamfer = try XCTUnwrap(ShopGeometry.edgeChamfer(size: 0.02, toolAngle: 90, tipDiameter: 0.01, depth: 0.05))
        XCTAssertEqual(chamfer.topRadius, 0.055, accuracy: 1e-12)
        XCTAssertFalse(chamfer.coneTooWide(toolDiameter: 0.25))
        XCTAssertTrue(chamfer.coneTooWide(toolDiameter: 0.1))
        XCTAssertFalse(chamfer.coneTooWide(toolDiameter: 0))
    }

    func testBasicPitchDiameter() throws {
        // 1/4-20: E = 0.25 − 0.649519 × 0.05 = 0.217524.
        let e = try XCTUnwrap(ShopGeometry.basicPitchDiameter(major: 0.25, pitch: 0.05))
        XCTAssertEqual(e, 0.217524, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(ShopGeometry.majorDiameter(pitchDiameter: e, pitch: 0.05)), 0.25, accuracy: 1e-12)
        // E = M − 3W + 0.866025P matches overWires.
        let m = try XCTUnwrap(ShopGeometry.overWires(pitchDiameter: e, pitch: 0.05, wire: 0.02887))
        XCTAssertEqual(e, m - 3 * 0.02887 + 0.866025 * 0.05, accuracy: 1e-6)
    }

    func testArcFromAnyTwo() throws {
        let full = try XCTUnwrap(ShopGeometry.arc(radius: 2, angle: 60))
        let values = [("R", full.radius), ("θ", full.angle), ("C", full.chord), ("H", full.sagitta), ("S", full.arcLength)]
        for i in 0..<values.count {
            for j in (i + 1)..<values.count {
                var given = ["R": 0.0, "θ": 0, "C": 0, "H": 0, "S": 0]
                given[values[i].0] = values[i].1
                given[values[j].0] = values[j].1
                let arc = try XCTUnwrap(
                    ShopGeometry.arc(radius: given["R"]!, angle: given["θ"]!, chord: given["C"]!, sagitta: given["H"]!, length: given["S"]!),
                    "\(values[i].0) and \(values[j].0)"
                )
                XCTAssertEqual(arc.radius, 2, accuracy: 1e-6, "\(values[i].0) and \(values[j].0)")
                XCTAssertEqual(arc.angle, 60, accuracy: 1e-6, "\(values[i].0) and \(values[j].0)")
            }
        }
        XCTAssertNil(ShopGeometry.arc(radius: 1, angle: 0, chord: 3, sagitta: 0, length: 0))
        XCTAssertNil(ShopGeometry.arc(radius: 0, angle: 0, chord: 3, sagitta: 0, length: 2))
    }

    func testTaperFromAnyThree() throws {
        // D 1, d 0.5, L 1: 0.5 per unit, 28.0725° included, 6 per foot.
        let full = try XCTUnwrap(ShopGeometry.taper(large: 1, small: 0.5, length: 1, perUnit: 0))
        XCTAssertEqual(full.perUnit, 0.5, accuracy: 1e-12)
        XCTAssertEqual(full.includedAngle, 28.0725, accuracy: 1e-4)
        XCTAssertEqual(full.perFoot, 6, accuracy: 1e-12)
        let p = try XCTUnwrap(ShopGeometry.taperPerUnit(includedAngle: full.includedAngle))
        XCTAssertEqual(p, 0.5, accuracy: 1e-12)
        for solved in [
            ShopGeometry.taper(large: 1, small: 0.5, length: 0, perUnit: 0.5),
            ShopGeometry.taper(large: 1, small: 0, length: 1, perUnit: 0.5),
            ShopGeometry.taper(large: 0, small: 0.5, length: 1, perUnit: 0.5),
        ] {
            let s = try XCTUnwrap(solved)
            XCTAssertEqual(s.large, 1, accuracy: 1e-12)
            XCTAssertEqual(s.small, 0.5, accuracy: 1e-12)
            XCTAssertEqual(s.length, 1, accuracy: 1e-12)
        }
        // 0.75 per foot is 3.5798° included.
        let perFoot = try XCTUnwrap(ShopGeometry.taper(large: 1, small: 0, length: 4, perUnit: 0.75 / 12))
        XCTAssertEqual(perFoot.includedAngle, 3.5798, accuracy: 1e-4)
        XCTAssertNil(ShopGeometry.taper(large: 1, small: 0, length: 20, perUnit: 0.5))
        XCTAssertNil(ShopGeometry.taper(large: 0.5, small: 1, length: 1, perUnit: 0))
    }
}
