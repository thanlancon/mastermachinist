import XCTest
@testable import MachinistCore

final class ComparatorTests: XCTestCase {
    typealias P = ComparatorGeometry.Point

    func testPointToPoint() {
        let r = ComparatorGeometry.pointToPoint(P(1, 1), P(4, 5))
        XCTAssertEqual(r.distance, 5, accuracy: 1e-12)
        XCTAssertEqual(r.dx, 3, accuracy: 1e-12)
        XCTAssertEqual(r.dy, 4, accuracy: 1e-12)
        XCTAssertEqual(r.angle, 53.1301, accuracy: 1e-4)
    }

    func testIntersectionAndCornerAngle() throws {
        // A horizontal edge and a vertical edge meet at (2, 0): a square corner.
        let r = try XCTUnwrap(ComparatorGeometry.intersection(P(0, 0), P(1, 0), P(2, 1), P(2, 3)))
        XCTAssertEqual(r.point.x, 2, accuracy: 1e-12)
        XCTAssertEqual(r.point.y, 0, accuracy: 1e-12)
        XCTAssertEqual(r.angle, 90, accuracy: 1e-9)
        // Two edges running away from a 60° corner at the origin.
        let c = try XCTUnwrap(ComparatorGeometry.intersection(P(1, 0), P(2, 0), P(cos(.pi / 3), sin(.pi / 3)), P(2 * cos(.pi / 3), 2 * sin(.pi / 3))))
        XCTAssertEqual(c.point.x, 0, accuracy: 1e-9)
        XCTAssertEqual(c.point.y, 0, accuracy: 1e-9)
        XCTAssertEqual(c.angle, 60, accuracy: 1e-9)
        // An obtuse corner keeps its real angle.
        let o = try XCTUnwrap(ComparatorGeometry.intersection(P(1, 0), P(2, 0), P(-1, 1), P(-2, 2)))
        XCTAssertEqual(o.angle, 135, accuracy: 1e-9)
        XCTAssertNil(ComparatorGeometry.intersection(P(0, 0), P(1, 0), P(0, 1), P(1, 1)), "Parallel lines never meet")
        XCTAssertNil(ComparatorGeometry.intersection(P(0, 0), P(0, 0), P(0, 1), P(1, 1)))
    }

    func testPointToLine() throws {
        let r = try XCTUnwrap(ComparatorGeometry.pointToLine(P(3, 4), P(0, 0), P(10, 0)))
        XCTAssertEqual(r.distance, 4, accuracy: 1e-12)
        XCTAssertEqual(r.foot.x, 3, accuracy: 1e-12)
        XCTAssertEqual(r.foot.y, 0, accuracy: 1e-12)
        XCTAssertNil(ComparatorGeometry.pointToLine(P(3, 4), P(1, 1), P(1, 1)))
    }

    func testLineToLine() throws {
        let r = try XCTUnwrap(ComparatorGeometry.lineToLine(P(0, 0), P(10, 0), P(0, 1), P(10, 1.1)))
        XCTAssertEqual(r.gap, 1.05, accuracy: 1e-12)
        XCTAssertEqual(r.offParallel, 0.1, accuracy: 1e-12)
        XCTAssertEqual(r.angle, 0.5729, accuracy: 1e-4)
    }

    func testCircleToCircle() throws {
        let a = try XCTUnwrap(ComparatorGeometry.circle(P(2, 0), P(0, 2), P(-2, 0)))
        let b = try XCTUnwrap(ComparatorGeometry.circle(P(13, 0), P(10, 3), P(7, 0)))
        let r = ComparatorGeometry.circleToCircle(a, b)
        XCTAssertEqual(r.centerDistance, 10, accuracy: 1e-9)
        XCTAssertEqual(r.edgeGap, 5, accuracy: 1e-9)
    }

    func testBestFitCircle() throws {
        // Points on a circle centered at (1, 2), radius 3.
        let exact = (0..<6).map { i -> P in
            let t = Double(i) * .pi / 3 + 0.2
            return P(1 + 3 * cos(t), 2 + 3 * sin(t))
        }
        let fit = try XCTUnwrap(ComparatorGeometry.bestFitCircle(exact))
        XCTAssertEqual(fit.circle.centerX, 1, accuracy: 1e-9)
        XCTAssertEqual(fit.circle.centerY, 2, accuracy: 1e-9)
        XCTAssertEqual(fit.circle.diameter, 6, accuracy: 1e-9)
        XCTAssertEqual(fit.roundness, 0, accuracy: 1e-9)
        // Three points give the same circle as the 3-point card.
        let three = try XCTUnwrap(ComparatorGeometry.bestFitCircle([P(2, 0), P(0, 2), P(-2, 0)]))
        XCTAssertEqual(three.circle.diameter, 4, accuracy: 1e-9)
        // A bump shows as roundness.
        var bumped = exact
        bumped[0] = P(1 + 3.01 * cos(0.2), 2 + 3.01 * sin(0.2))
        XCTAssertGreaterThan(try XCTUnwrap(ComparatorGeometry.bestFitCircle(bumped)).roundness, 0.005)
        XCTAssertNil(ComparatorGeometry.bestFitCircle([P(0, 0), P(1, 1)]))
        XCTAssertNil(ComparatorGeometry.bestFitCircle([P(0, 0), P(1, 1), P(2, 2), P(3, 3)]), "Points in a line")
    }

    func testHoleAngle() {
        XCTAssertEqual(ComparatorGeometry.angle(of: P(0, -1), from: 0, 0), 270, accuracy: 1e-12)
        XCTAssertEqual(ComparatorGeometry.angle(of: P(1, 1), from: 0, 0), 45, accuracy: 1e-12)
    }
}
