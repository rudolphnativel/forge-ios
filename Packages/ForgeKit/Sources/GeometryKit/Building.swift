import Foundation

// Maison (F-29 à F-32) : salles relevées par niveau, cotes à confirmer, plans cotés, surfaces
// et maquette imprimable. Toutes les cotes en millimètres, comme le reste de GeometryKit.

/// Porte ou fenêtre posée sur un mur d'une salle.
public struct Opening: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable { case door, window, passage }
    public var kind: Kind
    /// Numéro du mur : arête `wall` → `wall + 1` du contour de la salle.
    public var wall: Int
    /// Distance du début du mur au bord de l'ouverture.
    public var offset: Double
    public var width: Double
    public var height: Double
    /// Hauteur d'allège (0 pour une porte).
    public var sill: Double
    /// Profondeur d'embrasure (mm), si elle est connue.
    public var reveal: Double?
    /// Ajoutée à la main (fenêtre oubliée par le relevé).
    public var addedByHand: Bool?

    public init(kind: Kind, wall: Int, offset: Double, width: Double, height: Double, sill: Double = 0,
                reveal: Double? = nil, addedByHand: Bool = false) {
        self.kind = kind; self.wall = wall; self.offset = offset; self.width = width; self.height = height; self.sill = sill
        self.reveal = reveal; self.addedByHand = addedByHand ? true : nil
    }

    public var label: String {
        switch kind { case .door: "porte"; case .window: "fenêtre"; case .passage: "passage" }
    }
}

/// Une salle : contour au sol (vu de dessus), hauteur sous plafond, niveau.
public struct Room: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    /// 0 = rez-de-chaussée, 1 = étage…
    public var level: Int
    public var outline: Contour
    public var height: Double
    public var openings: [Opening]
    /// Salle du projet (extension, maison imaginée) plutôt que de l'existant. Optionnel pour relire les anciens relevés.
    private var project: Bool?
    public var isProject: Bool {
        get { project ?? false }
        set { project = newValue }
    }

    /// Usage de la salle : un garage ne compte pas dans la surface de plancher.
    public enum Usage: String, Codable, Sendable, CaseIterable {
        case habitable, garage, atticSpace, other
        public var label: String {
            switch self {
            case .habitable: "Pièce de vie"
            case .garage: "Garage"
            case .atticSpace: "Combles"
            case .other: "Autre"
            }
        }
    }

    /// D'où vient le contour : sol relevé, chaîne de murs, enveloppe (anciens relevés), saisie.
    public enum OutlineSource: String, Codable, Sendable { case floorPolygon, wallChain, convexHull, manual, legacy }

    /// Un mur par côté du contour (`walls[i]` = côté i → i + 1). `nil` pour les anciens relevés.
    public var walls: [Wall]?
    public var fixtures: [Fixture]?
    private var usageValue: Usage?
    public var usage: Usage {
        get { usageValue ?? .habitable }
        set { usageValue = newValue }
    }
    public var outlineSource: OutlineSource?
    /// Relevé brut d'où vient la salle (RoomScanRecord).
    public var scanRecordID: UUID?
    /// Salle d'un ancien relevé, posée à la main : à revoir.
    public var needsReview: Bool?

    public init(id: UUID = UUID(), name: String, level: Int, outline: Contour, height: Double = 2500, openings: [Opening] = []) {
        self.id = id; self.name = name; self.level = level; self.outline = outline.counterClockwise; self.height = height; self.openings = openings
    }

    /// Salle rectangulaire posée en (x, y).
    public static func rectangle(name: String, level: Int, x: Double = 0, y: Double = 0,
                                 length: Double, width: Double, height: Double = 2500) -> Room {
        Room(name: name, level: level,
             outline: Contour([Vec2(x, y), Vec2(x + length, y), Vec2(x + length, y + width), Vec2(x, y + width)]),
             height: height)
    }

    /// Surface au sol (mm²).
    public var area: Double { outline.area }
    /// Longueur des murs.
    public func wallLength(_ i: Int) -> Double {
        let p = outline.points
        return (p[(i + 1) % p.count] - p[i]).length
    }
}

