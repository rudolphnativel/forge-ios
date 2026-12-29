import Foundation

// Outils du scan libre, en pur Swift : caméra, plan de la table, boîte de l'objet, masque.
// Repère GeometryKit : millimètres, z vers le haut.

/// Caméra à sténopé : position et axes dans le monde, paramètres de l'image.
/// Comme ARKit : la caméra regarde vers −`back`, `up` vers le haut de l'image, v descend dans l'image.
public struct PinholeCamera: Sendable, Codable, Equatable {
    public var position: Vec3
    public var right: Vec3
    public var up: Vec3
    public var back: Vec3
    public var fx: Double
    public var fy: Double
    public var cx: Double
    public var cy: Double
    public var width: Int
    public var height: Int

    public init(position: Vec3, right: Vec3, up: Vec3, back: Vec3,
                fx: Double, fy: Double, cx: Double, cy: Double, width: Int, height: Int) {
        self.position = position; self.right = right; self.up = up; self.back = back
        self.fx = fx; self.fy = fy; self.cx = cx; self.cy = cy; self.width = width; self.height = height
    }

    /// Caméra placée en `position`, qui regarde `target`, z du monde vers le haut.
    public static func looking(from position: Vec3, at target: Vec3, fx: Double, width: Int, height: Int) -> PinholeCamera {
        let forward = (target - position).normalized
        var right = forward.cross(Vec3(0, 0, 1))
        if right.length < 1e-6 { right = Vec3(1, 0, 0) }
        right = right.normalized
        let up = right.cross(forward).normalized
        return PinholeCamera(position: position, right: right, up: up, back: -forward,
                             fx: fx, fy: fx, cx: Double(width) / 2, cy: Double(height) / 2, width: width, height: height)
    }

    /// Même caméra pour une image d'une autre taille (la carte de profondeur, plus petite).
    public func resized(width w: Int, height h: Int) -> PinholeCamera {
        let sx = Double(w) / Double(width), sy = Double(h) / Double(height)
        return PinholeCamera(position: position, right: right, up: up, back: back,
                             fx: fx * sx, fy: fy * sy, cx: cx * sx, cy: cy * sy, width: w, height: h)
    }

    /// Point du monde → pixel (u, v) et profondeur (mm). Nil derrière la caméra.
    public func project(_ p: Vec3) -> (u: Double, v: Double, depth: Double)? {
        let d = p - position
        let depth = -d.dot(back)
        guard depth > 1e-6 else { return nil }
        return (cx + fx * d.dot(right) / depth, cy - fy * d.dot(up) / depth, depth)
    }

    /// Pixel (u, v) à une profondeur donnée (mm) → point du monde.
    public func unproject(u: Double, v: Double, depth: Double) -> Vec3 {
        let x = (u - cx) / fx * depth
        let y = -(v - cy) / fy * depth
        return position + right * x + up * y - back * depth
    }

    /// Direction du rayon qui passe par le pixel (u, v).
    public func ray(u: Double, v: Double) -> Vec3 {
        (unproject(u: u, v: v, depth: 1) - position).normalized
    }
}

/// Carte de profondeur (en mètres, comme le LiDAR) avec sa caméra.
public struct DepthFrame: Sendable {
    public var camera: PinholeCamera
    /// Profondeur en mètres, ligne par ligne ; 0 ou non fini = pas de mesure.
    public var depth: [Float]
    /// Confiance du LiDAR (0 faible, 1 moyenne, 2 haute), facultative.
    public var confidence: [UInt8]?

    public init(camera: PinholeCamera, depth: [Float], confidence: [UInt8]? = nil) {
        self.camera = camera; self.depth = depth; self.confidence = confidence
    }

    /// Point du monde (mm) mesuré au pixel (i, j), s'il y en a un.
    public func point(_ i: Int, _ j: Int) -> Vec3? {
        let d = depth[j * camera.width + i]
        guard d.isFinite, d > 0 else { return nil }
        return camera.unproject(u: Double(i) + 0.5, v: Double(j) + 0.5, depth: Double(d) * 1000)
    }

    /// Tous les points mesurés, un pixel sur `step`.
    public func points(step: Int = 1) -> [Vec3] {
        var out: [Vec3] = []
        for j in stride(from: 0, to: camera.height, by: step) {
            for i in stride(from: 0, to: camera.width, by: step) {
                if let p = point(i, j) { out.append(p) }
            }
        }
        return out
    }
}

