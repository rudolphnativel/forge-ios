import Foundation

/// Contour fermé 2D (le dernier point rejoint le premier), en millimètres.
public struct Contour: Sendable, Codable, Equatable {
    public var points: [Vec2]

    public init(_ points: [Vec2]) { self.points = points }

    public var count: Int { points.count }

    // MARK: Formes de base

    /// Cercle de diamètre donné, centré en (0, 0).
    public static func circle(diameter: Double, segments: Int = 96) -> Contour {
        let r = diameter / 2
        return Contour((0..<segments).map { i in
            let a = Double(i) / Double(segments) * 2 * .pi
            return Vec2(r * cos(a), r * sin(a))
        })
    }

    /// Rectangle à coins arrondis, centré en (0, 0).
    public static func roundedRectangle(width: Double, height: Double, cornerRadius: Double, segmentsPerCorner: Int = 12) -> Contour {
        let r = max(0, min(cornerRadius, min(width, height) / 2 - 1e-6))
        let hw = width / 2 - r, hh = height / 2 - r
        let centers = [Vec2(hw, hh), Vec2(-hw, hh), Vec2(-hw, -hh), Vec2(hw, -hh)]
        var pts: [Vec2] = []
        for (k, c) in centers.enumerated() {
            let start = Double(k) * .pi / 2
            if r < 1e-9 {
                pts.append(c)
                continue
            }
            for i in 0...segmentsPerCorner {
                let a = start + Double(i) / Double(segmentsPerCorner) * .pi / 2
                pts.append(Vec2(c.x + r * cos(a), c.y + r * sin(a)))
            }
        }
        return Contour(pts).removingDuplicates()
    }

    /// Ovale (ellipse) de largeur et hauteur données.
    public static func ellipse(width: Double, height: Double, segments: Int = 96) -> Contour {
        Contour((0..<segments).map { i in
            let a = Double(i) / Double(segments) * 2 * .pi
            return Vec2(width / 2 * cos(a), height / 2 * sin(a))
        })
    }

    // MARK: Mesures

    /// Aire signée : positive si le contour tourne dans le sens trigonométrique.
    public var signedArea: Double {
        guard count >= 3 else { return 0 }
        var s = 0.0
        for i in 0..<count {
            s += points[i].cross(points[(i + 1) % count])
        }
        return s / 2
    }

    public var area: Double { abs(signedArea) }

    public var perimeter: Double {
        guard count >= 2 else { return 0 }
        return (0..<count).reduce(0) { $0 + points[$1].distance(to: points[($1 + 1) % count]) }
    }

    public var centroid: Vec2 {
        let a = signedArea
        guard abs(a) > 1e-12 else {
            return points.reduce(.zero, +) / Double(max(count, 1))
        }
        var cx = 0.0, cy = 0.0
        for i in 0..<count {
            let p = points[i], q = points[(i + 1) % count]
            let k = p.cross(q)
            cx += (p.x + q.x) * k
            cy += (p.y + q.y) * k
        }
        return Vec2(cx / (6 * a), cy / (6 * a))
    }

    public var bounds: (min: Vec2, max: Vec2) {
        var lo = points.first ?? .zero, hi = lo
        for p in points {
            lo = Vec2(min(lo.x, p.x), min(lo.y, p.y))
            hi = Vec2(max(hi.x, p.x), max(hi.y, p.y))
        }
        return (lo, hi)
    }

    /// Largeur et hauteur de la boîte englobante (mm).
    public var size: Vec2 {
        let b = bounds
        return b.max - b.min
    }

    /// Diamètre du cercle de même aire : la « cote de contrôle » affichée pour un trou rond.
    public var equivalentDiameter: Double { 2 * (area / .pi).squareRoot() }

    /// Vrai si deux arêtes non voisines se croisent.
    public var isSelfIntersecting: Bool {
        let n = count
        guard n >= 4 else { return false }
        for i in 0..<n {
            let a1 = points[i], a2 = points[(i + 1) % n]
            for j in stride(from: i + 2, to: n, by: 1) where !(i == 0 && j == n - 1) {
                let b1 = points[j], b2 = points[(j + 1) % n]
                if segmentsIntersect(a1, a2, b1, b2) { return true }
            }
        }
        return false
    }

    // MARK: Transformations

    /// Contour tournant dans le sens trigonométrique.
    public var counterClockwise: Contour {
        signedArea < 0 ? Contour(points.reversed()) : self
    }

    public func translated(by t: Vec2) -> Contour { Contour(points.map { $0 + t }) }

