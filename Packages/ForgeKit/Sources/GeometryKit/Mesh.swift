import Foundation

/// Triangle d'un maillage : trois indices de sommets, sens trigonométrique vu de l'extérieur.
public struct Triangle: Hashable, Sendable, Codable {
    public var a: Int
    public var b: Int
    public var c: Int
    public init(_ a: Int, _ b: Int, _ c: Int) { self.a = a; self.b = b; self.c = c }
    public var flipped: Triangle { Triangle(a, c, b) }
}

/// Maillage triangulaire indexé, en millimètres.
public struct Mesh: Sendable, Codable, Equatable {
    public var vertices: [Vec3]
    public var triangles: [Triangle]

    public init(vertices: [Vec3] = [], triangles: [Triangle] = []) {
        self.vertices = vertices
        self.triangles = triangles
    }

    public var isEmpty: Bool { triangles.isEmpty }

    // MARK: Assemblage

    /// Ajoute un autre maillage (sans fusionner les sommets).
    public mutating func append(_ other: Mesh) {
        let offset = vertices.count
        vertices.append(contentsOf: other.vertices)
        triangles.append(contentsOf: other.triangles.map {
            Triangle($0.a + offset, $0.b + offset, $0.c + offset)
        })
    }

    public func appending(_ other: Mesh) -> Mesh {
        var m = self
        m.append(other)
        return m
    }

    // MARK: Transformations

    public func mapped(_ f: (Vec3) -> Vec3) -> Mesh {
        Mesh(vertices: vertices.map(f), triangles: triangles)
    }

    public func translated(by t: Vec3) -> Mesh { mapped { $0 + t } }

    public func scaled(by s: Double) -> Mesh { mapped { $0 * s } }

    /// Symétrie par rapport à un plan. Le sens des triangles est inversé pour
    /// que les normales restent tournées vers l'extérieur.
    public func mirrored(across plane: Plane) -> Mesh {
        let n = plane.normal.normalized
        let moved = mapped { p in
            let d = (p - plane.origin).dot(n)
            return p - n * (2 * d)
        }
        return Mesh(vertices: moved.vertices, triangles: triangles.map(\.flipped))
    }

    /// Retourne la pièce de 180° autour de l'axe X (rotation, sans changer le sens des faces).
    public func flippedUpsideDown() -> Mesh { mapped { Vec3($0.x, -$0.y, -$0.z) } }

    /// Pose la pièce sur le plateau : z minimal à 0, centrée en x et y.
    public func placedOnBed() -> Mesh {
        guard let b = bounds else { return self }
        let c = (b.min + b.max) / 2
        return translated(by: Vec3(-c.x, -c.y, -b.min.z))
    }

    // MARK: Mesures

    public var bounds: (min: Vec3, max: Vec3)? {
        guard var lo = vertices.first else { return nil }
        var hi = lo
        for v in vertices {
            lo = Vec3(Swift.min(lo.x, v.x), Swift.min(lo.y, v.y), Swift.min(lo.z, v.z))
            hi = Vec3(Swift.max(hi.x, v.x), Swift.max(hi.y, v.y), Swift.max(hi.z, v.z))
        }
        return (lo, hi)
    }

    /// Dimensions de la boîte englobante (mm).
    public var size: Vec3 {
        guard let b = bounds else { return .zero }
        return b.max - b.min
    }

    public func normal(of t: Triangle) -> Vec3 {
        let p0 = vertices[t.a], p1 = vertices[t.b], p2 = vertices[t.c]
        return (p1 - p0).cross(p2 - p0).normalized
    }

    /// Volume signé (mm³) ; positif si le maillage est fermé et orienté vers l'extérieur.
    public var signedVolume: Double {
        var v = 0.0
        for t in triangles {
            v += vertices[t.a].dot(vertices[t.b].cross(vertices[t.c]))
        }
        return v / 6
    }

    public var surfaceArea: Double {
        triangles.reduce(0) { acc, t in
            let p0 = vertices[t.a], p1 = vertices[t.b], p2 = vertices[t.c]
            return acc + (p1 - p0).cross(p2 - p0).length / 2
        }
    }

