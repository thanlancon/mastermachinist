import Foundation

/// Point measurements, as read off an optical comparator or any X/Y readout.
/// Every value is in whatever unit the readout uses; angles are in degrees.
public enum ComparatorGeometry {
    public struct Point: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public init(_ x: Double, _ y: Double) {
            self.x = x
            self.y = y
        }
    }

    private static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }

    // MARK: Point to point

    public struct PointToPoint: Equatable, Sendable {
        public var distance: Double
        public var dx: Double
        public var dy: Double
        /// Direction from the first point to the second, from +X, counterclockwise, in (-180, 180].
        public var angle: Double
    }

    public static func pointToPoint(_ a: Point, _ b: Point) -> PointToPoint {
        let dx = b.x - a.x, dy = b.y - a.y
        return PointToPoint(distance: (dx * dx + dy * dy).squareRoot(), dx: dx, dy: dy, angle: degrees(atan2(dy, dx)))
    }

    // MARK: Line intersection

    public struct Intersection: Equatable, Sendable {
        public var point: Point
        /// The angle between the two lines on the side of the measured points (0 to 180).
        public var angle: Double
    }

    /// Where the line through a1, a2 meets the line through b1, b2. Nil when either line has two equal points
    /// or the lines are parallel.
    public static func intersection(_ a1: Point, _ a2: Point, _ b1: Point, _ b2: Point) -> Intersection? {
        let ax = a2.x - a1.x, ay = a2.y - a1.y, bx = b2.x - b1.x, by = b2.y - b1.y
        let la = (ax * ax + ay * ay).squareRoot(), lb = (bx * bx + by * by).squareRoot()
        guard la > 1e-12, lb > 1e-12 else { return nil }
        let cross = ax * by - ay * bx
        guard abs(cross) > 1e-10 * la * lb else { return nil }
        let t = ((b1.x - a1.x) * by - (b1.y - a1.y) * bx) / cross
        let p = Point(a1.x + t * ax, a1.y + t * ay)
        // Rays from the corner toward the middle of each pair of measured points.
        let ma = Point((a1.x + a2.x) / 2 - p.x, (a1.y + a2.y) / 2 - p.y)
        let mb = Point((b1.x + b2.x) / 2 - p.x, (b1.y + b2.y) / 2 - p.y)
        var angle: Double
        if hypot(ma.x, ma.y) < 1e-12 || hypot(mb.x, mb.y) < 1e-12 {
            angle = degrees(acos(min(1, abs(ax * bx + ay * by) / (la * lb))))
        } else {
            let dot = (ma.x * mb.x + ma.y * mb.y) / (hypot(ma.x, ma.y) * hypot(mb.x, mb.y))
            angle = degrees(acos(max(-1, min(1, dot))))
        }
        return Intersection(point: p, angle: angle)
    }

    // MARK: Point to line

    public struct PointToLine: Equatable, Sendable {
        /// Square (shortest) distance from the point to the line.
        public var distance: Double
        /// Where that square line meets the line.
        public var foot: Point
    }

    /// Distance from p to the line through a and b. Nil when a and b are the same point.
    public static func pointToLine(_ p: Point, _ a: Point, _ b: Point) -> PointToLine? {
        let dx = b.x - a.x, dy = b.y - a.y
        let l2 = dx * dx + dy * dy
        guard l2 > 1e-24 else { return nil }
        let t = ((p.x - a.x) * dx + (p.y - a.y) * dy) / l2
        let foot = Point(a.x + t * dx, a.y + t * dy)
        return PointToLine(distance: hypot(p.x - foot.x, p.y - foot.y), foot: foot)
    }

    // MARK: Line to line

    public struct LineToLine: Equatable, Sendable {
        /// Average distance from the second line's points to the first line.
        public var gap: Double
        /// How much farther one of the second line's points is from the first line than the other.
        public var offParallel: Double
        /// Angle between the lines (0 to 90).
        public var angle: Double
    }

    /// Two edges that should be parallel: the line through a1, a2 and the line through b1, b2.
    public static func lineToLine(_ a1: Point, _ a2: Point, _ b1: Point, _ b2: Point) -> LineToLine? {
        let ax = a2.x - a1.x, ay = a2.y - a1.y, bx = b2.x - b1.x, by = b2.y - b1.y
        let la = (ax * ax + ay * ay).squareRoot(), lb = (bx * bx + by * by).squareRoot()
        guard la > 1e-12, lb > 1e-12 else { return nil }
        // Signed distances, so a line that crosses the other is not called "parallel".
        let d1 = (ax * (b1.y - a1.y) - ay * (b1.x - a1.x)) / la
        let d2 = (ax * (b2.y - a1.y) - ay * (b2.x - a1.x)) / la
        let angle = degrees(acos(min(1, abs(ax * bx + ay * by) / (la * lb))))
        return LineToLine(gap: abs(d1 + d2) / 2, offParallel: abs(d1 - d2), angle: angle)
    }

    // MARK: Circles

    /// The circle through three points (nil when they are in a line).
    public static func circle(_ p1: Point, _ p2: Point, _ p3: Point) -> ShopGeometry.Circle? {
        ShopGeometry.circle(x1: p1.x, y1: p1.y, x2: p2.x, y2: p2.y, x3: p3.x, y3: p3.y)
    }

    public struct CircleToCircle: Equatable, Sendable {
        public var centerDistance: Double
        public var dx: Double
        public var dy: Double
        /// Edge to edge along the line between centers; negative when the circles overlap.
        public var edgeGap: Double
    }

    public static func circleToCircle(_ a: ShopGeometry.Circle, _ b: ShopGeometry.Circle) -> CircleToCircle {
        let dx = b.centerX - a.centerX, dy = b.centerY - a.centerY
        let d = (dx * dx + dy * dy).squareRoot()
        return CircleToCircle(centerDistance: d, dx: dx, dy: dy, edgeGap: d - a.radius - b.radius)
    }

    public struct BestFit: Equatable, Sendable {
        public var circle: ShopGeometry.Circle
        /// Largest minus smallest distance from the center to the points.
        public var roundness: Double
    }

    /// Least-squares circle through three or more points. Nil with fewer than three points or when they are in a line.
    public static func bestFitCircle(_ points: [Point]) -> BestFit? {
        guard points.count >= 3 else { return nil }
        let n = Double(points.count)
        let mx = points.map(\.x).reduce(0, +) / n, my = points.map(\.y).reduce(0, +) / n
        // Fit u² + v² + D·u + E·v + F = 0 around the centroid (Kåsa).
        var suu = 0.0, svv = 0.0, suv = 0.0, su = 0.0, sv = 0.0, suz = 0.0, svz = 0.0, sz = 0.0
        for p in points {
            let u = p.x - mx, v = p.y - my, z = u * u + v * v
            suu += u * u; svv += v * v; suv += u * v; su += u; sv += v
            suz += u * z; svz += v * z; sz += z
        }
        // Normal equations: [suu suv su; suv svv sv; su sv n] [D E F] = -[suz svz sz]
        let m = [[suu, suv, su], [suv, svv, sv], [su, sv, n]]
        let rhs = [-suz, -svz, -sz]
        func det(_ a: [[Double]]) -> Double {
            a[0][0] * (a[1][1] * a[2][2] - a[1][2] * a[2][1])
                - a[0][1] * (a[1][0] * a[2][2] - a[1][2] * a[2][0])
                + a[0][2] * (a[1][0] * a[2][1] - a[1][1] * a[2][0])
        }
        let d = det(m)
        let scale = max(suu, svv, 1e-300)
        guard abs(d) > 1e-12 * scale * scale * n else { return nil }
        func replaced(_ column: Int) -> [[Double]] {
            var a = m
            for row in 0..<3 { a[row][column] = rhs[row] }
            return a
        }
        let dCoef = det(replaced(0)) / d, eCoef = det(replaced(1)) / d, fCoef = det(replaced(2)) / d
        let cu = -dCoef / 2, cv = -eCoef / 2
        let r2 = cu * cu + cv * cv - fCoef
        guard r2 > 0 else { return nil }
        let cx = cu + mx, cy = cv + my
        let radii = points.map { hypot($0.x - cx, $0.y - cy) }
        return BestFit(circle: ShopGeometry.Circle(centerX: cx, centerY: cy, radius: r2.squareRoot()),
                       roundness: (radii.max() ?? 0) - (radii.min() ?? 0))
    }

    /// Direction of p from a center, from +X, counterclockwise, in [0, 360).
    public static func angle(of p: Point, from centerX: Double, _ centerY: Double) -> Double {
        let a = degrees(atan2(p.y - centerY, p.x - centerX))
        return a < 0 ? a + 360 : a
    }
}
