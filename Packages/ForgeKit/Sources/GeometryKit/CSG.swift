import Foundation

// MARK: - Fusion et creusement de volumes (F-57)
//
// Opérations booléennes sur des maillages fermés, par arbre de partition de l'espace
// (méthode classique des « BSP » : chaque face coupe l'espace en devant / derrière).
// Pur Swift, sans dépendance. Les parcours d'arbre sont itératifs pour ne pas épuiser la pile
// sur des pièces à plusieurs milliers de faces. Le résultat est soudé et ses jonctions en T sont
// recousues, pour sortir un maillage fermé que le contrôle qualité accepte.

public enum CSG {
    /// A moins B : B creuse A.
    public static func subtract(_ a: Mesh, _ b: Mesh) -> Mesh {
        guard !a.isEmpty else { return Mesh() }
        guard !b.isEmpty, overlaps(a, b) else { return a }
        let na = Node(polygons(of: a)), nb = Node(polygons(of: b))
        na.invert()
        na.clip(to: nb)
        nb.clip(to: na)
        nb.invert()
        nb.clip(to: na)
        nb.invert()
        na.build(nb.allPolygons())
        na.invert()
        return mesh(from: na.allPolygons())
    }

    /// A moins chacun des volumes de `cuts`.
    public static func subtract(_ a: Mesh, all cuts: [Mesh]) -> Mesh {
        cuts.reduce(a) { subtract($0, $1) }
    }

    /// A et B réunis en un seul volume.
    public static func union(_ a: Mesh, _ b: Mesh) -> Mesh {
        guard !a.isEmpty else { return b }
        guard !b.isEmpty else { return a }
        guard overlaps(a, b) else { return a.appending(b) }
        let na = Node(polygons(of: a)), nb = Node(polygons(of: b))
        na.clip(to: nb)
        nb.clip(to: na)
        nb.invert()
        nb.clip(to: na)
        nb.invert()
        na.build(nb.allPolygons())
        return mesh(from: na.allPolygons())
    }

    /// La partie commune de A et B.
    public static func intersect(_ a: Mesh, _ b: Mesh) -> Mesh {
        guard !a.isEmpty, !b.isEmpty, overlaps(a, b) else { return Mesh() }
        let na = Node(polygons(of: a)), nb = Node(polygons(of: b))
        na.invert()
        nb.clip(to: na)
        nb.invert()
        na.clip(to: nb)
        nb.clip(to: na)
        na.build(nb.allPolygons())
        na.invert()
        return mesh(from: na.allPolygons())
    }

    /// Les boîtes englobantes se recouvrent-elles ? Sinon l'opération est inutile.
    static func overlaps(_ a: Mesh, _ b: Mesh) -> Bool {
        guard let ba = a.bounds, let bb = b.bounds else { return false }
        return ba.min.x <= bb.max.x && bb.min.x <= ba.max.x
            && ba.min.y <= bb.max.y && bb.min.y <= ba.max.y
            && ba.min.z <= bb.max.z && bb.min.z <= ba.max.z
    }

    static let epsilon = 1e-5

    // MARK: Plans et polygones

    struct Plane {
        var normal: Vec3
        var w: Double

        init(normal: Vec3, w: Double) { self.normal = normal; self.w = w }

        init?(_ a: Vec3, _ b: Vec3, _ c: Vec3) {
            let n = (b - a).cross(c - a)
            let len = n.length
            guard len > 1e-12 else { return nil }
            normal = n / len
            w = normal.dot(a)
        }

        var flipped: Plane { Plane(normal: -normal, w: -w) }
    }

    struct Polygon {
        var vertices: [Vec3]
        var plane: Plane

        var flipped: Polygon { Polygon(vertices: vertices.reversed(), plane: plane.flipped) }
    }

    private static let coplanar = 0, front = 1, back = 2, spanning = 3

    /// Range `p` devant, derrière, ou dans le plan (selon son sens) ; le coupe s'il est à cheval.
    static func split(_ p: Polygon, by plane: Plane,
                      coplanarFront: inout [Polygon], coplanarBack: inout [Polygon],
                      front f: inout [Polygon], back b: inout [Polygon]) {
        var kind = 0
        var types: [Int] = []
        types.reserveCapacity(p.vertices.count)
        for v in p.vertices {
            let t = plane.normal.dot(v) - plane.w
            let type = t < -epsilon ? back : (t > epsilon ? front : coplanar)
            kind |= type
            types.append(type)
        }
        switch kind {
        case coplanar:
            if plane.normal.dot(p.plane.normal) > 0 { coplanarFront.append(p) } else { coplanarBack.append(p) }
        case front:
            f.append(p)
        case back:
            b.append(p)
        default:
            var fv: [Vec3] = [], bv: [Vec3] = []
            let n = p.vertices.count
            for i in 0..<n {
                let j = (i + 1) % n
                let ti = types[i], tj = types[j]
                let vi = p.vertices[i], vj = p.vertices[j]
                if ti != back { fv.append(vi) }
                if ti != front { bv.append(vi) }
                if (ti | tj) == spanning {
                    let t = (plane.w - plane.normal.dot(vi)) / plane.normal.dot(vj - vi)
                    let v = vi + (vj - vi) * t
                    fv.append(v)
                    bv.append(v)
                }
            }
            if fv.count >= 3 { f.append(Polygon(vertices: fv, plane: p.plane)) }
            if bv.count >= 3 { b.append(Polygon(vertices: bv, plane: p.plane)) }
        }
    }

