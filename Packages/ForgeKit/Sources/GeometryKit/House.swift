import Foundation

// Maison relevée (complément du 29/12, F-85 à F-111) : murs un par un, éléments fixes,
// relevés bruts gardés, et calcul des deux surfaces (F-108). Toutes les cotes en millimètres.

/// D'où vient une cote (R-01) : grise si relevée, calculée ou estimée ; noire si mesurée.
public enum ValueOrigin: String, Codable, Sendable, Equatable {
    case scanned, photo, computed, estimated, measured, deduced

    /// Mot affiché après la valeur.
    public var label: String? {
        switch self {
        case .scanned, .measured: nil
        case .photo: "lue sur la photo"
        case .computed: "calculée"
        case .estimated: "estimée"
        case .deduced: "déduite"
        }
    }
}

/// Un mur d'une salle : le côté `i` → `i + 1` de son contour (nu intérieur).
public struct Wall: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// Mur extérieur.
        case facade
        /// Entre deux salles relevées.
        case partition
        /// Collé au voisin.
        case party
        /// Je ne peux pas y aller.
        case unreachable

        public var label: String {
            switch self {
            case .facade: "Mur extérieur"
            case .partition: "Cloison entre deux salles"
            case .party: "Mur mitoyen"
            case .unreachable: "Je ne peux pas y aller"
            }
        }
    }

    /// Classe d'épaisseur (R-06, « choix ») : cloison sous 15 cm, mur de 15 à 45 cm, mur épais au-delà.
    public enum Thickness: String, Sendable { case thin, normal, thick
        public var label: String {
            switch self { case .thin: "cloison"; case .normal: "mur"; case .thick: "mur épais" }
        }
    }

    public var kind: Kind
    /// Épaisseur (mm), de 30 à 1 500.
    public var thickness: Double
    public var thicknessOrigin: ValueOrigin

    public init(kind: Kind = .facade, thickness: Double = 200, thicknessOrigin: ValueOrigin = .estimated) {
        self.kind = kind
        self.thickness = Self.clampThickness(thickness)
        self.thicknessOrigin = thicknessOrigin
    }

    public static func clampThickness(_ t: Double) -> Double { min(max(t, 30), 1500) }

    public var thicknessClass: Thickness {
        thickness < 150 ? .thin : (thickness <= 450 ? .normal : .thick)
    }

    /// Le mur donne-t-il sur l'extérieur (ou chez le voisin) ?
    public var isOuter: Bool { kind != .partition }

    /// Part de l'épaisseur portée par cette salle vers l'extérieur de son contour :
    /// toute l'épaisseur pour un mur extérieur, la moitié pour une cloison (centrée entre deux salles).
    public var outwardShare: Double { kind == .partition ? thickness / 2 : thickness }
}

/// Élément fixe d'une salle (F-91) : trouvé par le relevé d'Apple (gris, « Vérifie-le ») ou ajouté à la main.
public struct Fixture: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case chimneyBreast, stove, radiator, niche, tallFurniture, stairs, other

        public var label: String {
            switch self {
            case .chimneyBreast: "Corps de cheminée"
            case .stove: "Insert ou poêle"
            case .radiator: "Radiateur"
            case .niche: "Niche"
            case .tallFurniture: "Meuble haut"
            case .stairs: "Escalier"
            case .other: "Autre"
            }
        }
    }

    public var id: UUID
    public var kind: Kind
    public var center: Vec2
    /// Angle (degrés) de la largeur par rapport à l'axe x du plan.
    public var rotation: Double
    public var width: Double
    public var depth: Double
    public var height: Double
    /// Hauteur du bas de l'élément au-dessus du sol.
    public var bottom: Double
    /// Trouvé par le relevé : reste « Vérifie-le » tant qu'il n'est pas confirmé.
    public var recognized: Bool
    public var confirmed: Bool

    public init(id: UUID = UUID(), kind: Kind, center: Vec2, rotation: Double = 0, width: Double, depth: Double,
                height: Double, bottom: Double = 0, recognized: Bool = false, confirmed: Bool = true) {
        self.id = id; self.kind = kind; self.center = center; self.rotation = rotation
        self.width = width; self.depth = depth; self.height = height; self.bottom = bottom
        self.recognized = recognized; self.confirmed = confirmed
    }

    /// Emprise au sol de l'élément (rectangle tourné).
    public var footprint: Contour {
        let a = rotation * .pi / 180
        let u = Vec2(cos(a), sin(a)), v = Vec2(-sin(a), cos(a))
        let hw = width / 2, hd = depth / 2
        return Contour([center - u * hw - v * hd, center + u * hw - v * hd, center + u * hw + v * hd, center - u * hw + v * hd])
    }
}