/// Une cote à vérifier (F-30) : la valeur scannée, et la mesure de l'utilisateur si elle existe.
public struct HouseDimension: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var label: String
    public var scanned: Double
    /// Mesure saisie ou dictée : jamais écrasée par un nouveau scan.
    public var measured: Double?

    public init(id: String, label: String, scanned: Double, measured: Double? = nil) {
        self.id = id; self.label = label; self.scanned = scanned; self.measured = measured
    }

    public var value: Double { measured ?? scanned }
    public var isMeasured: Bool { measured != nil }
    /// Écart entre scan et mesure.
    public var gap: Double { measured.map { abs($0 - scanned) } ?? 0 }
    /// Plus de 10 cm d'écart : à signaler.
    public var isSuspicious: Bool { gap > 100 }
}

/// Seuils de surface de plancher (F-31). À vérifier avant tout usage pour un dossier.
public enum AreaStatus: Equatable, Sendable {
    case normal, nearLimit, overLimit

    public static func of(squareMeters a: Double, warning: Double = 140, limit: Double = 150) -> AreaStatus {
        a > limit ? .overLimit : (a > warning ? .nearLimit : .normal)
    }
}

public struct Building: Codable, Sendable, Equatable {
    public var name: String
    public var rooms: [Room]
    /// Épaisseur des murs (mm), saisie par l'utilisateur : le scan ne la voit pas.
    public var wallThickness: Double
    /// Mesures confirmées, par identifiant de cote.
    public var measured: [String: Double]
    /// Valeur scannée de chaque cote au moment où elle a été confirmée (la salle est ensuite étirée à la mesure).
    public var scannedValues: [String: Double]?
    /// Direction du nord, en degrés, dans le sens horaire depuis le haut du plan (boussole). `nil` : non relevé.
    public var north: Double?
    /// Parcelle cadastrale, si l'adresse a été cherchée (F-53).
    public var parcel: Parcel?
    /// Identifiant du bâtiment (dossier de ses fichiers) ; créé à la première lecture.
    private var identifier: UUID?
    public var id: UUID {
        mutating get {
            if let identifier { return identifier }
            let new = UUID(); identifier = new; return new
        }
    }
    /// Identifiant déjà attribué, sans en créer.
    public var existingID: UUID? { identifier }
    /// Commune de la maison (jamais la rue dans « Mes projets »).
    public var city: String?
    /// Relevés bruts d'Apple gardés pour la 3D (F-87).
    public var scanRecords: [RoomScanRecord]?
    /// Salles supprimées (corbeille de 30 jours, F-88) : lire par `trash`.
    var trashed: [TrashedRoom]?
    /// Façades photographiées (F-94).
    public var facades: [Facade]?
    var precedentList: [Precedent]?
    var roofSideValue: RoofSide?
    var levelPlacementValues: [Int: LevelPlacement]?
    var dossierPhotoFiles: [String: String]?

    public init(name: String = "Ma maison", rooms: [Room] = [], wallThickness: Double = 200, measured: [String: Double] = [:]) {
        self.name = name; self.rooms = rooms; self.wallThickness = wallThickness; self.measured = measured
        self.identifier = UUID()
    }

    public var levels: [Int] { Array(Set(rooms.map(\.level))).sorted() }
    public func rooms(on level: Int) -> [Room] { rooms.filter { $0.level == level } }

    public static func levelName(_ level: Int) -> String {
        switch level {
        case ..<0: "Cave"
        case 0: "Rez-de-chaussée"
        case 1: "1er étage"
        case 3: "Combles"
        default: "\(level)e étage"
        }
    }

    /// Nom proposé pour une salle selon sa taille (le relevé propose, l'utilisateur corrige).
    public static func suggestedName(area mm2: Double) -> String {
        let m2 = mm2 / 1_000_000
        switch m2 {
        case ..<4: return "Salle d'eau"
        case ..<8: return "Bureau"
        case ..<16: return "Chambre"
        default: return "Séjour"
        }
    }

    // MARK: Cotes (F-30)

    /// Les cotes à confirmer : longueur, largeur et hauteur de chaque salle, épaisseur des murs.
    public var dimensions: [HouseDimension] {
        var list: [HouseDimension] = []
        for r in rooms {
            let s = r.outline.size
            list.append(HouseDimension(id: "\(r.id).longueur", label: "\(r.name) : longueur", scanned: max(s.x, s.y)))
            list.append(HouseDimension(id: "\(r.id).largeur", label: "\(r.name) : largeur", scanned: min(s.x, s.y)))
            list.append(HouseDimension(id: "\(r.id).hauteur", label: "\(r.name) : hauteur sous plafond", scanned: r.height))
            for (i, o) in r.openings.enumerated() {
                let what = o.kind == .door ? "porte" : "fenêtre"
                list.append(HouseDimension(id: "\(r.id).ouverture\(i)", label: "\(r.name) : largeur \(what) \(i + 1)", scanned: o.width))
            }
        }
        list.append(HouseDimension(id: "murs", label: "Épaisseur des murs", scanned: wallThickness))
        return list.map { d in
            var d = d
            d.measured = measured[d.id]
            if let s = scannedValues?[d.id] { d.scanned = s }
            return d
        }
    }