    // MARK: Arbre

    final class Node {
        var plane: Plane?
        var front: Node?
        var back: Node?
        var polygons: [Polygon] = []

        init(_ polygons: [Polygon] = []) {
            if !polygons.isEmpty { build(polygons) }
        }

        /// Tous les nœuds de l'arbre (parcours sans récursion).
        var nodes: [Node] {
            var out: [Node] = []
            var stack: [Node] = [self]
            while let n = stack.popLast() {
                out.append(n)
                if let f = n.front { stack.append(f) }
                if let b = n.back { stack.append(b) }
            }
            return out
        }

        /// Retourne le volume : l'intérieur devient l'extérieur.
        func invert() {
            for n in nodes {
                n.polygons = n.polygons.map(\.flipped)
                n.plane = n.plane?.flipped
                let f = n.front
                n.front = n.back
                n.back = f
            }
        }

        /// Retire de `polygons` tout ce qui est à l'intérieur de ce volume.
        func clip(_ polygons: [Polygon]) -> [Polygon] {
            var result: [Polygon] = []
            var stack: [(Node, [Polygon])] = [(self, polygons)]
            while let item = stack.popLast() {
                let (node, polys) = item
                guard let plane = node.plane else { result += polys; continue }
                var cf: [Polygon] = [], cb: [Polygon] = [], f: [Polygon] = [], b: [Polygon] = []
                for p in polys { CSG.split(p, by: plane, coplanarFront: &cf, coplanarBack: &cb, front: &f, back: &b) }
                f += cf
                b += cb
                if !f.isEmpty {
                    if let next = node.front { stack.append((next, f)) } else { result += f }
                }
                if !b.isEmpty, let next = node.back { stack.append((next, b)) }
            }
            return result
        }

        /// Retire de cet arbre tout ce qui est à l'intérieur de `other`.
        func clip(to other: Node) {
            for n in nodes { n.polygons = other.clip(n.polygons) }
        }

        func allPolygons() -> [Polygon] { nodes.flatMap(\.polygons) }

        /// Ajoute des polygones à l'arbre.
        func build(_ polygons: [Polygon]) {
            var stack: [(Node, [Polygon])] = [(self, polygons)]
            while let item = stack.popLast() {
                let (node, polys) = item
                guard let first = polys.first else { continue }
                if node.plane == nil { node.plane = first.plane }
                let plane = node.plane!
                var cf: [Polygon] = [], cb: [Polygon] = [], f: [Polygon] = [], b: [Polygon] = []
                for p in polys { CSG.split(p, by: plane, coplanarFront: &cf, coplanarBack: &cb, front: &f, back: &b) }
                node.polygons += cf
                node.polygons += cb
                if !f.isEmpty {
                    if node.front == nil { node.front = Node() }
                    stack.append((node.front!, f))
                }
                if !b.isEmpty {
                    if node.back == nil { node.back = Node() }
                    stack.append((node.back!, b))
                }
            }
        }
    }

    // MARK: Conversions

    static func polygons(of mesh: Mesh) -> [Polygon] {
        mesh.triangles.compactMap { t in
            let a = mesh.vertices[t.a], b = mesh.vertices[t.b], c = mesh.vertices[t.c]
            guard let plane = Plane(a, b, c) else { return nil }
            return Polygon(vertices: [a, b, c], plane: plane)
        }
    }

    /// Polygones → maillage soudé, sans triangle plat, jonctions en T recousues.
    static func mesh(from polygons: [Polygon]) -> Mesh {
        var raw = Mesh()
        for p in polygons {
            let vs = withoutCollinear(p.vertices)
            guard vs.count >= 3 else { continue }
            let o = raw.vertices.count
            raw.vertices += vs
            for k in 1..<(vs.count - 1) { raw.triangles.append(Triangle(o, o + k, o + k + 1)) }
        }
        var m = raw.welded(tolerance: 1e-4)
        m.triangles.removeAll { $0.a == $0.b || $0.b == $0.c || $0.c == $0.a }
        m = sewTJunctions(m)
        m.triangles.removeAll { t in
            t.a == t.b || t.b == t.c || t.c == t.a
                || (m.vertices[t.b] - m.vertices[t.a]).cross(m.vertices[t.c] - m.vertices[t.a]).length < 1e-10
        }
        return m
    }