    public func scaled(by s: Double, around c: Vec2? = nil) -> Contour {
        let center = c ?? centroid
        return Contour(points.map { center + ($0 - center) * s })
    }

    /// Mise à l'échelle pour que la largeur (x) corresponde à une cote mesurée au pied à coulisse.
    public func scaled(toWidth width: Double) -> Contour {
        let w = size.x
        guard w > 1e-9 else { return self }
        return scaled(by: width / w)
    }

    /// Retire les points confondus (moins de `epsilon` mm d'écart).
    public func removingDuplicates(epsilon: Double = 1e-6) -> Contour {
        var out: [Vec2] = []
        for p in points where out.last.map({ $0.distance(to: p) > epsilon }) ?? true {
            out.append(p)
        }
        if out.count > 1, let f = out.first, let l = out.last, f.distance(to: l) <= epsilon {
            out.removeLast()
        }
        return Contour(out)
    }

    /// Lissage de Chaikin : arrondit un contour relevé point par point.
    public func smoothedChaikin(iterations: Int = 2) -> Contour {
        var pts = points
        for _ in 0..<iterations {
            guard pts.count >= 3 else { break }
            var out: [Vec2] = []
            out.reserveCapacity(pts.count * 2)
            for i in 0..<pts.count {
                let p = pts[i], q = pts[(i + 1) % pts.count]
                out.append(p * 0.75 + q * 0.25)
                out.append(p * 0.25 + q * 0.75)
            }
            pts = out
        }
        return Contour(pts)
    }

    /// Lissage laplacien léger, qui réduit le bruit du scan sans trop rétrécir le contour.
    public func smoothedLaplacian(iterations: Int = 3, factor: Double = 0.5) -> Contour {
        var pts = points
        let n = pts.count
        guard n >= 3 else { return self }
        let originalArea = area
        for _ in 0..<iterations {
            pts = (0..<n).map { i in
                let prev = pts[(i + n - 1) % n], next = pts[(i + 1) % n]
                return pts[i] + ((prev + next) / 2 - pts[i]) * factor
            }
        }
        // Compense le rétrécissement : on rend au contour son aire d'origine.
        var result = Contour(pts)
        if result.area > 1e-9 {
            result = result.scaled(by: (originalArea / result.area).squareRoot())
        }
        return result
    }

    /// Ré-échantillonne le contour en `n` points régulièrement espacés.
    public func resampled(count n: Int) -> Contour {
        guard count >= 2, n >= 3 else { return self }
        let total = perimeter
        guard total > 1e-12 else { return self }
        let step = total / Double(n)
        var out: [Vec2] = []
        out.reserveCapacity(n)
        var segment = 0
        var segStart = 0.0
        for k in 0..<n {
            let target = Double(k) * step
            while true {
                let p = points[segment % count], q = points[(segment + 1) % count]
                let len = p.distance(to: q)
                if segStart + len >= target || segment >= count - 1 {
                    let t = len > 1e-12 ? min(max((target - segStart) / len, 0), 1) : 0
                    out.append(p + (q - p) * t)
                    break
                }
                segStart += len
                segment += 1
            }
        }
        return Contour(out)
    }

    /// Décale le contour : distance positive vers l'extérieur, négative vers l'intérieur.
    /// Le nombre de points est conservé, ce qui permet de relier deux contours décalés
    /// par une simple bande de triangles.
    public func offset(by distance: Double) -> Contour {
        let c = counterClockwise
        let n = c.count
        guard n >= 3, abs(distance) > 1e-12 else { return c }
        let pts = c.points
        var out: [Vec2] = []
        out.reserveCapacity(n)
        for i in 0..<n {
            let prev = pts[(i + n - 1) % n], cur = pts[i], next = pts[(i + 1) % n]
            let e1 = (cur - prev).normalized, e2 = (next - cur).normalized
            // Normale extérieure d'une arête d'un contour trigonométrique : (dy, -dx).
            let n1 = Vec2(e1.y, -e1.x), n2 = Vec2(e2.y, -e2.x)
            let bisector = (n1 + n2).normalized
            let cosHalf = max(bisector.dot(n1), 0.35) // limite l'onglet sur les angles vifs
            out.append(cur + bisector * (distance / cosHalf))
        }
        return Contour(out)
    }
}

func segmentsIntersect(_ p1: Vec2, _ p2: Vec2, _ q1: Vec2, _ q2: Vec2) -> Bool {
    let d1 = (p2 - p1).cross(q1 - p1)
    let d2 = (p2 - p1).cross(q2 - p1)
    let d3 = (q2 - q1).cross(p1 - q1)
    let d4 = (q2 - q1).cross(p2 - q1)
    return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))
}
