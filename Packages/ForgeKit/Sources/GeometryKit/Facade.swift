import Foundation

// Façade sur rue (F-94), corbeille des salles et nouveau relevé d'une salle (F-88).
// Pur Swift : les points de photo sont en pixels, les cotes en millimètres.

/// Passage d'un quadrilatère à un autre (perspective) : sert à mettre la façade à plat.
public struct Homography: Equatable, Sendable {
    /// Matrice 3 × 3, rangée par lignes, h[8] = 1.
    public var h: [Double]

    /// Homographie qui envoie `from[i]` sur `to[i]` (4 points chacun). `nil` si les points sont alignés.
    public init?(from: [Vec2], to: [Vec2]) {
        guard from.count == 4, to.count == 4 else { return nil }
        var a = [[Double]](repeating: [Double](repeating: 0, count: 9), count: 8)
        for i in 0..<4 {
            let (x, y, u, v) = (from[i].x, from[i].y, to[i].x, to[i].y)
            a[2 * i] = [x, y, 1, 0, 0, 0, -u * x, -u * y, u]
            a[2 * i + 1] = [0, 0, 0, x, y, 1, -v * x, -v * y, v]
        }
        // Élimination de Gauss avec pivot partiel.
        for c in 0..<8 {
            guard let p = (c..<8).max(by: { abs(a[$0][c]) < abs(a[$1][c]) }), abs(a[p][c]) > 1e-12 else { return nil }
            a.swapAt(c, p)
            for r in 0..<8 where r != c {
                let f = a[r][c] / a[c][c]
                if f != 0 { for k in c..<9 { a[r][k] -= f * a[c][k] } }
            }
        }
        h = (0..<8).map { a[$0][8] / a[$0][$0] } + [1]
    }

    public func apply(_ p: Vec2) -> Vec2 {
        let w = h[6] * p.x + h[7] * p.y + h[8]
        return Vec2((h[0] * p.x + h[1] * p.y + h[2]) / w, (h[3] * p.x + h[4] * p.y + h[5]) / w)
    }
}

/// Un point ou un trait pointé sur la façade (ouverture, égout, limite mitoyenne).
public struct FacadeMark: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case door, window, eaves, partyLimit
        public var label: String {
            switch self {
            case .door: "Porte"
            case .window: "Fenêtre"
            case .eaves: "Égout du toit"
            case .partyLimit: "Limite mitoyenne"
            }
        }
    }
    public var id: UUID
    public var kind: Kind
    /// Rectangle (porte, fenêtre) ou trait (égout, limite) en coordonnées à plat, de 0 à 1.
    public var a: Vec2
    public var b: Vec2

    public init(id: UUID = UUID(), kind: Kind, a: Vec2, b: Vec2) {
        self.id = id; self.kind = kind; self.a = a; self.b = b
    }
}