/// Plan de la table trouvé dans un nuage de points, même avec beaucoup de points parasites.
public enum PlaneFit {
    /// Tirage robuste : on essaie des plans passant par trois points, on garde celui qui porte
    /// le plus de points à `tolerance` près, puis on l'ajuste au mieux sur ces points.
    /// `up` : la normale rendue pointe de ce côté (vers le haut, contre la gravité).
    public static func robust(_ points: [Vec3], tolerance: Double = 4, up: Vec3 = Vec3(0, 0, 1),
                              maxTilt: Double = 25, iterations: Int = 300, seed: UInt64 = 7) -> Plane? {
        guard points.count >= 3 else { return nil }
        var rng = SplitMix(seed: seed)
        var best: (count: Int, plane: Plane)?
        let minCos = cos(maxTilt * .pi / 180)
        for _ in 0..<iterations {
            let a = points[rng.next(points.count)], b = points[rng.next(points.count)], c = points[rng.next(points.count)]
            let n = (b - a).cross(c - a)
            guard n.length > 1e-9 else { continue }
            var normal = n.normalized
            if normal.dot(up) < 0 { normal = -normal }
            // La table est presque horizontale : on écarte les murs et les flancs de l'objet.
            guard normal.dot(up.normalized) >= minCos else { continue }
            let plane = Plane(origin: a, normal: normal)
            var count = 0
            for p in points where abs(plane.signedDistance(p)) <= tolerance { count += 1 }
            if count > (best?.count ?? 0) { best = (count, plane) }
        }
        guard let found = best, found.count >= 3 else { return nil }
        let inliers = points.filter { abs(found.plane.signedDistance($0)) <= tolerance }
        guard var refined = Plane.fit(inliers) else { return found.plane }
        if refined.normal.dot(up) < 0 { refined = Plane(origin: refined.origin, normal: -refined.normal) }
        return refined
    }

    /// Générateur pseudo-aléatoire reproductible (les tests donnent toujours le même résultat).
    struct SplitMix {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func nextUInt64() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func next(_ n: Int) -> Int { Int(nextUInt64() % UInt64(n)) }
        mutating func unit() -> Double { Double(nextUInt64() >> 11) / Double(1 << 53) }
    }
}

/// Boîte autour de l'objet touché, posée sur la table.
public struct ObjectBox: Sendable, Codable, Equatable {
    /// Plan de la table (normale vers le haut).
    public var floor: Plane
    /// Centre de la boîte au niveau de la table.
    public var base: Vec3
    /// Demi-largeurs dans le plan (selon `floor.u` et `floor.v`) et hauteur, en mm.
    public var halfU: Double
    public var halfV: Double
    public var height: Double

    public init(floor: Plane, base: Vec3, halfU: Double, halfV: Double, height: Double) {
        self.floor = floor; self.base = base; self.halfU = halfU; self.halfV = halfV; self.height = height
    }

    /// Taille de l'objet (largeur, profondeur, hauteur), marge comprise.
    public var size: Vec3 { Vec3(halfU * 2, halfV * 2, height) }

    /// Le point est dans la boîte (au-dessus de la table).
    public func contains(_ p: Vec3, above: Double = 0) -> Bool {
        let d = p - base
        let h = d.dot(floor.normal)
        return h > above && h <= height && abs(d.dot(floor.u)) <= halfU && abs(d.dot(floor.v)) <= halfV
    }

    /// Les huit coins de la boîte.
    public var corners: [Vec3] {
        var out: [Vec3] = []
        for h in [0.0, height] {
            for su in [-1.0, 1.0] {
                for sv in [-1.0, 1.0] {
                    out.append(base + floor.u * (su * halfU) + floor.v * (sv * halfV) + floor.normal * h)
                }
            }
        }
        return out
    }

