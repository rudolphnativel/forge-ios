import Foundation

/// Plans de caractéristiques produits par un réseau « image → 3D » (SF3D, TripoSR).
///
/// Trois plans (xy, xz, yz) de `channels` canaux et `resolution`² cases, rangés
/// comme le tenseur `[3, channels, resolution, resolution]` du réseau.
/// L'échantillonnage reproduit `grid_sample(..., align_corners: true)` de PyTorch :
/// la coordonnée -1 tombe au centre de la première case, +1 au centre de la dernière.
public struct Triplane: Sendable {
    public let channels: Int
    public let resolution: Int
    public let values: [Float]

    public init(channels: Int, resolution: Int, values: [Float]) throws {
        guard channels > 0, resolution > 1, values.count == 3 * channels * resolution * resolution else {
            throw GeometryError.invalidSettings("triplan de taille inattendue")
        }
        self.channels = channels
        self.resolution = resolution
        self.values = values
    }

    /// Nombre de valeurs par point : trois plans concaténés.
    public var featureCount: Int { 3 * channels }

    /// Écrit dans `out` (à partir de `offset`) les caractéristiques du point `p`,
    /// donné en coordonnées normalisées [-1, 1]. Ordre : plan xy, xz puis yz.
    public func features(at p: Vec3, into out: inout [Float], offset: Int) {
        let pairs: [(Double, Double)] = [(p.x, p.y), (p.x, p.z), (p.y, p.z)]
        let r = resolution
        let plane = channels * r * r
        values.withUnsafeBufferPointer { v in
            for (k, pair) in pairs.enumerated() {
                // x → colonne (largeur), y → ligne (hauteur), comme grid_sample.
                let fx = (min(max(pair.0, -1), 1) + 1) * 0.5 * Double(r - 1)
                let fy = (min(max(pair.1, -1), 1) + 1) * 0.5 * Double(r - 1)
                let x0 = min(Int(fx), r - 2), y0 = min(Int(fy), r - 2)
                let tx = Float(fx - Double(x0)), ty = Float(fy - Double(y0))
                let w00 = (1 - tx) * (1 - ty), w10 = tx * (1 - ty)
                let w01 = (1 - tx) * ty, w11 = tx * ty
                let base = k * plane + y0 * r + x0
                for c in 0..<channels {
                    let i = base + c * r * r
                    out[offset + k * channels + c] =
                        v[i] * w00 + v[i + 1] * w10 + v[i + r] * w01 + v[i + r + 1] * w11
                }
            }
        }
    }

    /// Caractéristiques d'une série de points, à plat : `points.count × featureCount`.
    public func features(at points: [Vec3]) -> [Float] {
        var out = [Float](repeating: 0, count: points.count * featureCount)
        for (i, p) in points.enumerated() { features(at: p, into: &out, offset: i * featureCount) }
        return out
    }
}

/// Réglages de la reconstruction à partir d'un triplan.
public struct NeuralFieldSettings: Sendable {
    /// Demi-côté de la boîte étudiée, dans le repère du réseau (0,87 pour SF3D).
    public var radius: Double = 0.87
    /// Cases par côté de la grille de densité (plus = plus fin, plus lent).
    public var resolution: Int = 112
    /// Seuil de densité qui sépare l'intérieur de l'extérieur (10 pour SF3D, 25 pour TripoSR).
    public var threshold: Float = 25
    /// Points envoyés d'un coup au décodeur.
    public var batchSize: Int = 32_768
    /// Morceaux détachés plus petits que cette part de la surface : supprimés.
    public var minimumComponentShare: Double = 0.02

    public init() {}
}

/// Reconstruction d'une pièce colorée à partir d'un triplan et d'un décodeur.
///
/// Le décodeur reçoit `n × featureCount` valeurs et rend `n × 4` valeurs
/// (densité puis rouge, vert, bleu). Les sorties brutes sont acceptées :
/// une densité négative fait appliquer `exp(x − 1)`, une couleur hors de [0, 1]
/// fait appliquer une sigmoïde.
public enum NeuralField {
    public typealias Decoder = (_ features: [Float], _ count: Int) throws -> [Float]
    /// Reçoit des points dans le repère du réseau (±radius), rend `n × 4` valeurs.
    public typealias Query = (_ points: [Vec3]) throws -> [Float]

    /// Variante où l'on échantillonne soi-même le triplan avant le décodeur.
    public static func reconstruct(
        triplane: Triplane,
        settings: NeuralFieldSettings = NeuralFieldSettings(),
        progress: ((Double) -> Void)? = nil,
        decode: Decoder
    ) throws -> PaintedMesh {
        try reconstruct(settings: settings, progress: progress) { points in
            try decode(triplane.features(at: points.map { $0 / settings.radius }), points.count)
        }
    }