    /// Retire les sommets alignés avec leurs voisins : le découpage en éventail ne crée alors pas de
    /// triangle plat ; les jonctions en T qu'ils formaient sont recousues ensuite.
    static func withoutCollinear(_ input: [Vec3]) -> [Vec3] {
        var vs = input
        var changed = true
        while changed && vs.count > 3 {
            changed = false
            for i in vs.indices {
                let p = vs[(i + vs.count - 1) % vs.count], q = vs[i], r = vs[(i + 1) % vs.count]
                if (q - p).cross(r - q).length < 1e-9 || (q - p).length < 1e-9 {
                    vs.remove(at: i)
                    changed = true
                    break
                }
            }
        }
        return vs
    }

    private struct DirectedEdge: Hashable { let from: Int; let to: Int }

    /// Une arête sans jumelle qui passe par un sommet d'une autre face est une « jonction en T » :
    /// on coupe le triangle à ce sommet pour que chaque arête ait sa jumelle.
    static func sewTJunctions(_ input: Mesh) -> Mesh {
        var m = input
        for _ in 0..<8 {
            var edges = Set<DirectedEdge>()
            for t in m.triangles {
                edges.insert(DirectedEdge(from: t.a, to: t.b))
                edges.insert(DirectedEdge(from: t.b, to: t.c))
                edges.insert(DirectedEdge(from: t.c, to: t.a))
            }
            let open = edges.filter { !edges.contains(DirectedEdge(from: $0.to, to: $0.from)) }
            guard !open.isEmpty else { break }
            // Sommets candidats, rangés dans une grille.
            let candidates = Array(m.vertices.indices)
            let cell = 2.0
            func key(_ p: Vec3) -> SIMDKey { SIMDKey(Int((p.x / cell).rounded(.down)), Int((p.y / cell).rounded(.down)), Int((p.z / cell).rounded(.down))) }
            var grid: [SIMDKey: [Int]] = [:]
            for v in candidates { grid[key(m.vertices[v]), default: []].append(v) }

            var splits: [DirectedEdge: [Int]] = [:]
            for e in open {
                let u = m.vertices[e.from], v = m.vertices[e.to]
                let d = v - u
                let len2 = d.dot(d)
                guard len2 > 1e-12 else { continue }
                let lo = Vec3(min(u.x, v.x), min(u.y, v.y), min(u.z, v.z))
                let hi = Vec3(max(u.x, v.x), max(u.y, v.y), max(u.z, v.z))
                let k0 = key(lo), k1 = key(hi)
                var found: [(Double, Int)] = []
                // Une arête très longue traverse beaucoup de cases : on se limite aux candidats directs.
                let cells = (k1.x - k0.x + 1) * (k1.y - k0.y + 1) * (k1.z - k0.z + 1)
                let pool: [Int]
                if cells > 4096 {
                    pool = candidates
                } else {
                    var p: [Int] = []
                    for x in k0.x...k1.x { for y in k0.y...k1.y { for z in k0.z...k1.z { p += grid[SIMDKey(x, y, z)] ?? [] } } }
                    pool = p
                }
                for w in pool where w != e.from && w != e.to {
                    let pw = m.vertices[w]
                    let t = (pw - u).dot(d) / len2
                    guard t > 1e-6, t < 1 - 1e-6 else { continue }
                    let closest = u + d * t
                    if closest.distance(to: pw) < 1e-4 { found.append((t, w)) }
                }
                if !found.isEmpty { splits[e] = found.sorted { $0.0 < $1.0 }.map(\.1) }
            }
            guard !splits.isEmpty else { break }
            var triangles: [Triangle] = []
            triangles.reserveCapacity(m.triangles.count + splits.count * 2)
            for t in m.triangles {
                // Au plus une arête coupée par passe : les autres le seront au tour suivant.
                let corners = [(t.a, t.b, t.c), (t.b, t.c, t.a), (t.c, t.a, t.b)]
                if let corner = corners.first(where: { splits[DirectedEdge(from: $0.0, to: $0.1)] != nil }) {
                    let (u, v, c) = corner
                    let chain = [u] + splits[DirectedEdge(from: u, to: v)]! + [v]
                    for k in 0..<(chain.count - 1) { triangles.append(Triangle(chain[k], chain[k + 1], c)) }
                } else {
                    triangles.append(t)
                }
            }
            m.triangles = triangles
        }
        return m
    }

    struct SIMDKey: Hashable {
        let x: Int, y: Int, z: Int
        init(_ x: Int, _ y: Int, _ z: Int) { self.x = x; self.y = y; self.z = z }
    }
}
