import Foundation

/// Recherche rapide du point d'une surface le plus proche d'un point donné
/// (arbre de boîtes englobantes). Sert au recalage et à la mesure des écarts.
struct TriangleTree: Sendable {
    struct Hit: Sendable {
        var point: Vec3
        var distance: Double
        /// Indice du triangle dans le maillage d'origine.
        var triangle: Int
    }

    private struct Node: Sendable {
        var lo: Vec3
        var hi: Vec3
        /// Feuille : triangles `first..<first + count` de `order`. Sinon `count` = 0 et les enfants
        /// sont le nœud suivant et `first`.
        var first: Int
        var count: Int

        func squaredDistance(_ p: Vec3) -> Double {
            let x = max(lo.x - p.x, 0, p.x - hi.x), y = max(lo.y - p.y, 0, p.y - hi.y), z = max(lo.z - p.z, 0, p.z - hi.z)
            return x * x + y * y + z * z
        }
    }

    private var nodes: [Node] = []
    private var order: [Int] = []
    private var corners: [(Vec3, Vec3, Vec3)] = []

    /// Nil si le maillage n'a aucun triangle utilisable (vide, plat ou abîmé).
    init?(_ mesh: Mesh) {
        var centers = [Vec3](repeating: .zero, count: mesh.triangles.count)
        for (i, t) in mesh.triangles.enumerated() {
            let a = mesh.vertices[t.a], b = mesh.vertices[t.b], c = mesh.vertices[t.c]
            let area = (b - a).cross(c - a).length
            guard area.isFinite, area > 1e-12 else { continue }
            order.append(i)
            centers[i] = (a + b + c) / 3
        }
        guard !order.isEmpty else { return nil }
        build(0, order.count, centers, mesh)
        corners = order.map {
            let t = mesh.triangles[$0]
            return (mesh.vertices[t.a], mesh.vertices[t.b], mesh.vertices[t.c])
        }
    }

    private mutating func build(_ start: Int, _ end: Int, _ centers: [Vec3], _ mesh: Mesh) {
        var lo = Vec3(.infinity, .infinity, .infinity), hi = -lo
        var clo = lo, chi = hi
        func grow(_ lo: inout Vec3, _ hi: inout Vec3, _ p: Vec3) {
            lo = Vec3(min(lo.x, p.x), min(lo.y, p.y), min(lo.z, p.z))
            hi = Vec3(max(hi.x, p.x), max(hi.y, p.y), max(hi.z, p.z))
        }
        for k in start..<end {
            let t = mesh.triangles[order[k]]
            grow(&lo, &hi, mesh.vertices[t.a]); grow(&lo, &hi, mesh.vertices[t.b]); grow(&lo, &hi, mesh.vertices[t.c])
            grow(&clo, &chi, centers[order[k]])
        }
        let index = nodes.count
        guard end - start > 6 else {
            nodes.append(Node(lo: lo, hi: hi, first: start, count: end - start))
            return
        }
        nodes.append(Node(lo: lo, hi: hi, first: 0, count: 0))
        // Coupe au milieu, selon le plus grand côté.
        let s = chi - clo
        let axis: KeyPath<Vec3, Double> = s.x >= s.y && s.x >= s.z ? \.x : (s.y >= s.z ? \.y : \.z)
        let keys = order[start..<end].map { (centers[$0][keyPath: axis], $0) }.sorted { $0 < $1 }
        for (k, e) in keys.enumerated() { order[start + k] = e.1 }
        let mid = (start + end) / 2
        build(start, mid, centers, mesh)
        nodes[index].first = nodes.count
        build(mid, end, centers, mesh)
    }

    /// Point de la surface le plus proche de `p`.
    func closest(to p: Vec3) -> Hit {
        var best = (squared: Double.infinity, point: p, triangle: order[0])
        search(0, p, &best)
        return Hit(point: best.point, distance: best.squared.squareRoot(), triangle: best.triangle)
    }

    private func search(_ n: Int, _ p: Vec3, _ best: inout (squared: Double, point: Vec3, triangle: Int)) {
        let node = nodes[n]
        if node.count > 0 {
            for k in node.first..<(node.first + node.count) {
                let (a, b, c) = corners[k]
                let q = Self.closestPoint(p, a, b, c)
                let d = (q - p).dot(q - p)
                if d < best.squared { best = (d, q, order[k]) }
            }
            return
        }
        var near = n + 1, far = node.first
        var dNear = nodes[near].squaredDistance(p), dFar = nodes[far].squaredDistance(p)
        if dFar < dNear { swap(&near, &far); swap(&dNear, &dFar) }
        if dNear < best.squared { search(near, p, &best) }
        if dFar < best.squared { search(far, p, &best) }
    }

    /// Point du triangle (a, b, c) le plus proche de `p` (Ericson, Real-Time Collision Detection, 5.1.5).
    static func closestPoint(_ p: Vec3, _ a: Vec3, _ b: Vec3, _ c: Vec3) -> Vec3 {
        let ab = b - a, ac = c - a, ap = p - a
        let d1 = ab.dot(ap), d2 = ac.dot(ap)
        if d1 <= 0, d2 <= 0 { return a }
        let bp = p - b
        let d3 = ab.dot(bp), d4 = ac.dot(bp)
        if d3 >= 0, d4 <= d3 { return b }
        let vc = d1 * d4 - d3 * d2
        if vc <= 0, d1 >= 0, d3 <= 0 { return a + ab * (d1 / (d1 - d3)) }
        let cp = p - c
        let d5 = ab.dot(cp), d6 = ac.dot(cp)
        if d6 >= 0, d5 <= d6 { return c }
        let vb = d5 * d2 - d1 * d6
        if vb <= 0, d2 >= 0, d6 <= 0 { return a + ac * (d2 / (d2 - d6)) }
        let va = d3 * d6 - d5 * d4
        if va <= 0, d4 - d3 >= 0, d5 - d6 >= 0 { return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6))) }
        let s = va + vb + vc
        return a + ab * (vb / s) + ac * (vc / s)
    }
}

extension Mesh {
    /// Points répartis régulièrement sur la surface, en proportion de l'aire : la mesure ne dépend pas
    /// de la taille des triangles. Le tirage est toujours le même pour un même maillage.
    func surfacePoints(_ count: Int) -> [Vec3] {
        var cumulated: [Double] = []
        cumulated.reserveCapacity(triangles.count)
        var total = 0.0
        for t in triangles {
            let a = vertices[t.a]
            let area = (vertices[t.b] - a).cross(vertices[t.c] - a).length / 2
            if area.isFinite { total += area }
            cumulated.append(total)
        }
        guard total > 1e-12, count > 0 else { return [] }
        var rng = PlaneFit.SplitMix(seed: 11)
        var out: [Vec3] = []
        out.reserveCapacity(count)
        var i = 0
        for k in 0..<count {
            let target = (Double(k) + rng.unit()) / Double(count) * total
            while i < triangles.count - 1, cumulated[i] <= target { i += 1 }
            let t = triangles[i]
            let r = rng.unit().squareRoot(), s = rng.unit()
            out.append(vertices[t.a] * (1 - r) + vertices[t.b] * (r * (1 - s)) + vertices[t.c] * (r * s))
        }
        return out
    }
}
