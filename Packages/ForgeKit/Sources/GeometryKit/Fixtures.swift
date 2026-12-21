import Foundation

/// Élément de fixation ajouté au dos d'une pièce.
public enum FixtureKind: Sendable, Equatable, Hashable {
    /// Pion plein (centrage, emboîtement simple).
    case peg(diameter: Double, length: Double)
    /// Fût pour une vis auto-taraudeuse : tube avec avant-trou.
    case screwBoss(screwDiameter: Double, length: Double)
    /// Clip rond qui se clipse dans un trou rond de la tôle.
    case roundClip(holeDiameter: Double, panelThickness: Double)
    /// Clip de la forme d'un trou rectangulaire.
    case rectClip(width: Double, height: Double, panelThickness: Double)

    public var title: String {
        switch self {
        case .peg: "Pion"
        case .screwBoss: "Fût de vis"
        case .roundClip: "Clip rond"
        case .rectClip: "Clip rectangulaire"
        }
    }

    public var systemImage: String {
        switch self {
        case .peg: "circle.fill"
        case .screwBoss: "screwdriver"
        case .roundClip: "circle.circle"
        case .rectClip: "rectangle.portrait"
        }
    }

    /// Description courte avec les cotes.
    public var detail: String {
        func mm(_ v: Double) -> String { String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") + " mm" }
        switch self {
        case .peg(let d, let l): return "Ø \(mm(d)), longueur \(mm(l))"
        case .screwBoss(let d, let l): return "vis Ø \(mm(d)), fût de \(mm(l))"
        case .roundClip(let d, _): return "pour trou Ø \(mm(d))"
        case .rectClip(let w, let h, _): return "pour trou \(mm(w)) × \(mm(h))"
        }
    }
}

/// Forme repérée sur l'emplacement vide (trou, vis apparente, fente), dans le repère du plan de l'emplacement.
public struct DetectedFeature: Sendable, Equatable {
    public enum Shape: Sendable, Equatable {
        case circle(diameter: Double)
        case rectangle(width: Double, height: Double)
    }

    public var shape: Shape
    public var center: Vec2
    /// Orientation du grand côté (radians), pour les rectangles.
    public var angle: Double

    public init(shape: Shape, center: Vec2, angle: Double = 0) {
        self.shape = shape
        self.center = center
        self.angle = angle
    }
}

/// Fixation proposée ou posée : type, position dans le plan, orientation, et pourquoi.
public struct FixtureProposal: Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var kind: FixtureKind
    public var center: Vec2
    public var angle: Double
    public var reason: String

    public init(kind: FixtureKind, center: Vec2, angle: Double = 0, reason: String) {
        self.kind = kind
        self.center = center
        self.angle = angle
        self.reason = reason
    }
}

/// Règles de choix d'une fixation selon ce que l'on voit sur l'emplacement.
///
/// - Petit trou rond (2 à 6,5 mm) ou vis apparente : fût de vis auto-taraudeuse.
/// - Trou rond moyen (6,5 à 16 mm) : clip rond qui s'y accroche.
/// - Trou rectangulaire ou fente : clip de la même forme.
/// - Plus petit que 2 mm, ou plus grand que 16 mm (rond) ou 45 mm (rectangle) : ignoré,
///   ce n'est probablement pas une fixation.
public enum FixtureRules {
    public static func propose(for f: DetectedFeature, panelThickness: Double = 1.0) -> FixtureProposal? {
        switch f.shape {
        case .circle(let d):
            if d < 2 || d > 16 { return nil }
            if d <= 6.5 {
                // Vis auto-taraudeuse : diamètre de vis ≈ diamètre du trou relevé.
                let screw = (d * 2).rounded() / 2
                return FixtureProposal(kind: .screwBoss(screwDiameter: max(screw, 2.5), length: 8), center: f.center,
                                       reason: "Petit trou ou vis de Ø \(fmt(d)) mm : fût pour revisser")
            }
            return FixtureProposal(kind: .roundClip(holeDiameter: d, panelThickness: panelThickness), center: f.center,
                                   reason: "Trou rond de Ø \(fmt(d)) mm : clip rond")
        case .rectangle(let w, let h):
            let big = max(w, h), small = min(w, h)
            if small < 2 || big > 45 { return nil }
            return FixtureProposal(kind: .rectClip(width: big, height: small, panelThickness: panelThickness), center: f.center,
                                   angle: f.angle, reason: "Trou rectangulaire \(fmt(big)) × \(fmt(small)) mm : clip de la même forme")
        }
    }

    static func fmt(_ v: Double) -> String { String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") }
}

/// Fabrication des fixations. Chaque fixation est un solide fermé qui part de la surface (z = 0)
/// et sort selon la normale ; sa base est enfoncée de 0,6 mm pour se souder à la pièce au tranchage.
public enum FixtureBuilder {
    public static let embed = 0.6

    /// Fixation dans son repère local : base à z = 0, sortie vers z > 0.
    public static func localMesh(_ kind: FixtureKind) throws -> Mesh {
        switch kind {
        case .peg(let d, let l):
            return extrude(.circle(diameter: d, segments: 48), from: -embed, to: l)
        case .screwBoss(let screw, let l):
            // Avant-trou à 85 % du diamètre de vis, paroi de 2 mm.
            let pilot = screw * 0.85
            return tube(outer: .circle(diameter: screw + 4, segments: 48), inner: .circle(diameter: pilot, segments: 48), from: -embed, to: l)
        case .roundClip(let d, let t):
            return try clip(hole: .circle(diameter: d, segments: 96), panelThickness: t)
        case .rectClip(let w, let h, let t):
            return try clip(hole: .roundedRectangle(width: w, height: h, cornerRadius: min(1, min(w, h) / 4)), panelThickness: t)
        }
    }

    /// Clip : un bouchon à clipser sans lèvre, retourné pour sortir de la pièce.
    static func clip(hole: Contour, panelThickness t: Double) throws -> Mesh {
        var s = PlugSettings()
        s.clearance = 0.2
        s.lipWidth = 0
        s.chamfer = 0.6
        s.snapFit = true
        s.panelThickness = t
        s.beadHeight = 0.35
        s.depth = t + 4
        let small = min(hole.size.x, hole.size.y)
        s.wallThickness = small >= 8 ? 1.2 : 0
        let plug = try PlugBuilder.build(hole: hole, settings: s, smoothing: 0)
        // Le bouchon s'enfonce vers z < 0 ; on le retourne pour qu'il sorte vers z > 0.
        return plug.flippedUpsideDown().translated(by: Vec3(0, 0, -embed))
    }

    /// Place une fixation sur une pièce : `point` sur la surface, `outward` la direction de sortie,
    /// `angle` la rotation autour de cette direction (pour les clips rectangulaires).
    public static func placed(_ kind: FixtureKind, at point: Vec3, outward: Vec3, angle: Double = 0) throws -> Mesh {
        let local = try localMesh(kind)
        let frame = Plane(origin: point, normal: outward)
        let c = cos(angle), s = sin(angle)
        return local.mapped { p in
            frame.lift(Vec2(c * p.x - s * p.y, s * p.x + c * p.y), height: p.z)
        }
    }
}

extension Contour {
    /// Vrai si le point est à l'intérieur du contour (règle pair-impair).
    public func contains(_ p: Vec2) -> Bool {
        var inside = false
        var j = count - 1
        for i in 0..<count {
            let a = points[i], b = points[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
}
