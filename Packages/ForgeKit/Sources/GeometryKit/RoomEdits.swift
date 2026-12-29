import Foundation

// Ajouts à la main sur une salle (F-90, F-91) : fenêtre oubliée avec son embrasure, élément fixe contre un mur.

extension Room {
    /// Point du mur `wall` à `along` mm de son début, et la direction vers l'intérieur de la salle.
    public func wallFrame(_ wall: Int) -> (start: Vec2, direction: Vec2, inward: Vec2)? {
        let p = outline.points, n = p.count
        guard n >= 3, wall >= 0, wall < n else { return nil }
        let a = p[wall], b = p[(wall + 1) % n]
        let d = (b - a).normalized
        // Contour dans le sens inverse des aiguilles : l'intérieur est à gauche du mur.
        return (a, d, Vec2(-d.y, d.x))
    }

    /// Ajoute une fenêtre (ou porte) oubliée par le relevé. L'embrasure donne au mur une épaisseur minimale, estimée.
    public mutating func addOpening(_ kind: Opening.Kind, wall: Int, offset: Double, width: Double, height: Double,
                                    sill: Double, reveal: Double?, defaultWalls: [Wall]) {
        let len = wallLength(wall)
        let w = min(max(width, 100), len)
        let o = min(max(offset, 0), max(len - w, 0))
        openings.append(Opening(kind: kind, wall: wall, offset: o, width: w, height: height,
                                sill: kind == .window ? sill : 0, reveal: reveal, addedByHand: true))
        if let reveal, reveal > 0 {
            var ws = walls ?? defaultWalls
            if wall < ws.count, ws[wall].thicknessOrigin != .measured, ws[wall].thickness < reveal {
                ws[wall].thickness = min(reveal, 1500)
                ws[wall].thicknessOrigin = .estimated
            }
            walls = ws
        }
    }

    /// Élément fixe posé contre un mur : `along` = distance du début du mur au bord de l'élément.
    public func fixture(_ kind: Fixture.Kind, wall: Int, along: Double, width: Double, depth: Double,
                        height: Double, bottom: Double = 0) -> Fixture? {
        guard let f = wallFrame(wall) else { return nil }
        let rotation = atan2(f.direction.y, f.direction.x) * 180 / .pi
        // Une niche creuse le mur : son centre est derrière la face intérieure.
        let side = kind == .niche ? -1.0 : 1.0
        let center = f.start + f.direction * (along + width / 2) + f.inward * (side * depth / 2)
        return Fixture(kind: kind, center: center, rotation: rotation, width: width, depth: depth,
                       height: height, bottom: bottom, recognized: false, confirmed: true)
    }

    /// Niche plus profonde que son mur : alerte (F-91).
    public func nicheWarning(_ f: Fixture, wallThickness: Double) -> String? {
        guard f.kind == .niche, f.depth > wallThickness else { return nil }
        return "Cette niche (\(Int((f.depth / 10).rounded())) cm) est plus profonde que le mur (\(Int((wallThickness / 10).rounded())) cm) : vérifie l'une des deux cotes."
    }
}

/// La niche devient une pièce (F-102) : tablette aux cotes du creux, en millimètres d'impression.
public enum HousePiece {
    /// Jeu laissé de chaque côté pour que la tablette entre.
    public static let clearance = 2.0
    public static let thickness = 18.0

    /// Tablette pour une niche (posée dans le creux) ou un dessus de radiateur (qui déborde un peu).
    /// Trop grande pour le plateau : deux taquets imprimés, la tablette se coupe dans une planche.
    public static func shelf(for f: Fixture) -> FreePart? {
        let w: Double, d: Double, name: String
        switch f.kind {
        case .niche: w = f.width - 2 * clearance; d = f.depth - clearance; name = "Tablette de niche"
        case .radiator: w = f.width + 40; d = f.depth + 60; name = "Dessus de radiateur"
        default: return nil
        }
        if max(w, d) <= FreePart.maxSize {
            return FreePart(name: name, elements: [FreeElement(shape: .box, width: w, length: d, height: thickness, cornerRadius: 1)])
        }
        // Deux taquets en L de 40 mm de large, profonds comme la tablette (au plus le plateau).
        let depth = min(d, FreePart.maxSize)
        return FreePart(name: "Taquets pour \(name.lowercased())", elements: [
            FreeElement(shape: .box, width: 40, length: depth, height: 6, cornerRadius: 1),
            FreeElement(shape: .box, width: 40, length: 6, height: 40, x: 0, y: -depth / 2 + 3, z: 0),
        ])
    }

    /// Planche à couper quand la tablette ne tient pas sur le plateau.
    public static func board(for f: Fixture) -> (width: Double, depth: Double)? {
        switch f.kind {
        case .niche: return (f.width - 2 * clearance, f.depth - clearance)
        case .radiator: return (f.width + 40, f.depth + 60)
        default: return nil
        }
    }

    /// Ce qu'il faut confirmer avant d'imprimer : le relevé ne donne les cotes qu'à 10 à 20 cm près.
    public static let warning = "Cotes tirées du relevé de la maison, à 10 à 20 cm près : mesure le creux au mètre ou au pied à coulisse avant d'imprimer."
}