    public var confirmedCount: Int { dimensions.filter(\.isMeasured).count }

    /// Enregistre une mesure et l'applique à la salle : la salle est étirée à la cote mesurée.
    public mutating func confirm(_ id: String, value: Double) {
        guard value > 0 else { return }
        if scannedValues?[id] == nil, let current = dimensions.first(where: { $0.id == id }) {
            scannedValues = (scannedValues ?? [:]).merging([id: current.scanned]) { a, _ in a }
        }
        measured[id] = value
        if id == "murs" { wallThickness = value; return }
        let parts = id.split(separator: ".")
        guard parts.count == 2, let idx = rooms.firstIndex(where: { "\($0.id)" == parts[0] }) else { return }
        var r = rooms[idx]
        let s = r.outline.size
        let b = r.outline.bounds
        switch parts[1] {
        case "longueur", "largeur":
            let alongX = (parts[1] == "longueur") == (s.x >= s.y)
            let current = alongX ? s.x : s.y
            guard current > 0 else { return }
            let k = value / current
            r.outline = Contour(r.outline.points.map {
                alongX ? Vec2(b.min.x + ($0.x - b.min.x) * k, $0.y) : Vec2($0.x, b.min.y + ($0.y - b.min.y) * k)
            })
        case "hauteur":
            r.height = value
        default:
            if parts[1].hasPrefix("ouverture"), let i = Int(parts[1].dropFirst("ouverture".count)), i < r.openings.count {
                r.openings[i].width = value
            }
        }
        rooms[idx] = r
    }

    // MARK: Surfaces (F-31)

    /// Surface de plancher d'un niveau (m²), simplifiée : salles d'au moins 1,80 m de haut,
    /// surface intérieure. Règle de calcul à faire vérifier avant tout dossier.
    public func floorArea(level: Int) -> Double {
        surfaces.floorArea(level: level) / 1_000_000
    }

    public var totalFloorArea: Double { surfaces.totalFloorArea / 1_000_000 }
    public var areaStatus: AreaStatus { .of(squareMeters: totalFloorArea) }

    // MARK: Plan coté (F-31)

