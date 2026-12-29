import Foundation

/// « Pièce ronde » : un objet tourné (bol, pot, bouchon, bague) refait parfaitement régulier.
///
/// On trouve l'axe vertical de l'objet scanné, on relève son profil (rayon à chaque hauteur),
/// puis on refait la pièce en faisant tourner ce profil. Millimètres, z vers le haut.
public enum RoundPart {
    /// Ce que l'analyse a trouvé sur le scan.
    public struct Analysis: Sendable, Equatable {
        /// Centre de l'axe (x, y).
        public var axis: Vec2
        /// Bas et haut de l'objet.
        public var bottom: Double
        public var top: Double
        /// Rayon extérieur, de bas en haut, à pas réguliers.
        public var radii: [Double]
        /// Écart moyen à un cercle parfait, rapporté au rayon (0 = parfaitement rond).
        public var roundnessError: Double

        /// L'objet est assez rond pour être refait tourné.
        public var isRound: Bool { roundnessError < 0.08 && radii.contains { $0 > 1 } }

        public var height: Double { top - bottom }
        public var step: Double { radii.count > 1 ? height / Double(radii.count - 1) : height }
    }

    /// Cercle des moindres carrés (méthode de Kåsa) : centre et rayon.
    public static func fitCircle(_ points: [Vec2]) -> (center: Vec2, radius: Double)? {
        guard points.count >= 3 else { return nil }
        // x² + y² + D x + E y + F = 0, résolu par les équations normales (3 × 3).
        var m = [[Double]](repeating: [0, 0, 0], count: 3)
        var r = [0.0, 0.0, 0.0]
        for p in points {
            let row = [p.x, p.y, 1.0]
            let rhs = -(p.x * p.x + p.y * p.y)
            for i in 0..<3 {
                for j in 0..<3 { m[i][j] += row[i] * row[j] }
                r[i] += row[i] * rhs
            }
        }
        guard let s = solve3(m, r) else { return nil }
        let center = Vec2(-s[0] / 2, -s[1] / 2)
        let rr = center.x * center.x + center.y * center.y - s[2]
        guard rr > 0 else { return nil }
        return (center, rr.squareRoot())
    }

    /// Analyse un scan : axe, profil extérieur, rondeur.
    public static func analyze(_ mesh: Mesh, slices: Int = 48) -> Analysis? {
        guard let b = mesh.bounds, b.max.z - b.min.z > 0.5, slices >= 2 else { return nil }
        guard let circle = fitCircle(mesh.vertices.map { Vec2($0.x, $0.y) }) else { return nil }
        let axis = circle.center
        let h = b.max.z - b.min.z
        // Rayon extérieur par tranche : le 95e centile des distances à l'axe (écarte les points aberrants).
        var buckets = [[Double]](repeating: [], count: slices)
        for v in mesh.vertices {
            let k = min(Int((v.z - b.min.z) / h * Double(slices - 1) + 0.5), slices - 1)
            buckets[k].append(Vec2(v.x - axis.x, v.y - axis.y).length)
        }
        var radii = [Double](repeating: 0, count: slices)
        var errors: [Double] = []
        for k in 0..<slices where !buckets[k].isEmpty {
            let sorted = buckets[k].sorted()
            let outer = sorted[min(Int(Double(sorted.count - 1) * 0.95), sorted.count - 1)]
            radii[k] = outer
            // Rondeur : écart des points extérieurs (au-delà de 80 % du rayon) à ce rayon.
            let shell = sorted.filter { $0 >= outer * 0.8 }
            if outer > 1, shell.count >= 6 {
                let mean = shell.reduce(0, +) / Double(shell.count)
                let dev = shell.reduce(0) { $0 + abs($1 - mean) } / Double(shell.count)
                errors.append(dev / outer)
            }
        }
        // Tranches vides : rayon de la voisine.
        for k in 1..<slices where radii[k] == 0 { radii[k] = radii[k - 1] }
        for k in stride(from: slices - 2, through: 0, by: -1) where radii[k] == 0 { radii[k] = radii[k + 1] }
        let error = errors.isEmpty ? 1 : errors.reduce(0, +) / Double(errors.count)
        return Analysis(axis: axis, bottom: b.min.z, top: b.max.z, radii: radii, roundnessError: error)
    }

