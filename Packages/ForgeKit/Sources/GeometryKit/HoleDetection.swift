import Foundation

/// Contour d'un trou exprimé dans son plan, avec un indice de confiance.
public struct HoleOutline: Sendable, Equatable {
    /// Plan du trou ; la normale pointe hors du trou (vers l'utilisateur).
    public var plane: Plane
    /// Contour 2D dans le repère du plan (mm).
    public var contour: Contour
    /// Écart moyen des points du bord au plan (mm) : plus il est petit, plus le trou est plat.
    public var planarityError: Double

    public init(plane: Plane, contour: Contour, planarityError: Double) {
        self.plane = plane
        self.contour = contour
        self.planarityError = planarityError
    }

    /// Construit le contour à partir de points 3D relevés sur le bord du trou
    /// (touchés à l'écran ou extraits d'un scan), dans l'ordre où on fait le tour.
    public static func fromEdgePoints(_ points: [Vec3], viewer: Vec3? = nil) -> HoleOutline? {
        guard points.count >= 3, let plane = Plane.fit(points, towards: viewer) else { return nil }
        let contour = Contour(points.map(plane.project)).counterClockwise
        return HoleOutline(plane: plane, contour: contour, planarityError: plane.rmsError(points))
    }

    /// Cherche dans un scan la boucle de bord la plus proche du point touché.
    /// Le scan doit montrer le trou comme un vrai trou (bord libre) : c'est le cas
    /// avec la photogrammétrie, plus rarement avec le maillage LiDAR seul.
    public static func detect(in mesh: Mesh, near tap: Vec3, viewer: Vec3? = nil, maxDistance: Double = 30) -> HoleOutline? {
        let loops = mesh.boundaryLoops()
        var best: (loop: [Int], distance: Double)?
        for loop in loops {
            let d = loop.map { mesh.vertices[$0].distance(to: tap) }.min() ?? .infinity
            if d < maxDistance, d < (best?.distance ?? .infinity) { best = (loop, d) }
        }
        guard let loop = best?.loop else { return nil }
        return fromEdgePoints(loop.map { mesh.vertices[$0] }, viewer: viewer)
    }
}

/// Contrôle d'imprimabilité d'une pièce, affiché avant l'export.
public struct PrintReport: Sendable, Equatable {
    public var isWatertight: Bool
    public var volume: Double          // mm³
    public var size: Vec3              // mm
    public var triangleCount: Int

    public init(_ mesh: Mesh) {
        isWatertight = mesh.isWatertight
        volume = abs(mesh.signedVolume)
        size = mesh.size
        triangleCount = mesh.triangles.count
    }

    /// Masse estimée en grammes (PLA par défaut : 1,24 g/cm³), pièce pleine.
    public func mass(density gramsPerCm3: Double = 1.24) -> Double {
        volume / 1000 * gramsPerCm3
    }

    public var isPrintable: Bool { isWatertight && volume > 1 }
}