    /// Plan d'un niveau en SVG, à l'échelle 1/`scale` : les unités du dessin sont des millimètres
    /// de papier (un mur de 4,25 m fait 42,5 mm au 1/100).
    public func planSVG(level: Int, scale: Double = 100) -> String {
        let rs = rooms(on: level)
        var lo = Vec2(.infinity, .infinity), hi = Vec2(-.infinity, -.infinity)
        for r in rs { let b = outer(r).bounds; lo = Vec2(min(lo.x, b.min.x), min(lo.y, b.min.y)); hi = Vec2(max(hi.x, b.max.x), max(hi.y, b.max.y)) }
        guard lo.x.isFinite else { return "<svg xmlns=\"http://www.w3.org/2000/svg\"/>" }
        let margin = 15.0
        let w = (hi.x - lo.x) / scale + 2 * margin, h = (hi.y - lo.y) / scale + 2 * margin + 10
        // Le plan est vu de dessus : y du plan vers le haut, y du SVG vers le bas.
        func p(_ v: Vec2) -> (Double, Double) { ((v.x - lo.x) / scale + margin, (hi.y - v.y) / scale + margin) }
        func f(_ x: Double) -> String { String(format: "%.2f", x) }
        func path(_ c: Contour) -> String {
            c.points.enumerated().map { i, v in let q = p(v); return "\(i == 0 ? "M" : "L")\(f(q.0)) \(f(q.1))" }.joined(separator: " ") + " Z"
        }
        var svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(f(w))mm\" height=\"\(f(h))mm\" viewBox=\"0 0 \(f(w)) \(f(h))\" font-family=\"Helvetica\">\n"
        svg += "<rect width=\"100%\" height=\"100%\" fill=\"white\"/>\n"
        for r in rs {
            // Mur : bande entre le contour intérieur et le contour décalé de l'épaisseur.
            if r.isProject { svg += "<path d=\"\(path(r.outline))\" fill=\"#ffe2c6\"/>\n" }
            svg += "<path d=\"\(path(outer(r))) \(path(Contour(r.outline.points.reversed())))\" fill=\"\(r.isProject ? "#e8772e" : "#333")\" fill-rule=\"evenodd\"/>\n"
            let ws = walls(of: r)
            for o in r.openings {
                let t = o.wall < ws.count ? ws[o.wall].outwardShare : wallThickness
                let pts = r.outline.points, n = pts.count
                guard o.wall < n else { continue }
                let a = pts[o.wall], b = pts[(o.wall + 1) % n]
                let dir = (b - a).normalized, nrm = Vec2(dir.y, -dir.x)
                let s0 = a + dir * o.offset, s1 = a + dir * (o.offset + o.width)
                let gap = Contour([s0 - nrm * 1, s1 - nrm * 1, s1 + nrm * (t + 1), s0 + nrm * (t + 1)])
                svg += "<path d=\"\(path(gap))\" fill=\"\(o.kind == .window ? "#9cc9ff" : "white")\"/>\n"
            }
            let c = p(r.outline.centroid)
            let s = r.outline.size
            svg += "<text x=\"\(f(c.0))\" y=\"\(f(c.1 - 1.5))\" font-size=\"3\" text-anchor=\"middle\">\(escape(r.name))</text>\n"
            svg += "<text x=\"\(f(c.0))\" y=\"\(f(c.1 + 2.5))\" font-size=\"2.4\" text-anchor=\"middle\" fill=\"#555\">\(Self.m2(r.area)) · \(Self.m(s.x)) × \(Self.m(s.y))</text>\n"
        }
        svg += "<text x=\"\(f(margin))\" y=\"\(f(h - 4))\" font-size=\"3\">\(escape(name)) · \(Self.levelName(level)) · 1/\(Int(scale)) · surface de plancher \(SurfaceReport.m2(surfaces.floorArea(level: level)))</text>\n"
        if let north {
            let cx = w - margin + 5, cy = margin
            svg += "<g transform=\"translate(\(f(cx)) \(f(cy))) rotate(\(f(north)))\"><path d=\"M0 -6 L3 4 L0 2 L-3 4 Z\" fill=\"black\"/><text y=\"-7.5\" font-size=\"3\" text-anchor=\"middle\">N</text></g>\n"
        }
        // Barre d'échelle de 1 m.
        let bar = 1000 / scale
        svg += "<path d=\"M\(f(w - margin - bar)) \(f(h - 5)) h\(f(bar))\" stroke=\"black\" stroke-width=\"0.5\"/><text x=\"\(f(w - margin - bar))\" y=\"\(f(h - 6.5))\" font-size=\"2.4\">1 m</text>\n"
        svg += "</svg>\n"
        return svg
    }

    static func m(_ mm: Double) -> String { String(format: "%.2f m", mm / 1000).replacingOccurrences(of: ".", with: ",") }
    static func m2(_ mm2: Double) -> String { String(format: "%.1f m²", mm2 / 1_000_000).replacingOccurrences(of: ".", with: ",") }
    private func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    // MARK: Maquette (F-32)

    /// Épaisseur minimale d'un mur imprimé : en dessous, la buse ne le dessine pas.
    public static let minPrintedWall = 1.2

    /// Les murs ont-ils été épaissis pour l'impression à cette échelle ?
    public func wallsThickened(scale: Double) -> Bool {
        rooms.contains { walls(of: $0).contains { $0.outwardShare / scale < Self.minPrintedWall } }
    }

    /// Contour extérieur d'une salle : chaque mur décalé de sa part d'épaisseur.
    public func outer(_ r: Room) -> Contour {
        r.outline.counterClockwise.offsetEdges(walls(of: r).map(\.outwardShare))
    }

    /// Contour extérieur à l'échelle, avec des murs d'au moins `minPrintedWall`.
    func printedOuter(_ r: Room, scale: Double) -> Contour {
        r.outline.counterClockwise.scaled(by: 1 / scale, around: .zero)
            .offsetEdges(walls(of: r).map { max($0.outwardShare / scale, Self.minPrintedWall) })
    }