    /// Trouve l'objet touché : les points au-dessus de la table, reliés de proche en proche
    /// au point touché. `margin` (mm) est ajoutée tout autour.
    public static func find(points: [Vec3], floor: Plane, tapped: Vec3,
                            above: Double = 3, link: Double = 8, margin: Double = 6,
                            maxSize: Double = 500) -> ObjectBox? {
        // Points au-dessus de la table, sans le bruit au ras du plan.
        let raised = points.filter {
            let h = floor.signedDistance($0)
            return h > above && h < maxSize
        }
        guard !raised.isEmpty else { return nil }
        // Grille de cases de la taille du lien, pour trouver les voisins vite.
        struct Key: Hashable { var x: Int; var y: Int; var z: Int }
        func key(_ p: Vec3) -> Key { Key(x: Int((p.x / link).rounded(.down)), y: Int((p.y / link).rounded(.down)), z: Int((p.z / link).rounded(.down))) }
        var grid: [Key: [Int]] = [:]
        for (i, p) in raised.enumerated() { grid[key(p), default: []].append(i) }
        // Départ : le point relevé le plus proche du toucher (à 25 mm au plus).
        guard let start = raised.indices.min(by: { raised[$0].distance(to: tapped) < raised[$1].distance(to: tapped) }),
              raised[start].distance(to: tapped) < 25 else { return nil }
        var inObject = [Bool](repeating: false, count: raised.count)
        var queue = [start]
        inObject[start] = true
        var head = 0
        while head < queue.count {
            let p = raised[queue[head]]
            head += 1
            let k = key(p)
            for dx in -1...1 {
                for dy in -1...1 {
                    for dz in -1...1 {
                        for j in grid[Key(x: k.x + dx, y: k.y + dy, z: k.z + dz)] ?? [] where !inObject[j] {
                            if raised[j].distance(to: p) <= link {
                                inObject[j] = true
                                queue.append(j)
                            }
                        }
                    }
                }
            }
        }
        let object = queue.map { raised[$0] }
        guard object.count >= 10 else { return nil }
        // Étendue dans le repère de la table.
        let origin = floor.origin
        var uLo = Double.infinity, uHi = -Double.infinity, vLo = Double.infinity, vHi = -Double.infinity, hHi = 0.0
        for p in object {
            let d = p - origin
            let u = d.dot(floor.u), v = d.dot(floor.v), h = d.dot(floor.normal)
            uLo = min(uLo, u); uHi = max(uHi, u); vLo = min(vLo, v); vHi = max(vHi, v); hHi = max(hHi, h)
        }
        let base = origin + floor.u * ((uLo + uHi) / 2) + floor.v * ((vLo + vHi) / 2)
        return ObjectBox(floor: floor, base: base,
                         halfU: (uHi - uLo) / 2 + margin, halfV: (vHi - vLo) / 2 + margin, height: hHi + margin)
    }
}

/// Masque de l'objet dans une photo : la boîte projetée (enveloppe de ses coins).
public enum BoxMask {
    /// Contour de la boîte dans l'image (sens trigonométrique), ou nil si elle est derrière la caméra.
    public static func outline(of box: ObjectBox, in camera: PinholeCamera) -> [Vec2]? {
        var pts: [Vec2] = []
        for c in box.corners {
            guard let p = camera.project(c) else { return nil }
            pts.append(Vec2(p.u, p.v))
        }
        return convexHull(pts)
    }

    /// Masque octet par pixel (255 dans la boîte, 0 ailleurs), à la taille de l'image de la caméra.
    public static func mask(of box: ObjectBox, in camera: PinholeCamera) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: camera.width * camera.height)
        guard let hull = outline(of: box, in: camera), hull.count >= 3 else { return out }
        let minY = max(Int(hull.map(\.y).min()!.rounded(.down)), 0)
        let maxY = min(Int(hull.map(\.y).max()!.rounded(.up)), camera.height - 1)
        guard minY <= maxY else { return out }
        for y in minY...maxY {
            // Intersections de la ligne avec les côtés de l'enveloppe.
            let yc = Double(y) + 0.5
            var xs: [Double] = []
            for k in hull.indices {
                let a = hull[k], b = hull[(k + 1) % hull.count]
                if (a.y <= yc && b.y > yc) || (b.y <= yc && a.y > yc) {
                    xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
                }
            }
            guard let lo = xs.min(), let hi = xs.max() else { continue }
            let x0 = max(Int((lo - 0.5).rounded(.up)), 0), x1 = min(Int((hi - 0.5).rounded(.down)), camera.width - 1)
            guard x0 <= x1 else { continue }
            for x in x0...x1 { out[y * camera.width + x] = 255 }
        }
        return out
    }

    /// Enveloppe convexe (chaîne monotone d'Andrew).
    static func convexHull(_ input: [Vec2]) -> [Vec2] {
        let p = input.sorted { $0.x < $1.x || ($0.x == $1.x && $0.y < $1.y) }
        guard p.count > 2 else { return p }
        func cross(_ o: Vec2, _ a: Vec2, _ b: Vec2) -> Double { (a - o).cross(b - o) }
        var lower: [Vec2] = [], upper: [Vec2] = []
        for q in p {
            while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], q) <= 0 { lower.removeLast() }
            lower.append(q)
        }
        for q in p.reversed() {
            while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], q) <= 0 { upper.removeLast() }
            upper.append(q)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }
}
