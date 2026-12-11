import Foundation

/// Shop math for the Math cards. Lengths are in whatever unit the person types; every length
/// on one card uses the same unit. Angles are in degrees.
public enum ShopGeometry {
    static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
    static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }

    // MARK: Right triangle

    /// A right triangle. A is the side next to angle θ, B the side across from it, C the hypotenuse.
    /// θ is between A and C; the other sharp angle is 90 − θ. h is the height from the square corner
    /// to the hypotenuse, square to it.
    public struct RightTriangle: Equatable, Sendable {
        public var a: Double
        public var b: Double
        public var c: Double
        public var theta: Double
        public var otherAngle: Double { 90 - theta }
        public var area: Double { a * b / 2 }
        /// Height from the square corner to the hypotenuse: A·B/C.
        public var h: Double { a * b / c }
        /// The piece of the hypotenuse that h cuts off next to A (at the θ corner): A²/C.
        public var segmentA: Double { a * a / c }
        /// The piece of the hypotenuse next to B: B²/C.
        public var segmentB: Double { b * b / c }
    }

    /// Solves a right triangle from any two values. Pass 0 for a value you don't have.
    /// Returns nil when fewer than two are given, when only angles are given, or when the values can't form a triangle.
    /// With C and h, two triangles fit (θ and 90 − θ); the one with θ at most 45° is returned.
    public static func rightTriangle(a: Double, b: Double, c: Double, theta: Double, h: Double = 0) -> RightTriangle? {
        let hasA = a > 0, hasB = b > 0, hasC = c > 0, hasT = theta > 0 && theta < 90, hasH = h > 0
        let t = radians(theta)
        var result: RightTriangle?
        if hasA && hasB {
            result = RightTriangle(a: a, b: b, c: (a * a + b * b).squareRoot(), theta: degrees(atan2(b, a)))
        } else if hasA && hasC {
            guard c > a else { return nil }
            result = RightTriangle(a: a, b: (c * c - a * a).squareRoot(), c: c, theta: degrees(acos(a / c)))
        } else if hasB && hasC {
            guard c > b else { return nil }
            result = RightTriangle(a: (c * c - b * b).squareRoot(), b: b, c: c, theta: degrees(asin(b / c)))
        } else if hasA && hasT {
            result = RightTriangle(a: a, b: a * tan(t), c: a / cos(t), theta: theta)
        } else if hasB && hasT {
            result = RightTriangle(a: b / tan(t), b: b, c: b / sin(t), theta: theta)
        } else if hasC && hasT {
            result = RightTriangle(a: c * cos(t), b: c * sin(t), c: c, theta: theta)
        } else if hasH && hasA {
            guard h < a else { return nil }
            return rightTriangle(a: a, b: 0, c: 0, theta: degrees(asin(h / a)))
        } else if hasH && hasB {
            guard h < b else { return nil }
            return rightTriangle(a: 0, b: b, c: 0, theta: degrees(acos(h / b)))
        } else if hasH && hasC {
            guard 2 * h <= c else { return nil }
            return rightTriangle(a: 0, b: 0, c: c, theta: degrees(asin(2 * h / c)) / 2)
        } else if hasH && hasT {
            return rightTriangle(a: h / sin(t), b: 0, c: 0, theta: theta)
        }
        return result
    }

    // MARK: Bolt circle

    public struct BoltHole: Equatable, Sendable {
        public var number: Int
        public var angle: Double
        public var x: Double
        public var y: Double
    }

    /// Holes evenly spaced on a circle of diameter D, starting at angle S (0° is +X, counterclockwise),
    /// around center (X, Y).
    public static func boltCircle(diameter: Double, count: Int, startAngle: Double, centerX: Double = 0, centerY: Double = 0) -> [BoltHole] {
        guard diameter > 0, count > 0, count <= 360 else { return [] }
        let r = diameter / 2
        return (0..<count).map { index in
            let angle = startAngle + 360 * Double(index) / Double(count)
            let t = radians(angle)
            return BoltHole(number: index + 1, angle: angle, x: centerX + r * cos(t), y: centerY + r * sin(t))
        }
    }

    /// Straight-line distance between two neighbouring holes.
    public static func boltSpacing(diameter: Double, count: Int) -> Double? {
        guard diameter > 0, count > 1 else { return nil }
        return diameter * sin(.pi / Double(count))
    }

    // MARK: Countersink and spot drill

    /// Depth Z for a countersink of top diameter D with a tool of included angle α and tip diameter T (0 for a sharp point).
    public static func countersinkDepth(diameter: Double, toolAngle: Double, tipDiameter: Double = 0) -> Double? {
        guard diameter > tipDiameter, toolAngle > 0, toolAngle < 180 else { return nil }
        return (diameter - tipDiameter) / 2 / tan(radians(toolAngle / 2))
    }

    /// Top diameter D a countersink reaches at depth Z.
    public static func countersinkDiameter(depth: Double, toolAngle: Double, tipDiameter: Double = 0) -> Double? {
        guard depth >= 0, toolAngle > 0, toolAngle < 180 else { return nil }
        return tipDiameter + 2 * depth * tan(radians(toolAngle / 2))
    }

    // MARK: Edge chamfer

    public struct EdgeChamfer: Equatable, Sendable {
        /// Tool center from the part edge, measured away from the part. Negative means over the part.
        public var offset: Double
        /// Smallest Z that keeps the tool tip below the chamfer.
        public var minimumDepth: Double
        /// Width of the chamfer face along its slope.
        public var faceWidth: Double
        /// True when Z is too shallow: the tip would cut the chamfer face and leave a step.
        public var tipCutsChamfer: Bool
        /// Radius of the tool's cone where it crosses the top face: T/2 + Z·tan(α/2).
        public var topRadius: Double = 0

        /// True when the cone at the top face is wider than the tool body of diameter D, so the cone can't reach.
        public func coneTooWide(toolDiameter: Double) -> Bool {
            toolDiameter > 0 && topRadius > toolDiameter / 2 + 1e-12
        }
    }

    /// An edge chamfer of size C (width on the top face) cut with a chamfer tool of included angle α
    /// (the chamfer angle is the tool angle) and tip diameter T, with the tip at depth Z below the top.
    /// The cone's radius at the top face is T/2 + Z·tan(α/2), so the tool center sits that far minus C from the edge.
    public static func edgeChamfer(size: Double, toolAngle: Double, tipDiameter: Double, depth: Double) -> EdgeChamfer? {
        guard size > 0, toolAngle > 0, toolAngle < 180, tipDiameter >= 0, depth >= 0 else { return nil }
        let half = tan(radians(toolAngle / 2))
        let offset = tipDiameter / 2 + depth * half - size
        let minimum = size / half
        let face = size / sin(radians(toolAngle / 2))
        return EdgeChamfer(offset: offset, minimumDepth: minimum, faceWidth: face, tipCutsChamfer: depth + 1e-12 < minimum, topRadius: tipDiameter / 2 + depth * half)
    }

    /// The Z depth that puts the tool center at offset X from the part wall for an edge chamfer of size C.
    /// Z = (X + C − T/2) / tan(α/2). Nil when that would put the tip above the top face.
    public static func edgeChamferDepth(size: Double, toolAngle: Double, tipDiameter: Double, offset: Double) -> Double? {
        guard size > 0, toolAngle > 0, toolAngle < 180, tipDiameter >= 0 else { return nil }
        let depth = (offset + size - tipDiameter / 2) / tan(radians(toolAngle / 2))
        return depth >= 0 ? depth : nil
    }

    // MARK: Sine bar

    /// Gauge block stack H that sets a sine bar of length L to angle θ.
    public static func sineBarStack(length: Double, angle: Double) -> Double? {
        guard length > 0, angle >= 0, angle < 90 else { return nil }
        return length * sin(radians(angle))
    }

    /// Angle a stack of height H sets on a sine bar of length L.
    public static func sineBarAngle(length: Double, stack: Double) -> Double? {
        guard length > 0, stack >= 0, stack < length else { return nil }
        return degrees(asin(stack / length))
    }

    // MARK: Taper

    public struct Taper: Equatable, Sendable {
        public var includedAngle: Double
        public var halfAngle: Double { includedAngle / 2 }
        /// Diameter change per unit of length.
        public var perUnit: Double
        /// Diameter change per 12 units of length (taper per foot when lengths are inches).
        public var perFoot: Double { perUnit * 12 }
    }

    /// A taper from large diameter D to small diameter d over length L.
    public static func taper(large: Double, small: Double, length: Double) -> Taper? {
        guard large > small, small >= 0, length > 0 else { return nil }
        let perUnit = (large - small) / length
        return Taper(includedAngle: degrees(2 * atan(perUnit / 2)), perUnit: perUnit)
    }

    /// A taper with all four sizes known.
    public struct TaperSolution: Equatable, Sendable {
        public var large: Double
        public var small: Double
        public var length: Double
        /// Diameter change per unit of length.
        public var perUnit: Double
        public var includedAngle: Double { degrees(2 * atan(perUnit / 2)) }
        public var perFoot: Double { perUnit * 12 }
    }

    /// Diameter change per unit of length for a taper with this included angle.
    public static func taperPerUnit(includedAngle: Double) -> Double? {
        guard includedAngle > 0, includedAngle < 180 else { return nil }
        return 2 * tan(radians(includedAngle / 2))
    }

    /// Solves a taper from any three of large diameter D, small diameter d, length L and taper per unit.
    /// Pass 0 for the one you don't have. Nil when the values can't make a taper (D must be larger than d).
    public static func taper(large: Double, small: Double, length: Double, perUnit: Double) -> TaperSolution? {
        let hasD = large > 0, hasd = small > 0, hasL = length > 0, hasP = perUnit > 0
        var solution: TaperSolution?
        if hasD && hasd && hasL {
            solution = TaperSolution(large: large, small: small, length: length, perUnit: (large - small) / length)
        } else if hasD && hasd && hasP {
            solution = TaperSolution(large: large, small: small, length: (large - small) / perUnit, perUnit: perUnit)
        } else if hasD && hasL && hasP {
            solution = TaperSolution(large: large, small: large - perUnit * length, length: length, perUnit: perUnit)
        } else if hasd && hasL && hasP {
            solution = TaperSolution(large: small + perUnit * length, small: small, length: length, perUnit: perUnit)
        }
        guard let solution, solution.large > solution.small, solution.small >= 0, solution.length > 0, solution.perUnit > 0 else { return nil }
        return solution
    }

    // MARK: Three-wire thread measurement

    /// Best wire size for a 60° thread of pitch P: it touches the flanks at the pitch diameter.
    public static func bestWire(pitch: Double) -> Double? {
        guard pitch > 0 else { return nil }
        return pitch / (2 * cos(radians(30)))
    }

    /// Measurement over three wires M for a 60° thread with pitch diameter E, pitch P, and wire W.
    public static func overWires(pitchDiameter: Double, pitch: Double, wire: Double) -> Double? {
        guard pitchDiameter > 0, pitch > 0, wire > 0 else { return nil }
        return pitchDiameter - pitch / (2 * tan(radians(30))) + 3 * wire
    }

    /// Basic pitch diameter of a 60° thread with major diameter D and pitch P: D − 0.649519·P.
    public static func basicPitchDiameter(major: Double, pitch: Double) -> Double? {
        guard major > 0, pitch > 0 else { return nil }
        let e = major - pitch * 3 * 3.0.squareRoot() / 8
        return e > 0 ? e : nil
    }

    /// Basic major diameter of a 60° thread with pitch diameter E: E + 0.649519·P.
    public static func majorDiameter(pitchDiameter: Double, pitch: Double) -> Double? {
        guard pitchDiameter > 0, pitch > 0 else { return nil }
        return pitchDiameter + pitch * 3 * 3.0.squareRoot() / 8
    }

    /// Pitch diameter E from a measurement over wires M.
    public static func pitchDiameter(overWires: Double, pitch: Double, wire: Double) -> Double? {
        guard overWires > 0, pitch > 0, wire > 0 else { return nil }
        return overWires + pitch / (2 * tan(radians(30))) - 3 * wire
    }

    // MARK: Circle and arc

    public struct Arc: Equatable, Sendable {
        public var radius: Double
        public var angle: Double
        public var chord: Double
        public var arcLength: Double
        public var sagitta: Double
    }

    /// An arc of radius R spanning angle θ.
    public static func arc(radius: Double, angle: Double) -> Arc? {
        guard radius > 0, angle > 0, angle <= 360 else { return nil }
        let t = radians(angle)
        return Arc(
            radius: radius,
            angle: angle,
            chord: 2 * radius * sin(t / 2),
            arcLength: radius * t,
            sagitta: radius * (1 - cos(t / 2))
        )
    }

    /// The arc with chord C and height (sagitta) H. The arc is at most a half circle when H ≤ C/2.
    public static func arc(chord: Double, sagitta: Double) -> Arc? {
        guard chord > 0, sagitta > 0 else { return nil }
        let radius = (chord * chord / 4 + sagitta * sagitta) / (2 * sagitta)
        var angle = degrees(2 * asin(min(1, chord / (2 * radius))))
        if sagitta > radius { angle = 360 - angle }
        return arc(radius: radius, angle: angle)
    }

    /// Solves an arc from any two of radius R, angle θ, chord C, height (sagitta) H and arc length S.
    /// Pass 0 for the values you don't have. Chord and radius give the arc of at most a half circle.
    /// Height and arc length solve arcs up to about 267°.
    public static func arc(radius: Double, angle: Double, chord: Double, sagitta: Double, length: Double) -> Arc? {
        let hasR = radius > 0, hasA = angle > 0 && angle <= 360, hasC = chord > 0, hasH = sagitta > 0, hasS = length > 0
        if hasR && hasA { return arc(radius: radius, angle: angle) }
        if hasR && hasC {
            guard chord <= 2 * radius + 1e-12 else { return nil }
            return arc(radius: radius, angle: degrees(2 * asin(min(1, chord / (2 * radius)))))
        }
        if hasR && hasH {
            guard sagitta <= 2 * radius + 1e-12 else { return nil }
            return arc(radius: radius, angle: degrees(2 * acos(max(-1, 1 - sagitta / radius))))
        }
        if hasR && hasS { return arc(radius: radius, angle: degrees(length / radius)) }
        if hasA && hasC {
            let half = radians(angle) / 2
            guard sin(half) > 1e-12 else { return nil }
            return arc(radius: chord / (2 * sin(half)), angle: angle)
        }
        if hasA && hasH {
            let half = radians(angle) / 2
            return arc(radius: sagitta / (1 - cos(half)), angle: angle)
        }
        if hasA && hasS { return arc(radius: length / radians(angle), angle: angle) }
        if hasC && hasH { return arc(chord: chord, sagitta: sagitta) }
        if hasC && hasS {
            // C/S = sin(t)/t with t = θ/2, which falls from 1 to 0 as t goes from 0 to π.
            let ratio = chord / length
            guard ratio < 1 else { return nil }
            guard let t = bisect(0, .pi, target: ratio, increasing: false, f: { sin($0) / $0 }) else { return nil }
            return arc(radius: length / (2 * t), angle: degrees(2 * t))
        }
        if hasH && hasS {
            // H/S = (1 − cos t)/(2t), which rises from 0 up to t ≈ 2.3311.
            let ratio = sagitta / length
            guard let t = bisect(1e-9, 2.3311, target: ratio, increasing: true, f: { (1 - cos($0)) / (2 * $0) }) else { return nil }
            return arc(radius: length / (2 * t), angle: degrees(2 * t))
        }
        return nil
    }

    /// Finds x in [low, high] where a monotonic f(x) equals target. Nil when target is out of range.
    static func bisect(_ low: Double, _ high: Double, target: Double, increasing: Bool, f: (Double) -> Double) -> Double? {
        var lo = low, hi = high
        let fLo = f(lo.isZero ? 1e-12 : lo), fHi = f(hi)
        let minimum = min(fLo, fHi), maximum = max(fLo, fHi)
        guard target >= minimum - 1e-12, target <= maximum + 1e-12 else { return nil }
        for _ in 0..<200 {
            let mid = (lo + hi) / 2
            let value = f(mid)
            if (value < target) == increasing { lo = mid } else { hi = mid }
        }
        return (lo + hi) / 2
    }

    public struct Circle: Equatable, Sendable {
        public var centerX: Double
        public var centerY: Double
        public var radius: Double
        public var diameter: Double { radius * 2 }
    }

    /// The circle through three points. Nil when the points are in a line.
    public static func circle(x1: Double, y1: Double, x2: Double, y2: Double, x3: Double, y3: Double) -> Circle? {
        let d = 2 * (x1 * (y2 - y3) + x2 * (y3 - y1) + x3 * (y1 - y2))
        guard abs(d) > 1e-12 else { return nil }
        let s1 = x1 * x1 + y1 * y1, s2 = x2 * x2 + y2 * y2, s3 = x3 * x3 + y3 * y3
        let cx = (s1 * (y2 - y3) + s2 * (y3 - y1) + s3 * (y1 - y2)) / d
        let cy = (s1 * (x3 - x2) + s2 * (x1 - x3) + s3 * (x2 - x1)) / d
        let r = ((x1 - cx) * (x1 - cx) + (y1 - cy) * (y1 - cy)).squareRoot()
        return Circle(centerX: cx, centerY: cy, radius: r)
    }

    // MARK: Conversions

    /// The nearest fraction with a denominator of at most `denominator` (a power of two), reduced, such as "13/64".
    /// Whole numbers come first: 1.5 is "1 1/2". Returns the fraction text and its error (fraction − value).
    public static func fraction(_ value: Double, denominator: Int = 64) -> (text: String, error: Double) {
        let sign = value < 0 ? "-" : ""
        let magnitude = abs(value)
        var numerator = Int((magnitude * Double(denominator)).rounded())
        var den = denominator
        while numerator % 2 == 0 && den > 1 {
            numerator /= 2
            den /= 2
        }
        let whole = numerator / den
        let rest = numerator % den
        let text: String
        if rest == 0 {
            text = "\(sign)\(whole)"
        } else if whole == 0 {
            text = "\(sign)\(rest)/\(den)"
        } else {
            text = "\(sign)\(whole) \(rest)/\(den)"
        }
        let fractionValue = Double(numerator) / Double(den) * (value < 0 ? -1 : 1)
        return (text, fractionValue - value)
    }

    /// Splits decimal degrees into degrees, minutes, and seconds: 30.5125° is 30° 30′ 45″.
    public static func dms(_ degreesValue: Double) -> (degrees: Int, minutes: Int, seconds: Double) {
        let sign = degreesValue < 0 ? -1.0 : 1.0
        var total = abs(degreesValue) * 3600
        total = (total * 1000).rounded() / 1000
        let d = Int(total / 3600)
        let m = Int((total - Double(d) * 3600) / 60)
        let s = total - Double(d) * 3600 - Double(m) * 60
        return (Int(sign) * d, m, s)
    }

    /// Joins degrees, minutes, and seconds into decimal degrees.
    public static func decimalDegrees(degrees: Double, minutes: Double, seconds: Double) -> Double {
        let sign: Double = degrees < 0 ? -1 : 1
        return sign * (abs(degrees) + minutes / 60 + seconds / 3600)
    }
}