    /// Un morceau imprimable par niveau : dalle de 1,5 mm et murs, à l'échelle 1/`scale`,
    /// posé sur z = 0. Les ouvertures ne sont pas encore creusées.
    /// Portes et fenêtres percées dans les murs de la maquette (F-32) : un bloc par ouverture, à travers le mur.
    func openingCuts(_ r: Room, scale: Double, floor: Double) -> [Mesh] {
        let ws = walls(of: r)
        return r.openings.compactMap { o -> Mesh? in
            guard let f = r.wallFrame(o.wall) else { return nil }
            let t = (o.wall < ws.count ? ws[o.wall].thickness : wallThickness)
            let a = f.start + f.direction * o.offset, b = f.start + f.direction * (o.offset + o.width)
            let inIn = f.inward * (2 * scale), outOut = f.inward * (-(t + 2 * scale))
            let quad = Contour([a + outOut, b + outOut, b + inIn, a + inIn]).counterClockwise.scaled(by: 1 / scale, around: .zero)
            let z0 = floor + max(o.sill, 0) / scale + (o.sill <= 0 ? 0.02 : 0)
            let z1 = floor + min(o.sill + o.height, r.height - 50) / scale
            guard z1 > z0 + 0.2 else { return nil }
            return extrude(quad, from: z0, to: z1)
        }
    }

    public func model(level: Int, scale: Double = 100, openings: Bool = true) -> Mesh {
        let slab = 1.5
        var m = Mesh()
        for r in rooms(on: level) {
            let inner = r.outline.counterClockwise.scaled(by: 1 / scale, around: .zero)
            let outer = printedOuter(r, scale: scale)
            m.append(extrude(outer, from: 0, to: slab))
            let shell = tube(outer: outer, inner: inner, from: slab - 0.01, to: slab + r.height / scale)
            let cuts = openings ? openingCuts(r, scale: scale, floor: slab) : []
            m.append(cuts.isEmpty ? shell : CSG.subtract(shell, all: cuts))
        }
        return m
    }

    /// Toit plat amovible, imprimé à plat : couvre tout le dernier niveau.
    public func roof(scale: Double = 100) -> Mesh {
        guard let top = levels.last else { return Mesh() }
        var m = Mesh()
        for r in rooms(on: top) {
            m.append(extrude(printedOuter(r, scale: scale), from: 0, to: 1.2))
        }
        return m
    }
}

extension Building {
    /// Enveloppe convexe de points au sol (contour d'une salle tiré des extrémités de ses murs).
    public static func convexHull(_ points: [Vec2]) -> Contour {
        let p = Array(Set(points)).sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        guard p.count >= 3 else { return Contour(p) }
        func cross(_ o: Vec2, _ a: Vec2, _ b: Vec2) -> Double { (a - o).cross(b - o) }
        var lower: [Vec2] = [], upper: [Vec2] = []
        for v in p {
            while lower.count >= 2, cross(lower[lower.count - 2], lower[lower.count - 1], v) <= 1e-9 { lower.removeLast() }
            lower.append(v)
        }
        for v in p.reversed() {
            while upper.count >= 2, cross(upper[upper.count - 2], upper[upper.count - 1], v) <= 1e-9 { upper.removeLast() }
            upper.append(v)
        }
        return Contour(Array(lower.dropLast() + upper.dropLast()))
    }

    /// Place une porte ou une fenêtre relevée (centre au sol, largeur) sur le mur le plus proche de la salle.
    public static func opening(_ kind: Opening.Kind, center c: Vec2, width: Double, height: Double, sill: Double, in outline: Contour) -> Opening? {
        let pts = outline.points, n = pts.count
        guard n >= 3 else { return nil }
        var best: (wall: Int, dist: Double, along: Double)?
        for i in 0..<n {
            let a = pts[i], b = pts[(i + 1) % n]
            let d = b - a, len = d.length
            guard len > 1e-6 else { continue }
            let t = min(max((c - a).dot(d) / (len * len), 0), 1)
            let dist = (a + d * t - c).length
            if best == nil || dist < best!.dist { best = (i, dist, t * len) }
        }
        guard let b = best else { return nil }
        let len = (pts[(b.wall + 1) % n] - pts[b.wall]).length
        let w = min(width, len)
        return Opening(kind: kind, wall: b.wall, offset: min(max(b.along - w / 2, 0), len - w), width: w, height: height, sill: sill)
    }
}
