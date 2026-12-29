import Foundation

/// Scans de synthèse, pour tester le scan sans iPhone : des cartes de profondeur calculées
/// par lancer de rayons sur un objet simple posé sur une table (plan z = 0), avec du bruit
/// et une dérive réglables. Millimètres, z vers le haut ; profondeurs rendues en mètres.
public enum SyntheticScan {
    public enum Shape: Sendable, Equatable {
        /// Cube posé sur la table, centré en (0, 0).
        case cube(side: Double)
        /// Cylindre plein posé sur la table, axe z.
        case cylinder(radius: Double, height: Double)
        /// Bol en demi-sphère ouvert en haut : rayon extérieur, épaisseur de paroi.
        case bowl(radius: Double, wall: Double)

        public var height: Double {
            switch self {
            case .cube(let s): s
            case .cylinder(_, let h): h
            case .bowl(let r, _): r
            }
        }
    }

    /// Distance le long du rayon jusqu'à la première surface touchée (table comprise), en mm.
    public static func hit(_ shape: Shape, origin o: Vec3, direction d: Vec3, tableRadius: Double = 400) -> Double? {
        var best = Double.infinity
        // Table : plan z = 0, disque de rayon donné.
        if d.z < -1e-9 {
            let t = -o.z / d.z
            let p = o + d * t
            if t > 0, (p.x * p.x + p.y * p.y).squareRoot() <= tableRadius { best = t }
        }
        switch shape {
        case .cube(let s):
            if let t = boxHit(o, d, lo: Vec3(-s / 2, -s / 2, 0), hi: Vec3(s / 2, s / 2, s)) { best = min(best, t) }
        case .cylinder(let r, let h):
            // Paroi.
            let a = d.x * d.x + d.y * d.y
            if a > 1e-12 {
                let b = 2 * (o.x * d.x + o.y * d.y), c = o.x * o.x + o.y * o.y - r * r
                let disc = b * b - 4 * a * c
                if disc >= 0 {
                    for t in [(-b - disc.squareRoot()) / (2 * a), (-b + disc.squareRoot()) / (2 * a)] where t > 0 {
                        let z = o.z + d.z * t
                        if z >= 0, z <= h { best = min(best, t) }
                    }
                }
            }
            // Dessus.
            if abs(d.z) > 1e-12 {
                let t = (h - o.z) / d.z
                let p = o + d * t
                if t > 0, p.x * p.x + p.y * p.y <= r * r { best = min(best, t) }
            }
        case .bowl(let r, let wall):
            // Sphères extérieure et intérieure centrées en (0, 0, r), gardées sous le bord (z ≤ r).
            let center = Vec3(0, 0, r)
            for radius in [r, r - wall] {
                let oc = o - center
                let b = 2 * oc.dot(d), c = oc.dot(oc) - radius * radius
                let disc = b * b - 4 * c
                guard disc >= 0 else { continue }
                for t in [(-b - disc.squareRoot()) / 2, (-b + disc.squareRoot()) / 2] where t > 0 {
                    if o.z + d.z * t <= r { best = min(best, t) }
                }
            }
            // Le bord du bol (anneau plat entre les deux sphères).
            if abs(d.z) > 1e-12 {
                let t = (r - o.z) / d.z
                let p = o + d * t
                let q = p.x * p.x + p.y * p.y
                if t > 0, q <= r * r, q >= (r - wall) * (r - wall) { best = min(best, t) }
            }
        }
        return best.isFinite ? best : nil
    }

    static func boxHit(_ o: Vec3, _ d: Vec3, lo: Vec3, hi: Vec3) -> Double? {
        var tmin = -Double.infinity, tmax = Double.infinity
        for (oc, dc, l, h) in [(o.x, d.x, lo.x, hi.x), (o.y, d.y, lo.y, hi.y), (o.z, d.z, lo.z, hi.z)] {
            if abs(dc) < 1e-12 {
                if oc < l || oc > h { return nil }
            } else {
                var t1 = (l - oc) / dc, t2 = (h - oc) / dc
                if t1 > t2 { swap(&t1, &t2) }
                tmin = max(tmin, t1); tmax = min(tmax, t2)
                if tmin > tmax { return nil }
            }
        }
        if tmin > 0 { return tmin }
        return tmax > 0 ? tmax : nil
    }

    /// Carte de profondeur vue par une caméra. `noise` : écart type du bruit (mm),
    /// `seed` : tirage reproductible. La profondeur rendue est la distance le long de l'axe de visée.
    public static func depth(of shape: Shape, camera: PinholeCamera, noise: Double = 0, seed: UInt64 = 1) -> DepthFrame {
        var rng = PlaneFit.SplitMix(seed: seed)
        var depth = [Float](repeating: 0, count: camera.width * camera.height)
        let forward = -camera.back
        for j in 0..<camera.height {
            for i in 0..<camera.width {
                let dir = camera.ray(u: Double(i) + 0.5, v: Double(j) + 0.5)
                guard let t = hit(shape, origin: camera.position, direction: dir) else { continue }
                var z = t * dir.dot(forward)
                if noise > 0 {
                    // Bruit gaussien (Box-Muller).
                    let u1 = max(rng.unit(), 1e-12), u2 = rng.unit()
                    z += noise * (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
                }
                depth[j * camera.width + i] = Float(z / 1000)
            }
        }
        return DepthFrame(camera: camera, depth: depth)
    }

    /// Caméras sur un tour autour de l'objet, à une hauteur et une distance données, qui le visent.
    /// `drift` (mm) décale peu à peu la position supposée de la caméra, comme le suivi d'ARKit.
    public static func orbit(count: Int, distance: Double, height: Double, target: Vec3,
                             width: Int = 64, height h: Int = 48, fx: Double = 60, drift: Double = 0) -> [PinholeCamera] {
        (0..<count).map { k in
            let a = Double(k) / Double(count) * 2 * .pi
            let p = Vec3(target.x + distance * cos(a), target.y + distance * sin(a), height)
            var cam = PinholeCamera.looking(from: p, at: target, fx: fx, width: width, height: h)
            cam.position = cam.position + Vec3(drift * Double(k) / Double(max(count, 1)), 0, 0)
            return cam
        }
    }
}
