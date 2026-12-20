import Foundation

/// Réglages d'un bouchon (mode Combler). Toutes les cotes en millimètres.
public struct PlugSettings: Sendable, Codable, Equatable {
    /// Jeu entre le bouchon et le bord du trou (de chaque côté).
    public var clearance: Double = 0.2
    /// Profondeur de la partie qui entre dans le trou.
    public var depth: Double = 8
    /// Débord de la lèvre au-delà du bord du trou (0 = pas de lèvre, bouchon affleurant).
    public var lipWidth: Double = 1.5
    /// Épaisseur de la lèvre.
    public var lipThickness: Double = 1.2
    /// Chanfrein d'entrée en bas du bouchon, pour faciliter la pose.
    public var chamfer: Double = 0.6
    /// Épaisseur de paroi si le bouchon est creux (0 = plein).
    public var wallThickness: Double = 0

    public init() {}

    public init(clearance: Double, depth: Double, lipWidth: Double, lipThickness: Double, chamfer: Double, wallThickness: Double = 0) {
        self.clearance = clearance
        self.depth = depth
        self.lipWidth = lipWidth
        self.lipThickness = lipThickness
        self.chamfer = chamfer
        self.wallThickness = wallThickness
    }
}

public enum GeometryError: Error, Equatable, LocalizedError {
    case contourTooSmall
    case contourSelfIntersecting
    case invalidSettings(String)

    public var errorDescription: String? {
        switch self {
        case .contourTooSmall: "Le contour est trop petit ou trop peu précis pour fabriquer une pièce."
        case .contourSelfIntersecting: "Le contour se croise : reprends les points du bord dans l'ordre."
        case .invalidSettings(let why): "Réglage impossible : \(why)"
        }
    }
}

/// Fabrique de bouchons : du contour du trou à une pièce imprimable.
public enum PlugBuilder {
    /// Nombre de points de chaque couche : assez pour un rendu lisse, peu pour rester rapide.
    public static let resolution = 160

    /// Prépare un contour brut (relevé au doigt ou extrait d'un scan) : nettoyage, lissage, ré-échantillonnage.
    public static func prepare(_ raw: Contour, smoothing: Int = 2) -> Contour {
        var c = raw.removingDuplicates(epsilon: 0.05).counterClockwise
        if c.count < 3 { return c }
        if smoothing > 0 { c = c.smoothedChaikin(iterations: smoothing) }
        return c.resampled(count: resolution)
    }

    /// Construit le bouchon. Repère : le plan du trou est z = 0, la lèvre au-dessus (z > 0),
    /// la partie qui s'enfonce en dessous (z < 0).
    public static func build(hole raw: Contour, settings s: PlugSettings, smoothing: Int = 2) throws -> Mesh {
        let hole = prepare(raw, smoothing: smoothing)
        guard hole.count >= 3, hole.area > 1 else { throw GeometryError.contourTooSmall }
        guard !hole.isSelfIntersecting else { throw GeometryError.contourSelfIntersecting }
        guard s.depth > 0 else { throw GeometryError.invalidSettings("la profondeur doit être positive") }
        guard s.clearance >= 0, s.clearance < 5 else { throw GeometryError.invalidSettings("jeu entre 0 et 5 mm") }

        let body = hole.offset(by: -s.clearance)
        let minHalfWidth = min(body.size.x, body.size.y) / 2
        guard minHalfWidth > s.chamfer + 0.5 else { throw GeometryError.contourTooSmall }

        let chamfer = min(s.chamfer, s.depth / 2)
        var layers: [Layer] = []
        if chamfer > 0 {
            layers.append(Layer(body.offset(by: -chamfer), z: -s.depth))
            layers.append(Layer(body, z: -s.depth + chamfer))
        } else {
            layers.append(Layer(body, z: -s.depth))
        }
        if s.lipWidth > 0 && s.lipThickness > 0 {
            let lip = hole.offset(by: s.lipWidth)
            layers.append(Layer(body, z: 0))
            layers.append(Layer(lip, z: 0))
            // Petit arrondi visuel : le dessus de la lèvre est légèrement plus étroit.
            let topInset = min(s.lipThickness / 3, s.lipWidth / 2)
            layers.append(Layer(lip, z: s.lipThickness - topInset))
            layers.append(Layer(lip.offset(by: -topInset), z: s.lipThickness))
        } else {
            layers.append(Layer(body, z: 0))
        }

        var mesh = loft(layers)

        if s.wallThickness > 0 {
            // Bouchon creux : on retire un noyau en ajoutant une coque intérieure inversée.
            let core = body.offset(by: -s.wallThickness)
            guard min(core.size.x, core.size.y) > 1, s.depth > s.wallThickness + 0.5 else {
                throw GeometryError.invalidSettings("paroi trop épaisse pour ce trou")
            }
            let topZ = (s.lipWidth > 0 && s.lipThickness > 0) ? s.lipThickness : 0
            mesh = hollowed(mesh, core: core, floor: -s.depth + s.wallThickness, ceiling: topZ - s.wallThickness)
        }
        return mesh
    }

    /// Creuse un bouchon pour économiser la matière : on ajoute une cavité fermée (bulle interne)
    /// dont les faces regardent vers l'intérieur. Les trancheurs l'impriment comme une coque.
    /// Une cavité ouverte viendra avec les opérations booléennes (Manifold).
    static func hollowed(_ solid: Mesh, core: Contour, floor: Double, ceiling: Double) -> Mesh {
        guard ceiling > floor + 0.5 else { return solid }
        var cavity = extrude(core, from: floor, to: ceiling)
        cavity.triangles = cavity.triangles.map(\.flipped)
        return solid.appending(cavity)
    }

    /// Bouchon orienté pour l'impression : lèvre à plat sur le plateau.
    public static func printable(_ plug: Mesh) -> Mesh {
        plug.flippedUpsideDown().placedOnBed()
    }
}

/// Pièces paramétriques simples, utilisées par le mode Créer embarqué.
public enum ParametricParts {
    /// Entretoise (ou rondelle si la hauteur est faible).
    public static func spacer(outerDiameter: Double, innerDiameter: Double, height: Double) throws -> Mesh {
        guard outerDiameter > innerDiameter + 0.8, innerDiameter > 0, height > 0 else {
            throw GeometryError.invalidSettings("diamètre extérieur trop proche de l'intérieur")
        }
        return tube(outer: .circle(diameter: outerDiameter, segments: 128),
                    inner: .circle(diameter: innerDiameter, segments: 128),
                    from: 0, to: height)
    }

    /// Plaque (cale) rectangulaire aux coins arrondis.
    public static func plate(width: Double, length: Double, thickness: Double, cornerRadius: Double = 2) throws -> Mesh {
        guard width > 0, length > 0, thickness > 0 else { throw GeometryError.invalidSettings("cotes nulles") }
        return extrude(.roundedRectangle(width: width, height: length, cornerRadius: cornerRadius), from: 0, to: thickness)
    }

    /// Bouchon rond à partir d'un diamètre mesuré au pied à coulisse.
    public static func roundPlug(holeDiameter: Double, settings: PlugSettings) throws -> Mesh {
        try PlugBuilder.build(hole: .circle(diameter: holeDiameter, segments: PlugBuilder.resolution), settings: settings, smoothing: 0)
    }

    /// Bouchon rectangulaire (trou oblong ou carré).
    public static func rectangularPlug(width: Double, height: Double, cornerRadius: Double, settings: PlugSettings) throws -> Mesh {
        try PlugBuilder.build(hole: .roundedRectangle(width: width, height: height, cornerRadius: cornerRadius), settings: settings, smoothing: 0)
    }
}