/// Un relevé brut d'Apple, gardé tel quel (F-87, F-88) : jamais écrasé, il sert à revoir la maison en 3D.
public struct RoomScanRecord: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case level, singleRoom, rescan }
    public enum State: String, Codable, Sendable { case inProgress, finished, interrupted }

    public var id: UUID
    public var level: Int
    public var kind: Kind
    public var createdAt: Date
    /// Dossier du relevé, relatif au dossier de la maison (`Releves/<id>`).
    public var folder: String
    /// Fichiers du dossier : JSON des salles, JSON du niveau, 3D (USDZ).
    public var files: [String]
    public var roomIDs: [UUID]
    public var state: State

    public init(id: UUID = UUID(), level: Int, kind: Kind, createdAt: Date = Date(), files: [String] = [], roomIDs: [UUID] = [], state: State = .inProgress) {
        self.id = id; self.level = level; self.kind = kind; self.createdAt = createdAt
        self.folder = "Releves/\(id.uuidString)"; self.files = files; self.roomIDs = roomIDs; self.state = state
    }

    /// Fichier 3D du relevé, s'il existe.
    public var model3D: String? { files.first { $0 == "niveau.usdz" } ?? files.first { $0.hasSuffix(".usdz") } }
}

// MARK: - Décalage mur par mur

extension Contour {
    /// Contour décalé vers l'extérieur, chaque côté `i` de la distance `distances[i]`
    /// (contour pris dans le sens anti-horaire). Les côtés voisins se recoupent ;
    /// deux côtés presque parallèles se raccordent par un petit retour d'équerre.
    public func offsetEdges(_ distances: [Double]) -> Contour {
        let c = counterClockwise
        let p = c.points, n = p.count
        guard n >= 3, distances.count == n else { return c }
        // Le sens a pu être inversé : remettre les distances dans l'ordre du contour anti-horaire.
        let d = c.points == points ? distances : Self.reversedEdgeValues(distances)
        func line(_ i: Int) -> (Vec2, Vec2) {
            let a = p[i], b = p[(i + 1) % n]
            let dir = (b - a).normalized
            let nrm = Vec2(dir.y, -dir.x)
            return (a + nrm * d[i], dir)
        }
        var out: [Vec2] = []
        for i in 0..<n {
            let (p0, d0) = line((i - 1 + n) % n)
            let (p1, d1) = line(i)
            let den = d0.cross(d1)
            if abs(den) < 1e-6 {
                // Côtés alignés : le sommet glisse sur la normale, avec un retour si les épaisseurs diffèrent.
                let corner = p[i]
                let nrm0 = Vec2(d0.y, -d0.x), nrm1 = Vec2(d1.y, -d1.x)
                out.append(corner + nrm0 * d[(i - 1 + n) % n])
                if abs(d[(i - 1 + n) % n] - d[i]) > 1e-6 { out.append(corner + nrm1 * d[i]) }
            } else {
                let t = (p1 - p0).cross(d1) / den
                out.append(p0 + d0 * t)
            }
        }
        return Contour(out)
    }

    /// Valeurs par côté, réordonnées pour le même contour parcouru en sens inverse.
    static func reversedEdgeValues<T>(_ v: [T]) -> [T] {
        // Côté i (P_i → P_i+1) du contour inversé = côté (n − 2 − i) mod n du contour d'origine.
        let n = v.count
        return (0..<n).map { v[((n - 2 - $0) % n + n) % n] }
    }
}