    // MARK: Topologie

    private struct Edge: Hashable { let from: Int; let to: Int }

    /// Vrai si chaque arête est partagée par exactement deux triangles de sens opposés :
    /// le maillage est fermé et imprimable.
    public var isWatertight: Bool {
        guard !triangles.isEmpty else { return false }
        var count: [Edge: Int] = [:]
        count.reserveCapacity(triangles.count * 3)
        for t in triangles {
            for (u, v) in [(t.a, t.b), (t.b, t.c), (t.c, t.a)] {
                if u == v { return false }
                count[Edge(from: u, to: v), default: 0] += 1
            }
        }
        for (e, n) in count {
            if n != 1 || count[Edge(from: e.to, to: e.from)] != 1 { return false }
        }
        return true
    }

    /// Boucles de bord : arêtes utilisées par un seul triangle, chaînées.
    /// C'est ainsi qu'on retrouve le contour d'un trou dans un scan.
    public func boundaryLoops() -> [[Int]] {
        var directed = Set<Edge>()
        for t in triangles {
            for (u, v) in [(t.a, t.b), (t.b, t.c), (t.c, t.a)] {
                directed.insert(Edge(from: u, to: v))
            }
        }
        // Arête de bord : son inverse n'existe pas. On la parcourt dans le sens inverse
        // pour que la boucle tourne autour du trou.
        var next: [Int: Int] = [:]
        for e in directed where !directed.contains(Edge(from: e.to, to: e.from)) {
            next[e.to] = e.from
        }
        var loops: [[Int]] = []
        var visited = Set<Int>()
        for start in next.keys.sorted() where !visited.contains(start) {
            var loop: [Int] = []
            var current = start
            while !visited.contains(current), let n = next[current] {
                visited.insert(current)
                loop.append(current)
                current = n
            }
            if current == start, loop.count >= 3 { loops.append(loop) }
        }
        return loops
    }

    // MARK: Réparation

    /// Fusionne les sommets plus proches que `tolerance` (mm) et retire les triangles dégénérés.
    /// Indispensable après un import STL ou la fusion de morceaux de scan.
    public func welded(tolerance: Double = 1e-4) -> Mesh {
        weldedKeepingTriangles(tolerance: tolerance).mesh
    }

    /// Comme `welded`, et renvoie aussi l'indice d'origine de chaque triangle conservé
    /// (pour garder les couleurs alignées).
    public func weldedKeepingTriangles(tolerance: Double = 1e-4) -> (mesh: Mesh, kept: [Int]) {
        struct Cell: Hashable { let x: Int; let y: Int; let z: Int }
        let inv = 1 / Swift.max(tolerance, 1e-9)
        func cell(_ p: Vec3) -> Cell {
            Cell(x: Int((p.x * inv).rounded(.down)), y: Int((p.y * inv).rounded(.down)), z: Int((p.z * inv).rounded(.down)))
        }
        var grid: [Cell: [Int]] = [:]
        var newVertices: [Vec3] = []
        var remap = [Int](repeating: 0, count: vertices.count)
        for (i, p) in vertices.enumerated() {
            let c = cell(p)
            var found: Int?
            search: for dx in -1...1 {
                for dy in -1...1 {
                    for dz in -1...1 {
                        for j in grid[Cell(x: c.x + dx, y: c.y + dy, z: c.z + dz)] ?? []
                        where newVertices[j].distance(to: p) <= tolerance {
                            found = j
                            break search
                        }
                    }
                }
            }
            if let j = found {
                remap[i] = j
            } else {
                remap[i] = newVertices.count
                grid[c, default: []].append(newVertices.count)
                newVertices.append(p)
            }
        }
        var tris: [Triangle] = []
        var kept: [Int] = []
        for (i, t0) in triangles.enumerated() {
            let t = Triangle(remap[t0.a], remap[t0.b], remap[t0.c])
            if t.a != t.b && t.b != t.c && t.a != t.c {
                tris.append(t)
                kept.append(i)
            }
        }
        return (Mesh(vertices: newVertices, triangles: tris), kept)
    }
}
