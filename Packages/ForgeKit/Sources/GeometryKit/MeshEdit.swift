import Foundation

// MARK: - Modifier une pièce scannée (F-62)
//
// Sur une pièce fermée seulement (scan de Copier, fichier 3D) : couper à une hauteur, épaissir,
// creuser (trou, poche : les formes « creuses » de la création libre), faire un bloc de calage à sa forme.

public enum MeshEditError: Error, LocalizedError, Equatable {
    case notClosed
    case tooDetailed
    case nothingLeft

    public var errorDescription: String? {
        switch self {
        case .notClosed: "Ce n'est pas une pièce fermée (un relevé de bord, par exemple) : on ne peut pas la couper ni la creuser. Scanne-la en entier avec Copier, ou importe un fichier 3D."
        case .tooDetailed: "Ce scan est trop détaillé pour être creusé sur l'iPhone. Coupe-le d'abord, ou simplifie le fichier."
        case .nothingLeft: "À cette hauteur, il ne reste rien de la pièce."
        }
    }
}

public enum MeshEdit {
    /// Au-delà, le creusement d'un scan prend trop de temps sur l'iPhone.
    public static let maxCarvedTriangles = 80_000

    /// Une pièce fermée : chaque arête est partagée par exactement deux triangles (après soudure).
    public static func isClosed(_ mesh: Mesh) -> Bool { mesh.welded().isWatertight }

    /// Coupe la pièce par le plan horizontal z = `height` et referme la coupe.
    /// `keepBelow` garde le bas (sinon le haut).
    public static func cut(_ input: Mesh, at height: Double, keepBelow: Bool = true) throws -> Mesh {
        let mesh = input.welded()
        guard mesh.isWatertight else { throw MeshEditError.notClosed }
        if !keepBelow {
            // Le haut : on retourne la pièce, on garde le bas, on la remet à l'endroit.
            let flipped = Mesh(vertices: mesh.vertices.map { Vec3($0.x, $0.y, -$0.z) }, triangles: mesh.triangles.map(\.flipped))
            let kept = try cut(flipped, at: -height, keepBelow: true)
            return Mesh(vertices: kept.vertices.map { Vec3($0.x, $0.y, -$0.z) }, triangles: kept.triangles.map(\.flipped))
        }
        // Aucun sommet exactement sur le plan : on décale la coupe d'un rien.
        var c = height
        while mesh.vertices.contains(where: { abs($0.z - c) < 1e-6 }) { c += 1.3e-5 }

        var out = Mesh(vertices: mesh.vertices, triangles: [])
        var cutVertex: [Int64: Int] = [:]
        func split(_ u: Int, _ v: Int) -> Int {
            let key = Int64(min(u, v)) << 32 | Int64(max(u, v))
            if let k = cutVertex[key] { return k }
            let a = mesh.vertices[u], b = mesh.vertices[v]
            let t = (c - a.z) / (b.z - a.z)
            out.vertices.append(Vec3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, c))
            cutVertex[key] = out.vertices.count - 1
            return out.vertices.count - 1
        }
        for tri in mesh.triangles {
            let ids = [tri.a, tri.b, tri.c]
            let below = ids.map { mesh.vertices[$0].z < c }
            let n = below.filter { $0 }.count
            if n == 3 { out.triangles.append(tri); continue }
            if n == 0 { continue }
            // Polygone gardé, dans l'ordre du triangle.
            var poly: [Int] = []
            for k in 0..<3 {
                let u = ids[k], v = ids[(k + 1) % 3]
                if below[k] { poly.append(u) }
                if below[k] != below[(k + 1) % 3] { poly.append(split(u, v)) }
            }
            for k in 1..<(poly.count - 1) { out.triangles.append(Triangle(poly[0], poly[k], poly[k + 1])) }
        }
        guard !out.triangles.isEmpty else { throw MeshEditError.nothingLeft }