// MARK: - Surfaces (F-108)

/// Les deux surfaces de la maison (R-09) : surface de plancher et emprise au sol.
/// Calcul d'aide, à relire : la mairie fait foi.
public struct SurfaceReport: Equatable, Sendable {
    public enum Removal: String, Sendable { case lowHeight, parking
        public var label: String {
            switch self {
            case .lowHeight: "hauteur de 1,80 m ou moins"
            case .parking: "garage"
            }
        }
    }

    public struct RoomSurface: Equatable, Sendable {
        public var roomID: UUID
        public var name: String
        public var level: Int
        /// Salle du projet (extension, maison imaginée) : surface créée.
        public var isProject: Bool
        /// Surface au sol de la salle (nu intérieur, mm²).
        public var gross: Double
        /// Surface de plancher retenue (mm²).
        public var floorArea: Double
        public var removed: [(reason: Removal, area: Double)]

        public static func == (a: RoomSurface, b: RoomSurface) -> Bool {
            a.roomID == b.roomID && a.floorArea == b.floorArea && a.gross == b.gross
                && a.removed.map(\.reason) == b.removed.map(\.reason) && a.removed.map(\.area) == b.removed.map(\.area)
        }
    }

    public var perRoom: [RoomSurface]
    /// Surface de plancher totale, existant et projet (mm²).
    public var totalFloorArea: Double
    /// Emprise au sol (mm²) : projection des salles du niveau le plus bas avec leurs murs extérieurs (projet compris).
    public var footprint: Double
    /// Murs extérieurs dont l'épaisseur n'est ni mesurée ni déduite.
    public var estimatedOuterWalls: Int

    /// Surface de plancher créée par le projet (mm²).
    public var createdFloorArea: Double { perRoom.filter(\.isProject).reduce(0) { $0 + $1.floorArea } }

    public func floorArea(level: Int) -> Double {
        perRoom.filter { $0.level == level }.reduce(0) { $0 + $1.floorArea }
    }

    /// m² au dixième, virgule française (« 23,8 m² »).
    public static func m2(_ mm2: Double) -> String {
        String(format: "%.1f m²", mm2 / 1_000_000).replacingOccurrences(of: ".", with: ",")
    }
}

extension Building {
    /// Calcule les deux surfaces (F-108). Surface de plancher : nu intérieur, parties de 1,80 m
    /// ou moins de haut et garages retirés. Emprise au sol : salles du niveau le plus bas
    /// (sous-sol exclu), murs extérieurs entiers, cloisons pour moitié.
    public var surfaces: SurfaceReport {
        var per: [SurfaceReport.RoomSurface] = []
        for r in rooms {
            let gross = r.area
            var removed: [(reason: SurfaceReport.Removal, area: Double)] = []
            if r.usage == .garage {
                removed.append((.parking, gross))
            } else if r.height <= 1800 {
                removed.append((.lowHeight, gross))
            }
            let kept = max(0, gross - removed.reduce(0) { $0 + $1.area })
            per.append(.init(roomID: r.id, name: r.name, level: r.level, isProject: r.isProject, gross: gross, floorArea: kept, removed: removed))
        }
        let ground = levels.filter { $0 >= 0 }.first
        var footprint = 0.0
        var estimated = 0
        if let ground {
            for r in rooms(on: ground) {
                let ws = walls(of: r)
                footprint += r.outline.counterClockwise.offsetEdges(ws.map(\.outwardShare)).area
                estimated += ws.filter { $0.isOuter && $0.thicknessOrigin == .estimated }.count
            }
        }
        return SurfaceReport(perRoom: per, totalFloorArea: per.reduce(0) { $0 + $1.floorArea },
                             footprint: footprint, estimatedOuterWalls: estimated)
    }

