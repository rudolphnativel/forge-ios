import Foundation

/// Couverture d'un scan libre : quels angles autour de l'objet ont déjà été vus.
///
/// On découpe un dôme posé sur la table autour de l'objet en cases (tours × bandes de hauteur,
/// plus une case au sommet). Chaque photo gardée allume la case d'où elle a été prise.
/// Repère GeometryKit : millimètres, z vers le haut.
public struct ScanCoverage: Sendable, Equatable {
    /// Bandes de hauteur, en degrés au-dessus de la table : [début, fin[.
    public static let bands: [ClosedRange<Double>] = [0...25, 25...50, 50...75]
    /// Au-delà de cette hauteur, on regarde l'objet par le dessus (case du sommet).
    public static let topAngle = 75.0
    /// Nombre de cases sur un tour.
    public static let sectors = 12

    public var center: Vec3
    /// Cases vues : [bande][secteur].
    public private(set) var seen: [[Bool]]
    public private(set) var topSeen = false

    public init(center: Vec3) {
        self.center = center
        seen = Array(repeating: Array(repeating: false, count: Self.sectors), count: Self.bands.count)
    }

    /// Case vue depuis une position de l'iPhone. Renvoie nil si l'iPhone est sous la table.
    public enum Cell: Hashable, Sendable {
        case side(band: Int, sector: Int)
        case top
    }

    public static func cell(camera: Vec3, center: Vec3) -> Cell? {
        let d = camera - center
        let flat = (d.x * d.x + d.y * d.y).squareRoot()
        let elevation = atan2(d.z, flat) * 180 / .pi
        guard elevation >= 0 else { return nil }
        if elevation >= topAngle { return .top }
        var azimuth = atan2(d.y, d.x) * 180 / .pi
        if azimuth < 0 { azimuth += 360 }
        let sector = min(Int(azimuth / (360 / Double(sectors))), sectors - 1)
        let band = bands.firstIndex { elevation < $0.upperBound } ?? bands.count - 1
        return .side(band: band, sector: sector)
    }

    /// Note la position d'une photo. Renvoie true si elle allume une nouvelle case.
    @discardableResult
    public mutating func record(camera: Vec3) -> Bool {
        guard let cell = Self.cell(camera: camera, center: center) else { return false }
        switch cell {
        case .top:
            defer { topSeen = true }
            return !topSeen
        case .side(let band, let sector):
            defer { seen[band][sector] = true }
            return !seen[band][sector]
        }
    }

    public func isSeen(_ cell: Cell) -> Bool {
        switch cell {
        case .top: topSeen
        case .side(let band, let sector): seen[band][sector]
        }
    }

    /// Part des cases vues, de 0 à 1.
    public var fraction: Double {
        let total = Self.bands.count * Self.sectors + 1
        let count = seen.joined().filter { $0 }.count + (topSeen ? 1 : 0)
        return Double(count) / Double(total)
    }

    /// Part des secteurs vus sur une bande.
    public func fraction(band: Int) -> Double {
        Double(seen[band].filter { $0 }.count) / Double(Self.sectors)
    }

    /// Le dessus est assez vu pour connaître l'intérieur (bol, boîte, trou).
    public var hasTopView: Bool {
        topSeen || fraction(band: Self.bands.count - 1) >= 0.5
    }

    /// Assez d'angles pour lancer le calcul.
    public var isEnough: Bool {
        fraction(band: 0) >= 0.75 && fraction(band: 1) >= 0.5 && hasTopView
    }

    /// Conseil pour la suite du scan, en français, ou nil si tout est vu.
    public var nextHint: String? {
        if fraction(band: 0) < 0.75 { return "Fais le tour de l'objet, à sa hauteur" }
        if fraction(band: 1) < 0.5 { return "Monte un peu et refais le tour" }
        if !hasTopView { return "Passe au-dessus pour voir l'intérieur" }
        if fraction < 0.85 { return "Complète les points encore gris" }
        return nil
    }

    /// Note du scan sur 100 : le tour bas compte le plus, puis le haut des côtés et le dessus.
    public var score: Int {
        let s = 0.45 * fraction(band: 0) + 0.25 * fraction(band: 1) + 0.15 * fraction(band: 2) + (topSeen ? 0.15 : 0)
        return Int((s * 100).rounded())
    }

    /// Ce qui est faible dans le scan, en français (vide si tout est bien vu).
    public var weaknesses: [String] {
        var list: [String] = []
        if fraction(band: 0) < 0.75 { list.append("Le tour à hauteur de l'objet est incomplet") }
        if fraction(band: 1) < 0.5 { list.append("Le haut des côtés est peu vu") }
        if !hasTopView { list.append("Le dessus et l'intérieur n'ont pas été vus") }
        return list
    }

    /// Positions des points du dôme (pour l'affichage), sur une sphère de rayon donné.
    public static func domePoints(center: Vec3, radius: Double) -> [(cell: Cell, position: Vec3)] {
        var points: [(Cell, Vec3)] = []
        for (b, band) in bands.enumerated() {
            let el = (band.lowerBound + band.upperBound) / 2 * .pi / 180
            for s in 0..<sectors {
                let az = (Double(s) + 0.5) * 2 * .pi / Double(sectors)
                let p = Vec3(cos(el) * cos(az), cos(el) * sin(az), sin(el)) * radius
                points.append((.side(band: b, sector: s), center + p))
            }
        }
        points.append((.top, center + Vec3(0, 0, radius)))
        return points
    }
}