/// Façade sur rue (F-94) : photo, 4 coins, deux cotes au mètre qui donnent l'échelle.
public struct Facade: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    /// Photo d'origine, dans le dossier de la maison (jamais modifiée, F-93).
    public var photo: String
    /// Taille de la photo en pixels.
    public var photoSize: Vec2
    /// Coins de la façade sur la photo, en pixels : haut gauche, haut droit, bas droit, bas gauche.
    public var corners: [Vec2]
    /// Proportion largeur / hauteur de la façade à plat, avant que les cotes ne la fixent.
    public var aspect: Double
    /// Porte de référence, à plat (0…1), et ses cotes au mètre.
    public var reference: FacadeMark?
    public var doorWidth: Double?
    public var doorHeight: Double?
    public var marks: [FacadeMark]
    /// Porte ou fenêtre achetée, posée dans la baie de référence (F-103).
    public var replacement: OpeningReplacement?

    public init(id: UUID = UUID(), name: String = "Façade sur rue", photo: String, photoSize: Vec2, corners: [Vec2]? = nil) {
        self.id = id; self.name = name; self.photo = photo; self.photoSize = photoSize
        let w = photoSize.x, h = photoSize.y
        self.corners = corners ?? [Vec2(w * 0.15, h * 0.2), Vec2(w * 0.85, h * 0.2), Vec2(w * 0.85, h * 0.85), Vec2(w * 0.15, h * 0.85)]
        self.aspect = 1
        self.marks = []
        self.aspect = Facade.estimatedAspect(self.corners)
    }

    /// Proportion tirée des côtés du quadrilatère (moyenne des côtés opposés) : une estimation, avant échelle.
    public static func estimatedAspect(_ c: [Vec2]) -> Double {
        guard c.count == 4 else { return 1 }
        let w = ((c[1] - c[0]).length + (c[2] - c[3]).length) / 2
        let h = ((c[3] - c[0]).length + (c[2] - c[1]).length) / 2
        return h > 0 ? w / h : 1
    }

    /// Photo → façade à plat (0…1 sur chaque axe).
    public var toFlat: Homography? {
        Homography(from: corners, to: [Vec2(0, 0), Vec2(1, 0), Vec2(1, 1), Vec2(0, 1)])
    }

    /// Façade à plat (0…1) → photo.
    public var toPhoto: Homography? {
        Homography(from: [Vec2(0, 0), Vec2(1, 0), Vec2(1, 1), Vec2(0, 1)], to: corners)
    }

    /// Taille réelle de la façade (mm), fixée par la porte de référence et ses deux cotes au mètre.
    public var size: Vec2? {
        guard let r = reference, let dw = doorWidth, let dh = doorHeight, dw > 0, dh > 0 else { return nil }
        let fw = abs(r.b.x - r.a.x), fh = abs(r.b.y - r.a.y)
        guard fw > 1e-6, fh > 1e-6 else { return nil }
        return Vec2(dw / fw, dh / fh)
    }

    /// Cote lue d'une marque : largeur et hauteur d'un rectangle, ou hauteur au-dessus du sol d'un trait.
    public func measure(_ m: FacadeMark) -> (width: Double, height: Double, heightAboveGround: Double)? {
        guard let s = size else { return nil }
        let w = abs(m.b.x - m.a.x) * s.x
        let h = abs(m.b.y - m.a.y) * s.y
        let above = (1 - max(m.a.y, m.b.y)) * s.y
        let top = (1 - min(m.a.y, m.b.y)) * s.y
        return (w, h, m.kind == .eaves ? top : above)
    }
}

/// Salle supprimée, gardée 30 jours (F-88).
public struct TrashedRoom: Codable, Sendable, Equatable, Identifiable {
    public var room: Room
    public var deletedAt: Date
    public var id: UUID { room.id }
    public init(room: Room, deletedAt: Date = Date()) { self.room = room; self.deletedAt = deletedAt }
}

/// Ce qui change entre l'ancien et le nouveau relevé d'une salle (E-10).
public struct RoomComparison: Equatable, Sendable {
    public var areaBefore: Double
    public var areaAfter: Double
    public var openingsBefore: Int
    public var openingsAfter: Int
    public var fixturesBefore: Int
    public var fixturesAfter: Int
    /// Cotes mesurées contredites de plus de 10 cm par le nouveau relevé (gardées, écart signalé).
    public var contradicted: [String]

    public init(old: Room, new: Room, measured: [String: Double] = [:]) {
        areaBefore = old.area; areaAfter = new.area
        openingsBefore = old.openings.count; openingsAfter = new.openings.count
        fixturesBefore = old.fixtures?.count ?? 0; fixturesAfter = new.fixtures?.count ?? 0
        var list: [String] = []
        let size = new.outline.size
        let checks: [(String, String, Double)] = [
            ("longueur", "Longueur", max(size.x, size.y)),
            ("largeur", "Largeur", min(size.x, size.y)),
            ("hauteur", "Hauteur sous plafond", new.height),
        ]
        for (key, label, value) in checks {
            if let m = measured["\(old.id).\(key)"], abs(value - m) > 100 { list.append(label) }
        }
        contradicted = list
    }
}