    /// Variante générique : le réseau répond directement pour une liste de points.
    public static func reconstruct(
        settings: NeuralFieldSettings = NeuralFieldSettings(),
        progress: ((Double) -> Void)? = nil,
        query: Query
    ) throws -> PaintedMesh {
        let n = max(settings.resolution, 8)
        let side = n + 1
        let step = 2 * settings.radius / Double(n)
        let origin = Vec3(-settings.radius, -settings.radius, -settings.radius)
        let total = side * side * side

        // 1. Densité sur la grille, par paquets.
        var density = [Float](repeating: 0, count: total)
        var raw = true
        var start = 0
        var sawNegative = false
        var chunkValues: [[Float]] = []
        var chunkStarts: [Int] = []
        while start < total {
            let count = min(settings.batchSize, total - start)
            var points: [Vec3] = []
            points.reserveCapacity(count)
            for idx in start..<(start + count) {
                let i = idx % side, j = (idx / side) % side, k = idx / (side * side)
                let p = origin + Vec3(Double(i), Double(j), Double(k)) * step
                points.append(p)
            }
            let out = try query(points)
            guard out.count >= count * 4 else { throw GeometryError.invalidSettings("réponse du décodeur incomplète") }
            var d = [Float](repeating: 0, count: count)
            for q in 0..<count {
                d[q] = out[q * 4]
                if d[q] < 0 { sawNegative = true }
            }
            chunkValues.append(d)
            chunkStarts.append(start)
            start += count
            progress?(0.8 * Double(start) / Double(total))
        }
        raw = sawNegative
        for (c, d) in chunkValues.enumerated() {
            let s = chunkStarts[c]
            for q in 0..<d.count { density[s + q] = raw ? Float(Foundation.exp(Double(min(d[q], 40)) - 1)) : d[q] }
        }
        // Bord de la grille forcé à vide : la surface est toujours fermée.
        for k in 0..<side { for j in 0..<side { for i in 0..<side where
            i == 0 || j == 0 || k == 0 || i == n || j == n || k == n {
            density[(k * side + j) * side + i] = 0
        } } }

        // 2. Surface.
        var mesh = IsoSurface.extract(values: density, cells: n, origin: origin, step: step,
                                      threshold: settings.threshold)
        mesh = mesh.keepingLargeComponents(minimumShare: settings.minimumComponentShare)
        guard !mesh.triangles.isEmpty else {
            throw GeometryError.invalidSettings("le réseau n'a trouvé aucun volume dans la photo")
        }

        // 3. Couleur au centre de chaque triangle.
        var colors: [RGB] = []
        colors.reserveCapacity(mesh.triangles.count)
        var t = 0
        while t < mesh.triangles.count {
            let count = min(settings.batchSize, mesh.triangles.count - t)
            var points: [Vec3] = []
            points.reserveCapacity(count)
            for q in t..<(t + count) {
                let tri = mesh.triangles[q]
                let c = (mesh.vertices[tri.a] + mesh.vertices[tri.b] + mesh.vertices[tri.c]) / 3
                points.append(c)
            }
            let out = try query(points)
            guard out.count >= count * 4 else { throw GeometryError.invalidSettings("réponse du décodeur incomplète") }
            for q in 0..<count {
                func channel(_ v: Float) -> Double {
                    let x = Double(v)
                    return (x < 0 || x > 1) ? 1 / (1 + Foundation.exp(-x)) : x
                }
                colors.append(RGB(channel(out[q * 4 + 1]), channel(out[q * 4 + 2]), channel(out[q * 4 + 3])))
            }
            t += count
            progress?(0.8 + 0.2 * Double(t) / Double(mesh.triangles.count))
        }
        return PaintedMesh(mesh: mesh, triangleColors: colors)
    }
}

