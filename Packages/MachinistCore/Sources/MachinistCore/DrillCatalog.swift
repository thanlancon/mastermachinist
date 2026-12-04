import Foundation

public struct StandardDrill: Equatable, Sendable {
    public var name: String
    public var inches: Double

    public init(name: String, inches: Double) {
        self.name = name
        self.inches = inches
    }
}

public enum DrillFamily: String, Codable, Sendable {
    case inch
    case metric
}

public enum DrillCatalog {
    public static func nearest(toInches target: Double, family: DrillFamily) -> StandardDrill {
        let pool = family == .metric ? metricCandidates : inchCandidates
        var best = Double.greatestFiniteMagnitude
        for candidate in pool {
            best = min(best, abs(candidate.inches - target))
        }
        let tied = pool.filter { abs(abs($0.inches - target) - best) <= 1e-9 }
        let largest = tied.map(\.inches).max() ?? target
        let atSize = tied.filter { abs($0.inches - largest) <= 1e-6 }
        let winner = atSize.min { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            return lhs.name < rhs.name
        } ?? atSize[0]
        return StandardDrill(name: winner.name, inches: winner.inches)
    }

    /// Name a hole the user typed. A stock drill within 0.0015 in, or 0.03 mm, keeps its name.
    public static func label(forInches inches: Double, family: DrillFamily) -> String {
        let match = nearest(toInches: inches, family: family)
        let limit = family == .metric ? 0.03 / ShopMath.millimetersPerInch : 0.0015
        if abs(match.inches - inches) <= limit {
            return match.name
        }
        if family == .metric {
            return ShopFormat.trimmed(UnitConversion.millimeters(inches: inches), maxDigits: 3, minDigits: 1) + " mm"
        }
        return ShopFormat.fixed(inches, fractionDigits: 4) + " in"
    }

    public static func inches(forMillimeters mm: Double) -> Double {
        UnitConversion.inches(millimeters: mm)
    }

    static func fractionName(sixtyFourths n: Int) -> String? {
        guard n > 0 else { return nil }
        func gcd(_ a: Int, _ b: Int) -> Int {
            var a = abs(a), b = abs(b)
            while b != 0 {
                let t = a % b
                a = b
                b = t
            }
            return a
        }
        let g = gcd(n, 64)
        let num = n / g
        let den = 64 / g
        let whole = num / den
        let rem = num % den
        if whole > 0, rem > 0 { return "\(whole) \(rem)/\(den)" }
        if whole > 0 { return "\(whole)" }
        return "\(num)/\(den)"
    }

    struct Candidate {
        var name: String
        var inches: Double
        var rank: Int
    }

    static let numberDrills: [(Int, Double)] = [
        (1, 0.2280), (2, 0.2210), (3, 0.2130), (4, 0.2090), (5, 0.2055), (6, 0.2040),
        (7, 0.2010), (8, 0.1990), (9, 0.1960), (10, 0.1935), (11, 0.1910), (12, 0.1890),
        (13, 0.1850), (14, 0.1820), (15, 0.1800), (16, 0.1770), (17, 0.1730), (18, 0.1695),
        (19, 0.1660), (20, 0.1610), (21, 0.1590), (22, 0.1570), (23, 0.1540), (24, 0.1520),
        (25, 0.1495), (26, 0.1470), (27, 0.1440), (28, 0.1405), (29, 0.1360), (30, 0.1285),
        (31, 0.1200), (32, 0.1160), (33, 0.1130), (34, 0.1110), (35, 0.1100), (36, 0.1065),
        (37, 0.1040), (38, 0.1015), (39, 0.0995), (40, 0.0980), (41, 0.0960), (42, 0.0935),
        (43, 0.0890), (44, 0.0860), (45, 0.0820), (46, 0.0810), (47, 0.0785), (48, 0.0760),
        (49, 0.0730), (50, 0.0700), (51, 0.0670), (52, 0.0635), (53, 0.0595), (54, 0.0550),
        (55, 0.0520), (56, 0.0465), (57, 0.0430), (58, 0.0420), (59, 0.0410), (60, 0.0400),
        (61, 0.0390), (62, 0.0380), (63, 0.0370), (64, 0.0360), (65, 0.0350), (66, 0.0330),
        (67, 0.0320), (68, 0.0310), (69, 0.0292), (70, 0.0280), (71, 0.0260), (72, 0.0250),
        (73, 0.0240), (74, 0.0225), (75, 0.0210), (76, 0.0200), (77, 0.0180), (78, 0.0160),
        (79, 0.0145), (80, 0.0135),
    ]

    static let letterDrills: [(String, Double)] = [
        ("A", 0.234), ("B", 0.238), ("C", 0.242), ("D", 0.246), ("E", 0.250), ("F", 0.257),
        ("G", 0.261), ("H", 0.266), ("I", 0.272), ("J", 0.277), ("K", 0.281), ("L", 0.290),
        ("M", 0.295), ("N", 0.302), ("O", 0.316), ("P", 0.323), ("Q", 0.332), ("R", 0.339),
        ("S", 0.348), ("T", 0.358), ("U", 0.368), ("V", 0.377), ("W", 0.386), ("X", 0.397),
        ("Y", 0.404), ("Z", 0.413),
    ]

    static let inchCandidates: [Candidate] = {
        var out: [Candidate] = []
        for (number, inches) in numberDrills {
            out.append(Candidate(name: "#\(number)", inches: inches, rank: 2))
        }
        for (letter, inches) in letterDrills {
            out.append(Candidate(name: letter, inches: inches, rank: 1))
        }
        for n in 1...96 {
            let inches = Double(n) / 64.0
            if let name = fractionName(sixtyFourths: n) {
                out.append(Candidate(name: name, inches: inches, rank: 0))
            }
        }
        return out
    }()

    static let metricCandidates: [Candidate] = {
        (5...280).map { tenths -> Candidate in
            let mm = Double(tenths) / 10
            let name = tenths % 10 == 0 ? "\(tenths / 10) mm" : String(format: "%d.%d mm", tenths / 10, tenths % 10)
            return Candidate(name: name, inches: mm / ShopMath.millimetersPerInch, rank: 0)
        }
    }()
}