extension Building {
    /// Salles supprimées depuis moins de 30 jours.
    public var trash: [TrashedRoom] {
        get { trashed ?? [] }
        set { trashed = newValue.isEmpty ? nil : newValue }
    }

    /// Met une salle à la corbeille ; renvoie l'élément pour « Annuler ».
    @discardableResult
    public mutating func deleteRoom(_ id: UUID, now: Date = Date()) -> TrashedRoom? {
        guard let i = rooms.firstIndex(where: { $0.id == id }) else { return nil }
        let t = TrashedRoom(room: rooms.remove(at: i), deletedAt: now)
        trash.append(t)
        deduceWalls()
        return t
    }

    /// Remet une salle de la corbeille à sa place.
    public mutating func restoreRoom(_ id: UUID) {
        guard let i = trash.firstIndex(where: { $0.id == id }) else { return }
        let t = trash.remove(at: i)
        rooms.append(t.room)
        deduceWalls()
    }

    /// Vide ce qui a plus de 30 jours.
    public mutating func purgeTrash(now: Date = Date()) {
        trash.removeAll { now.timeIntervalSince($0.deletedAt) > 30 * 86_400 }
    }

    /// Remplace une salle par son nouveau relevé : même id, même nom, cotes mesurées gardées.
    public mutating func replaceRoom(_ id: UUID, with new: Room) {
        guard let i = rooms.firstIndex(where: { $0.id == id }) else { return }
        var r = new
        r.id = id
        r.name = rooms[i].name
        r.usage = rooms[i].usage
        r.needsReview = nil
        rooms[i] = r
        deduceWalls()
    }
}

extension Room {
    /// Salle tournée d'un angle (degrés) autour d'un point, éléments fixes compris.
    public func rotated(by degrees: Double, around c: Vec2) -> Room {
        let a = degrees * .pi / 180, ca = cos(a), sa = sin(a)
        func turn(_ p: Vec2) -> Vec2 {
            let d = p - c
            return c + Vec2(d.x * ca - d.y * sa, d.x * sa + d.y * ca)
        }
        var r = self
        r.outline = Contour(outline.points.map(turn))
        r.fixtures = fixtures?.map { var f = $0; f.center = turn(f.center); f.rotation += degrees; return f }
        return r
    }

    /// Salle déplacée, éléments fixes compris.
    public func translated(by t: Vec2) -> Room {
        var r = self
        r.outline = outline.translated(by: t)
        r.fixtures = fixtures?.map { var f = $0; f.center = f.center + t; return f }
        return r
    }

    /// Nouveau relevé d'une salle posé sur l'ancien (chaque relevé a son propre repère) : on essaie les
    /// angles qui rendent les plus longs murs parallèles, et on garde celui où les coins tombent le mieux.
    public func aligned(onto old: Room) -> Room {
        func longest(_ c: Contour) -> Double {
            let p = c.points, n = p.count
            guard n >= 2 else { return 0 }
            let i = (0..<n).max { (p[($0 + 1) % n] - p[$0]).length < (p[($1 + 1) % n] - p[$1]).length } ?? 0
            let d = p[(i + 1) % n] - p[i]
            return atan2(d.y, d.x) * 180 / .pi
        }
        let base = longest(old.outline) - longest(outline)
        var best = self.translated(by: old.outline.centroid - outline.centroid)
        var bestScore = Double.infinity
        for k in 0..<4 {
            let turned = rotated(by: base + Double(k) * 90, around: outline.centroid)
            let moved = turned.translated(by: old.outline.centroid - turned.outline.centroid)
            let score = moved.outline.points.reduce(0.0) { sum, p in
                sum + (old.outline.points.map { ($0 - p).length }.min() ?? 0)
            }
            if score < bestScore { bestScore = score; best = moved }
        }
        best.outline = best.outline.counterClockwise
        return best
    }
}