    /// Refait la pièce tournée. `wall` > 0 : creuse par le haut (bol, pot) avec cette épaisseur
    /// de paroi et de fond ; sinon pleine. Posée sur le plateau, centrée.
    public static func rebuild(_ a: Analysis, wall: Double? = nil, segments: Int = 96) -> Mesh {
        let n = a.radii.count
        var profile: [Vec2] = [Vec2(0, a.bottom)]   // (rayon, hauteur), du bas sur l'axe…
        for k in 0..<n { profile.append(Vec2(max(a.radii[k], 0.2), a.bottom + Double(k) * a.step)) }
        if let t = wall, t > 0 {
            // … le long de l'extérieur, puis redescente par l'intérieur jusqu'au fond.
            let floorZ = a.bottom + t
            for k in stride(from: n - 1, through: 0, by: -1) {
                let z = a.bottom + Double(k) * a.step
                guard z > floorZ else { break }
                profile.append(Vec2(max(a.radii[k] - t, 0.2), z))
            }
            // Rayon intérieur au niveau du fond, interpolé.
            let f = min(max((floorZ - a.bottom) / max(a.step, 1e-9), 0), Double(n - 1))
            let i0 = Int(f.rounded(.down)), i1 = min(i0 + 1, n - 1)
            let rFloor = a.radii[i0] + (a.radii[i1] - a.radii[i0]) * (f - Double(i0)) - t
            profile.append(Vec2(max(rFloor, 0.2), floorZ))
            profile.append(Vec2(0, floorZ))
        } else {
            profile.append(Vec2(0, a.top))
        }
        return revolve(profile, segments: segments).placedOnBed()
    }

    /// Fait tourner un profil (rayon, hauteur) autour de l'axe z. Le profil commence et finit
    /// sur l'axe (rayon 0) : ces deux points deviennent des pôles, la pièce est fermée.
    public static func revolve(_ profile: [Vec2], segments: Int = 96) -> Mesh {
        guard profile.count >= 3, let first = profile.first, let last = profile.last else { return Mesh() }
        var mesh = Mesh()
        mesh.vertices.append(Vec3(0, 0, first.y))
        let inner = Array(profile.dropFirst().dropLast())
        for p in inner {
            for s in 0..<segments {
                let a = Double(s) / Double(segments) * 2 * .pi
                mesh.vertices.append(Vec3(p.x * cos(a), p.x * sin(a), p.y))
            }
        }
        mesh.vertices.append(Vec3(0, 0, last.y))
        let south = 0, north = mesh.vertices.count - 1
        func ring(_ i: Int, _ s: Int) -> Int { 1 + i * segments + (s % segments) }
        for s in 0..<segments { mesh.triangles.append(Triangle(south, ring(0, s + 1), ring(0, s))) }
        for i in 0..<(inner.count - 1) {
            for s in 0..<segments {
                let a = ring(i, s), b = ring(i, s + 1), c = ring(i + 1, s + 1), d = ring(i + 1, s)
                mesh.triangles.append(Triangle(a, b, c))
                mesh.triangles.append(Triangle(a, c, d))
            }
        }
        let l = inner.count - 1
        for s in 0..<segments { mesh.triangles.append(Triangle(north, ring(l, s), ring(l, s + 1))) }
        // Sens des faces : vers l'extérieur.
        if mesh.signedVolume < 0 { mesh.triangles = mesh.triangles.map(\.flipped) }
        return mesh
    }

    static func solve3(_ a: [[Double]], _ b: [Double]) -> [Double]? {
        var m = a, r = b
        for c in 0..<3 {
            guard let p = (c..<3).max(by: { abs(m[$0][c]) < abs(m[$1][c]) }), abs(m[p][c]) > 1e-12 else { return nil }
            m.swapAt(c, p); r.swapAt(c, p)
            for i in 0..<3 where i != c {
                let f = m[i][c] / m[c][c]
                for j in 0..<3 { m[i][j] -= f * m[c][j] }
                r[i] -= f * r[c]
            }
        }
        return (0..<3).map { r[$0] / m[$0][$0] }
    }
}