        // Refermer : chaque boucle de la coupe devient un contour ; les boucles contenues sont des trous.
        let loops = out.boundaryLoops().map { loop in Contour(loop.map { Vec2(out.vertices[$0].x, out.vertices[$0].y) }) }
            .filter { $0.area > 1e-6 }
        let depth = loops.indices.map { i in
            loops.indices.filter { j in j != i && loops[j].contains(loops[i].points[0]) }.count
        }
        for i in loops.indices where depth[i] % 2 == 0 {
            let holes = loops.indices.filter { j in
                depth[j] == depth[i] + 1 && loops[i].contains(loops[j].points[0])
            }.map { loops[$0] }
            let slab = extrude(loops[i], holes: holes, from: c - 1, to: c)
            for t in slab.triangles {
                let p = [slab.vertices[t.a], slab.vertices[t.b], slab.vertices[t.c]]
                guard p.allSatisfy({ abs($0.z - c) < 1e-9 }) else { continue }
                let base = out.vertices.count
                out.vertices += p
                out.triangles.append(Triangle(base, base + 1, base + 2))
            }
        }
        return compacted(out.welded(tolerance: 1e-5))
    }

    /// Retire les sommets qu'aucun triangle n'utilise (le haut coupé), pour que les dimensions soient justes.
    static func compacted(_ mesh: Mesh) -> Mesh {
        var map = [Int](repeating: -1, count: mesh.vertices.count)
        var out = Mesh()
        for t in mesh.triangles {
            for v in [t.a, t.b, t.c] where map[v] < 0 {
                map[v] = out.vertices.count
                out.vertices.append(mesh.vertices[v])
            }
            out.triangles.append(Triangle(map[t.a], map[t.b], map[t.c]))
        }
        return out
    }

    /// Épaissit (ou amincit, si `distance` est négatif) la pièce : chaque sommet avance le long de la normale.
    /// Pour quelques dixièmes à 2 mm : au-delà, les creux étroits se referment mal.
    public static func thicken(_ input: Mesh, by distance: Double) throws -> Mesh {
        let mesh = input.welded()
        guard mesh.isWatertight else { throw MeshEditError.notClosed }
        var normals = Array(repeating: Vec3(0, 0, 0), count: mesh.vertices.count)
        for t in mesh.triangles {
            let a = mesh.vertices[t.a], b = mesh.vertices[t.b], c = mesh.vertices[t.c]
            let n = (b - a).cross(c - a) // longueur = 2 × aire : pondération par l'aire
            normals[t.a] += n; normals[t.b] += n; normals[t.c] += n
        }
        let sign: Double = mesh.signedVolume < 0 ? -1 : 1
        return Mesh(vertices: mesh.vertices.indices.map { i in
            let n = normals[i]
            return n.length > 1e-12 ? mesh.vertices[i] + n.normalized * (distance * sign) : mesh.vertices[i]
        }, triangles: mesh.triangles)
    }

    /// Creuse la pièce avec les formes « creuses » d'une pièce libre (trou, poche, fente posés dessus).
    public static func carve(_ input: Mesh, with part: FreePart) throws -> Mesh {
        let touching = try part.cutTools().filter { CSG.overlaps(input, $0) }
        guard !touching.isEmpty else { return input }
        let mesh = input.welded()
        guard mesh.isWatertight else { throw MeshEditError.notClosed }
        guard mesh.triangles.count <= maxCarvedTriangles else { throw MeshEditError.tooDetailed }
        return CSG.subtract(mesh, all: touching)
    }

    /// Bloc de calage à la forme de la pièce (« son négatif ») : la pièce s'y enfonce jusqu'à `depthRatio`
    /// de sa hauteur, avec `clearance` de jeu tout autour et `margin` de matière autour.
    public static func cradle(for input: Mesh, clearance: Double = 0.3, margin: Double = 4, depthRatio: Double = 0.5) throws -> Mesh {
        let mesh = input.welded()
        guard mesh.isWatertight else { throw MeshEditError.notClosed }
        guard mesh.triangles.count <= maxCarvedTriangles else { throw MeshEditError.tooDetailed }
        guard let b = mesh.bounds else { throw MeshEditError.nothingLeft }
        let cavity = try thicken(mesh, by: clearance).translated(by: Vec3(0, 0, margin))
        let height = margin + (b.max.z - b.min.z) * min(max(depthRatio, 0.1), 0.95)
        let w = b.max.x - b.min.x + 2 * (margin + clearance), l = b.max.y - b.min.y + 2 * (margin + clearance)
        let block = extrude(Contour.roundedRectangle(width: w, height: l, cornerRadius: min(3, min(w, l) / 4))
            .translated(by: Vec2((b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2)), from: b.min.z, to: b.min.z + height)
        return CSG.subtract(block, cavity)
    }
}

extension FreePart {
    /// Les formes qui creusent, construites en coordonnées de la pièce (sans les formes ajoutées).
    public func cutTools() throws -> [Mesh] {
        try elements.enumerated().filter { $0.element.isCut }.map { i, e in
            try Self.checkSizes(e, label: "Forme \(i + 1) (\(e.shape.displayName.lowercased()))")
            return try Self.build(e, label: "Forme \(i + 1)")
        }
    }

    /// Seulement des formes qui creusent : à appliquer sur une pièce de départ.
    public var isOnlyCuts: Bool { !elements.isEmpty && elements.allSatisfy(\.isCut) }
}