/// Extraction d'une surface fermée dans une grille de valeurs (tétraèdres marchants).
public enum IsoSurface {
    /// `values` contient `(cells + 1)³` valeurs, x le plus rapide puis y puis z.
    /// L'intérieur est là où la valeur dépasse `threshold`. Les normales sont
    /// tournées vers l'extérieur et les sommets partagés : la surface est étanche
    /// tant que le bord de la grille est vide.
    public static func extract(values: [Float], cells n: Int, origin: Vec3, step: Double,
                               threshold: Float) -> Mesh {
        let side = n + 1
        precondition(values.count == side * side * side, "grille de taille inattendue")
        func index(_ i: Int, _ j: Int, _ k: Int) -> Int { (k * side + j) * side + i }
        func position(_ idx: Int) -> Vec3 {
            let i = idx % side, j = (idx / side) % side, k = idx / (side * side)
            return origin + Vec3(Double(i), Double(j), Double(k)) * step
        }

        var vertices: [Vec3] = []
        var triangles: [Triangle] = []
        var edgeVertex: [Int: Int] = [:]
        func vertex(_ a: Int, _ b: Int) -> Int {
            let lo = min(a, b), hi = max(a, b)
            let key = lo &* (side * side * side) &+ hi
            if let v = edgeVertex[key] { return v }
            let va = values[a], vb = values[b]
            var t = Double((threshold - va) / (vb - va))
            if !t.isFinite { t = 0.5 }
            t = min(max(t, 0), 1)
            let p = position(a) + (position(b) - position(a)) * t
            vertices.append(p)
            edgeVertex[key] = vertices.count - 1
            return vertices.count - 1
        }
        // Le sens est choisi sur les milieux des arêtes (jamais dégénérés),
        // pas sur les sommets interpolés qui peuvent se confondre.
        func mid(_ e: (Int, Int)) -> Vec3 { (position(e.0) + position(e.1)) / 2 }
        func add(_ edges: [(Int, Int)], outward: Vec3) {
            let n = (mid(edges[1]) - mid(edges[0])).cross(mid(edges[2]) - mid(edges[0]))
            let ids = edges.map { vertex($0.0, $0.1) }
            if n.dot(outward) >= 0 {
                triangles.append(Triangle(ids[0], ids[1], ids[2]))
                if ids.count == 4 { triangles.append(Triangle(ids[0], ids[2], ids[3])) }
            } else {
                triangles.append(Triangle(ids[0], ids[2], ids[1]))
                if ids.count == 4 { triangles.append(Triangle(ids[0], ids[3], ids[2])) }
            }
        }

        // Six tétraèdres autour de la diagonale 0–6 : découpage identique dans
        // chaque cube, donc les faces partagées sont coupées pareil.
        let corner: [(Int, Int, Int)] = [(0,0,0),(1,0,0),(1,1,0),(0,1,0),(0,0,1),(1,0,1),(1,1,1),(0,1,1)]
        let tets: [[Int]] = [[0,5,1,6],[0,1,2,6],[0,2,3,6],[0,3,7,6],[0,7,4,6],[0,4,5,6]]
        var c = [Int](repeating: 0, count: 8)
        for k in 0..<n { for j in 0..<n { for i in 0..<n {
            var inside = 0
            for q in 0..<8 {
                c[q] = index(i + corner[q].0, j + corner[q].1, k + corner[q].2)
                if values[c[q]] > threshold { inside += 1 }
            }
            if inside == 0 || inside == 8 { continue }
            for tet in tets {
                let g = tet.map { c[$0] }
                let ins = g.filter { values[$0] > threshold }
                let outs = g.filter { values[$0] <= threshold }
                if ins.isEmpty || outs.isEmpty { continue }
                let ci = ins.reduce(Vec3(0, 0, 0)) { $0 + position($1) } / Double(ins.count)
                let co = outs.reduce(Vec3(0, 0, 0)) { $0 + position($1) } / Double(outs.count)
                let outward = co - ci
                switch ins.count {
                case 1:
                    add([(ins[0], outs[0]), (ins[0], outs[1]), (ins[0], outs[2])], outward: outward)
                case 3:
                    add([(outs[0], ins[0]), (outs[0], ins[1]), (outs[0], ins[2])], outward: outward)
                default:
                    // Quadrilatère : a0-b0, a0-b1, a1-b1, a1-b0.
                    add([(ins[0], outs[0]), (ins[0], outs[1]), (ins[1], outs[1]), (ins[1], outs[0])], outward: outward)
                }
            }
        } } }
        return Mesh(vertices: vertices, triangles: triangles)
    }
}

extension Mesh {
    /// Retire les morceaux détachés dont la surface est inférieure à
    /// `minimumShare` de la surface totale (poussières du réseau).
    public func keepingLargeComponents(minimumShare: Double) -> Mesh {
        guard !triangles.isEmpty else { return self }
        var parent = Array(0..<vertices.count)
        func find(_ x: Int) -> Int {
            var x = x
            while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }
            return x
        }
        func union(_ a: Int, _ b: Int) { let ra = find(a), rb = find(b); if ra != rb { parent[ra] = rb } }
        for t in triangles { union(t.a, t.b); union(t.b, t.c) }
        var area: [Int: Double] = [:]
        var total = 0.0
        for t in triangles {
            let a = (vertices[t.b] - vertices[t.a]).cross(vertices[t.c] - vertices[t.a]).length / 2
            area[find(t.a), default: 0] += a
            total += a
        }
        let kept = triangles.filter { (area[find($0.a)] ?? 0) >= total * minimumShare }
        // Renumérote les sommets utilisés.
        var map = [Int](repeating: -1, count: vertices.count)
        var newVertices: [Vec3] = []
        var newTriangles: [Triangle] = []
        newTriangles.reserveCapacity(kept.count)
        for t in kept {
            var ids = [t.a, t.b, t.c]
            for q in 0..<3 {
                if map[ids[q]] < 0 { map[ids[q]] = newVertices.count; newVertices.append(vertices[ids[q]]) }
                ids[q] = map[ids[q]]
            }
            newTriangles.append(Triangle(ids[0], ids[1], ids[2]))
        }
        return Mesh(vertices: newVertices, triangles: newTriangles)
    }
}
