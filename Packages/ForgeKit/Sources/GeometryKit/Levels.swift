import Foundation

// Niveaux empilés (F-86) et marge des surfaces près d'un seuil (F-100).

/// Calage d'un niveau sur le rez-de-chaussée : translation puis rotation autour de l'origine du niveau.
public struct LevelPlacement: Codable, Sendable, Equatable {
    public var offset: Vec2
    public var rotation: Double
    /// Calé à la main (glissé, tourné) plutôt que par l'escalier.
    public var byHand: Bool
    /// Décalage restant entre les deux relevés de l'escalier (mm), si calé par l'escalier.
    public var residual: Double?

    public init(offset: Vec2 = .zero, rotation: Double = 0, byHand: Bool = true, residual: Double? = nil) {
        self.offset = offset; self.rotation = rotation; self.byHand = byHand; self.residual = residual
    }
}

/// Résultat « près d'un seuil » (R-12).
public struct ThresholdMargin: Equatable, Sendable {
    /// Marge de la surface de plancher totale (m²).
    public var margin: Double
    public var total: Double
    /// Message si la fourchette chevauche le seuil.
    public var warning: String?
    /// Cotes à mesurer en priorité (identifiants de `Building.dimensions`).
    public var toMeasure: [String]
}

extension Building {
    public var levelPlacements: [Int: LevelPlacement] {
        get { levelPlacementValues ?? [:] }
        set { levelPlacementValues = newValue.isEmpty ? nil : newValue }
    }

    /// Cale un niveau en superposant son escalier sur celui du niveau du dessous (F-86).
    /// Renvoie le calage, ou `nil` s'il manque un escalier d'un côté.
    public func stairsPlacement(level: Int) -> LevelPlacement? {
        guard let below = rooms(on: level - 1).flatMap({ $0.fixtures ?? [] }).first(where: { $0.kind == .stairs }),
              let here = rooms(on: level).flatMap({ $0.fixtures ?? [] }).first(where: { $0.kind == .stairs }) else { return nil }
        // L'escalier vu d'en haut a la même emprise : on aligne les centres et l'orientation (à 180° près).
        var turn = below.rotation - here.rotation
        turn = (turn + 540).truncatingRemainder(dividingBy: 360) - 180
        if abs(turn) > 90 { turn += turn > 0 ? -180 : 180 }
        let a = turn * .pi / 180
        let c = here.center
        let rotated = Vec2(c.x * cos(a) - c.y * sin(a), c.x * sin(a) + c.y * cos(a))
        let offset = below.center - rotated
        let residual = abs(below.width - here.width) / 2 + abs(below.depth - here.depth) / 2
        return LevelPlacement(offset: offset, rotation: turn, byHand: false, residual: residual)
    }

    /// Applique le calage d'un niveau à ses salles (une seule fois : le calage est remis à zéro ensuite).
    public mutating func applyPlacement(_ p: LevelPlacement, level: Int) {
        for i in rooms.indices where rooms[i].level == level {
            rooms[i] = rooms[i].rotated(by: p.rotation, around: .zero).translated(by: p.offset)
            rooms[i].outline = rooms[i].outline.counterClockwise
        }
        var all = levelPlacements
        all[level] = LevelPlacement(byHand: p.byHand, residual: p.residual)
        levelPlacements = all
        deduceWalls()
    }

    /// Marge de la surface de plancher (R-12) : chaque cote non mesurée vaut ± 15 cm et déplace la surface
    /// de 0,15 m × la longueur du côté qui la croise. Message si la fourchette chevauche le seuil.
    public func floorMargin(threshold: Double = PermitRules.architectThreshold) -> ThresholdMargin {
        let report = surfaces
        var margin = 0.0
        var weights: [(String, Double)] = []
        for r in rooms where r.usage == .habitable && r.height > 1800 {
            let s = r.outline.size
            let long = max(s.x, s.y), short = min(s.x, s.y)
            if measured["\(r.id).longueur"] == nil { margin += 150 * short; weights.append(("\(r.id).longueur", short)) }
            if measured["\(r.id).largeur"] == nil { margin += 150 * long; weights.append(("\(r.id).largeur", long)) }
        }
        let total = report.totalFloorArea / 1_000_000
        let m = margin / 1_000_000
        let toMeasure = weights.sorted { $0.1 > $1.1 }.prefix(4).map(\.0)
        var warning: String?
        if m > 0, total - m <= threshold, total + m > threshold {
            warning = "Trop près du seuil de \(Int(threshold)) m² : mesure au mètre les cotes en tête de liste."
        }
        return ThresholdMargin(margin: m, total: total, warning: warning, toMeasure: warning == nil ? [] : toMeasure)
    }
}
