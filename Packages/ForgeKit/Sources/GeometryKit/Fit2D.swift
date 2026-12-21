import Foundation

/// Calage d'un contour sur un autre (mode Miroir) : on compare la silhouette du cache
/// retourné au contour de l'emplacement vide relevé sur le véhicule.
public struct ContourFit: Sendable, Equatable {
    /// Rotation (radians), puis facteur d'échelle, puis translation, appliqués à la source.
    public var angle: Double
    public var scale: Double
    public var translation: Vec2
    /// Écart quadratique moyen après calage (mm).
    public var rmsError: Double
    /// Écart maximal après calage (mm).
    public var maxError: Double

    public func apply(_ p: Vec2) -> Vec2 {
        let c = cos(angle), s = sin(angle)
        return Vec2(c * p.x - s * p.y, s * p.x + c * p.y) * scale + translation
    }

    /// Transformation inverse : du contour cible vers la source.
    public func inverse(_ q: Vec2) -> Vec2 {
        ((q - translation) / scale).rotated(by: -angle)
    }
}

public enum Fit2D {
    /// Enveloppe convexe (chaîne monotone d'Andrew), sens trigonométrique.
    public static func convexHull(_ points: [Vec2]) -> Contour {
        let pts = points.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        guard pts.count >= 3 else { return Contour(pts) }
        func cross(_ o: Vec2, _ a: Vec2, _ b: Vec2) -> Double { (a - o).cross(b - o) }
        var lower: [Vec2] = []
        for p in pts {
            while lower.count >= 2, cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }
            lower.append(p)
        }
        var upper: [Vec2] = []
        for p in pts.reversed() {
            while upper.count >= 2, cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }
            upper.append(p)
        }
        lower.removeLast(); upper.removeLast()
        return Contour(lower + upper)
    }

    /// Silhouette d'une pièce vue selon son épaisseur : plan principal (le moins épais)
    /// et enveloppe convexe des sommets projetés.
    public static func silhouette(of mesh: Mesh) -> (plane: Plane, outline: Contour)? {
        guard let plane = Plane.fit(mesh.vertices) else { return nil }
        return (plane, convexHull(mesh.vertices.map(plane.project)))
    }

    /// Cale `source` sur `target` (ICP 2D) : rotation, translation et, si demandé, échelle uniforme.
    /// Plusieurs orientations de départ sont essayées pour éviter les faux minima.
    public static func fit(_ source: Contour, onto target: Contour, allowScale: Bool = true, samples: Int = 128) -> ContourFit? {
        guard source.count >= 3, target.count >= 3 else { return nil }
        let src = source.counterClockwise.resampled(count: samples).points
        let dst = target.counterClockwise.resampled(count: samples * 2).points
        let cs = centroid(src), cd = centroid(dst)
        var best: ContourFit?
        for k in 0..<8 {
            let a0 = Double(k) * .pi / 4
            var fit = ContourFit(angle: a0, scale: 1, translation: .zero, rmsError: .infinity, maxError: .infinity)
            // Départ : centres de gravité superposés.
            let rotated = cs.rotated(by: a0)
            fit.translation = cd - rotated
            for _ in 0..<40 {
                let moved = src.map(fit.apply)
                let pairs = moved.indices.map { (src[$0], nearest(moved[$0], in: dst)) }
                fit = solve(pairs, allowScale: allowScale)
            }
            let moved = src.map(fit.apply)
            let d = moved.map { $0.distance(to: nearest($0, in: dst)) }
            fit.rmsError = (d.reduce(0) { $0 + $1 * $1 } / Double(d.count)).squareRoot()
            fit.maxError = d.max() ?? 0
            if fit.rmsError < (best?.rmsError ?? .infinity) { best = fit }
        }
        return best
    }

    /// Comme `fit`, en essayant aussi la silhouette retournée : selon le sens de la normale
    /// trouvée pour la pièce, son contour peut apparaître en miroir de celui de l'emplacement.
    public static func fitAllowingMirror(_ source: Contour, onto target: Contour, allowScale: Bool = true) -> (fit: ContourFit, mirrored: Bool)? {
        let flipped = Contour(source.points.map { Vec2($0.x, -$0.y) })
        let a = fit(source, onto: target, allowScale: allowScale)
        let b = fit(flipped, onto: target, allowScale: allowScale)
        switch (a, b) {
        case let (a?, b?): return b.rmsError < a.rmsError * 0.8 ? (b, true) : (a, false)
        case let (a?, nil): return (a, false)
        case let (nil, b?): return (b, true)
        default: return nil
        }
    }

    /// Meilleure similitude (moindres carrés, méthode d'Umeyama en 2D) pour des paires de points.
    static func solve(_ pairs: [(Vec2, Vec2)], allowScale: Bool) -> ContourFit {
        let n = Double(pairs.count)
        let mp = pairs.reduce(Vec2.zero) { $0 + $1.0 } / n
        let mq = pairs.reduce(Vec2.zero) { $0 + $1.1 } / n
        var sxx = 0.0, sxy = 0.0, varP = 0.0
        for (p, q) in pairs {
            let a = p - mp, b = q - mq
            sxx += a.dot(b)
            sxy += a.cross(b)
            varP += a.dot(a)
        }
        let angle = atan2(sxy, sxx)
        let scale = allowScale && varP > 1e-12 ? (sxx * sxx + sxy * sxy).squareRoot() / varP : 1
        var fit = ContourFit(angle: angle, scale: scale, translation: .zero, rmsError: 0, maxError: 0)
        fit.translation = mq - Vec2(cos(angle) * mp.x - sin(angle) * mp.y, sin(angle) * mp.x + cos(angle) * mp.y) * scale
        return fit
    }

    static func centroid(_ p: [Vec2]) -> Vec2 { p.reduce(.zero, +) / Double(max(p.count, 1)) }

    static func nearest(_ p: Vec2, in pts: [Vec2]) -> Vec2 {
        var best = pts[0], bd = Double.infinity
        for q in pts {
            let d = (q - p).dot(q - p)
            if d < bd { bd = d; best = q }
        }
        return best
    }
}

/// Pose des fixations proposées sur l'emplacement au dos d'une pièce calée par `Fit2D`.
public enum FixturePlacement {
    public static func mesh(for proposals: [FixtureProposal], on part: Mesh, silhouettePlane plane: Plane,
                            fit: ContourFit, mirrored: Bool, otherSide: Bool) -> Mesh {
        guard !part.vertices.isEmpty else { return Mesh() }
        let heights = part.vertices.map(plane.signedDistance)
        let h = otherSide ? (heights.max() ?? 0) : (heights.min() ?? 0)
        let outward = otherSide ? plane.normal : -plane.normal
        var out = Mesh()
        for p in proposals {
            var q = fit.inverse(p.center)
            var a = p.angle - fit.angle
            if mirrored { q.y = -q.y; a = -a }
            let point = plane.lift(q, height: h)
            // Angle exprimé dans le repère de la fixation (axes propres à sa normale).
            let dir = plane.u * cos(a) + plane.v * sin(a)
            let frame = Plane(origin: point, normal: outward)
            let local = atan2(dir.dot(frame.v), dir.dot(frame.u))
            if let m = try? FixtureBuilder.placed(p.kind, at: point, outward: outward, angle: local) {
                out.append(m)
            }
        }
        return out
    }
}

extension Vec2 {
    func rotated(by a: Double) -> Vec2 { Vec2(cos(a) * x - sin(a) * y, sin(a) * x + cos(a) * y) }
}