    /// Les murs d'une salle, un par côté du contour anti-horaire ; sans relevé, des murs extérieurs
    /// à l'épaisseur par défaut de la maison, « estimée ».
    public func walls(of room: Room) -> [Wall] {
        let n = room.outline.points.count
        if let w = room.walls, w.count == n {
            // Un mur extérieur « estimé » suit l'épaisseur par défaut de la maison.
            return w.map { $0.isOuter && $0.thicknessOrigin == .estimated && $0.kind == .facade
                ? Wall(kind: .facade, thickness: wallThickness, thicknessOrigin: .estimated) : $0 }
        }
        return Array(repeating: Wall(kind: .facade, thickness: wallThickness, thicknessOrigin: .estimated), count: n)
    }

    /// Déduit les cloisons entre salles voisines d'un même niveau (R-05) : deux côtés face à face,
    /// presque parallèles, qui se recouvrent, à 3 cm à 1,5 m l'un de l'autre. L'écart devient
    /// l'épaisseur de la cloison (« calculée ») ; une épaisseur mesurée n'est jamais remplacée.
    /// Sous 3 cm (salles qui se touchent ou se recouvrent), cloison de 10 cm « estimée ».
    public mutating func deduceWalls() {
        for i in rooms.indices where rooms[i].walls?.count != rooms[i].outline.points.count {
            rooms[i].walls = walls(of: rooms[i])
        }
        // Repartir des murs extérieurs pour ce qui n'a pas été mesuré.
        for i in rooms.indices {
            for k in rooms[i].walls!.indices where rooms[i].walls![k].kind == .partition && rooms[i].walls![k].thicknessOrigin != .measured {
                rooms[i].walls![k] = Wall(kind: .facade, thickness: wallThickness, thicknessOrigin: .estimated)
            }
        }
        for i in rooms.indices {
            let a = rooms[i].outline.counterClockwise.points
            for j in rooms.indices where j > i && rooms[j].level == rooms[i].level {
                let b = rooms[j].outline.counterClockwise.points
                for ea in 0..<a.count {
                    for eb in 0..<b.count {
                        guard let gap = Self.facingGap(a[ea], a[(ea + 1) % a.count], b[eb], b[(eb + 1) % b.count]) else { continue }
                        let measured = rooms[i].walls![ea].thicknessOrigin == .measured ? rooms[i].walls![ea].thickness
                            : (rooms[j].walls![eb].thicknessOrigin == .measured ? rooms[j].walls![eb].thickness : nil)
                        let wall: Wall
                        if let measured {
                            wall = Wall(kind: .partition, thickness: measured, thicknessOrigin: .measured)
                        } else if gap < 30 {
                            wall = Wall(kind: .partition, thickness: 100, thicknessOrigin: .estimated)
                        } else {
                            wall = Wall(kind: .partition, thickness: gap, thicknessOrigin: .computed)
                        }
                        rooms[i].walls![ea] = wall
                        rooms[j].walls![eb] = wall
                    }
                }
            }
        }
    }

    /// Écart entre deux côtés face à face (directions opposées à 10° près, recouvrement d'au moins 30 cm,
    /// chacun du côté extérieur de l'autre), ou `nil`.
    static func facingGap(_ a0: Vec2, _ a1: Vec2, _ b0: Vec2, _ b1: Vec2) -> Double? {
        let da = a1 - a0, db = b1 - b0
        let la = da.length, lb = db.length
        guard la > 1, lb > 1 else { return nil }
        let ua = da * (1 / la), ub = db * (1 / lb)
        guard ua.dot(ub) < -cos(10 * Double.pi / 180) else { return nil }
        let nrm = Vec2(ua.y, -ua.x) // vers l'extérieur de la salle a
        let gap = ((b0 + b1) * 0.5 - a0).dot(nrm)
        guard gap > -60, gap <= 1500 else { return nil }
        // Recouvrement le long du côté a.
        let s0 = (b0 - a0).dot(ua), s1 = (b1 - a0).dot(ua)
        let overlap = min(la, max(s0, s1)) - max(0, min(s0, s1))
        guard overlap >= 300 else { return nil }
        return max(gap, 0)
    }
}
