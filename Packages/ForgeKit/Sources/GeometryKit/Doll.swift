import Foundation

/// Réglages de la poupée articulée.
public struct DollSettings: Sendable, Equatable {
    /// Hauteur de la poupée debout (mm).
    public var height: Double = 200
    /// Jeu entre une cheville et son logement (mm).
    public var clearance: Double = 0.25
    /// Écart laissé entre deux morceaux voisins (mm), pour qu'ils tournent sans frotter.
    public var gap: Double = 0.6
    /// Lissage des cheveux : 0 = aucun, 1 = fort. Les mèches fines disparaissent dans la masse.
    public var hairSmoothing: Double = 0.7

    public init() {}
}

/// Un morceau de poupée, prêt à imprimer.
public struct DollPiece: Sendable {
    public var name: String
    public var part: PaintedMesh
}

/// Poupée articulée fabriquée à partir du scan d'une personne debout.
///
/// Le corps est partagé selon le squelette automatique (cou, épaules, coudes,
/// hanches, genoux). Chaque coupe est plane, refermée par un couvercle percé
/// d'un logement ; une cheville imprimée à part relie les deux morceaux et
/// permet au membre de pivoter. Les cheveux restent une coque pleine, lissée.
public enum DollBuilder {
    /// Une articulation : où l'on coupe, dans quel sens, et quels morceaux elle relie.
    struct Cut {
        var name: String
        var joint: String           // os au niveau duquel on coupe
        var toward: String          // os vers lequel pointe l'axe du membre
        var parent: String
        var child: String
    }

    static let groups: [String: String] = [
        "hips": "torse", "spine": "torse", "chest": "torse", "shoulder_l": "torse", "shoulder_r": "torse",
        "neck": "tête", "head": "tête", "head_end": "tête",
        "upper_arm_l": "bras gauche", "upper_arm_r": "bras droit",
        "forearm_l": "avant-bras gauche", "forearm_r": "avant-bras droit",
        "hand_l": "avant-bras gauche", "hand_r": "avant-bras droit",
        "hand_end_l": "avant-bras gauche", "hand_end_r": "avant-bras droit",
        "thigh_l": "cuisse gauche", "thigh_r": "cuisse droite",
        "shin_l": "jambe gauche", "shin_r": "jambe droite",
        "foot_l": "jambe gauche", "foot_r": "jambe droite",
        "foot_end_l": "jambe gauche", "foot_end_r": "jambe droite",
    ]

    static let cuts: [Cut] = [
        Cut(name: "cou", joint: "neck", toward: "head", parent: "torse", child: "tête"),
        Cut(name: "épaule gauche", joint: "upper_arm_l", toward: "forearm_l", parent: "torse", child: "bras gauche"),
        Cut(name: "épaule droite", joint: "upper_arm_r", toward: "forearm_r", parent: "torse", child: "bras droit"),
        Cut(name: "coude gauche", joint: "forearm_l", toward: "hand_l", parent: "bras gauche", child: "avant-bras gauche"),
        Cut(name: "coude droit", joint: "forearm_r", toward: "hand_r", parent: "bras droit", child: "avant-bras droit"),
        Cut(name: "hanche gauche", joint: "thigh_l", toward: "shin_l", parent: "torse", child: "cuisse gauche"),
        Cut(name: "hanche droite", joint: "thigh_r", toward: "shin_r", parent: "torse", child: "cuisse droite"),
        Cut(name: "genou gauche", joint: "shin_l", toward: "foot_l", parent: "cuisse gauche", child: "jambe gauche"),
        Cut(name: "genou droit", joint: "shin_r", toward: "foot_r", parent: "cuisse droite", child: "jambe droite"),
    ]

    public static func build(from scan: PaintedMesh, settings: DollSettings = DollSettings()) throws -> [DollPiece] {
        // 1. À la bonne taille, sommets partagés, sans les poussières (mèches détachées…).
        var painted = scan.welded(tolerance: 0.05).keepingLargest()
        let h0 = painted.mesh.size.z
        guard h0 > 0 else { throw GeometryError.invalidSettings("scan vide") }
        let scale = settings.height / h0
        painted = painted.mapped { $0.scaled(by: scale).placedOnBed() }
        let mesh = painted.mesh
        guard let skeleton = AutoRig.humanoid(mesh) else { throw GeometryError.invalidSettings("squelette introuvable") }
        let joints = Dictionary(uniqueKeysWithValues: skeleton.joints.map { ($0.name, $0) })

        // 2. Chaque triangle va au morceau de l'os le plus proche…
        let weights = skeleton.skinWeights(for: mesh)
        var vertexGroup = weights.map { w -> String in group(of: skeleton.joints[w.joints[0]].name) }
        func centroid(_ t: Triangle) -> Vec3 { (mesh.vertices[t.a] + mesh.vertices[t.b] + mesh.vertices[t.c]) / 3 }

        // … puis on redresse la frontière sur le plan de chaque coupe.
        struct Plane3 { var point: Vec3; var axis: Vec3; var radius: Double }
        var planes: [String: Plane3] = [:]
        for cut in cuts {
            guard let j = joints[cut.joint], let t = joints[cut.toward] else { continue }
            let axis = (t.position - j.position).normalized
            // Rayon du membre : sommets du morceau enfant proches du plan.
            let near = mesh.vertices.indices.filter {
                vertexGroup[$0] == cut.child && abs((mesh.vertices[$0] - j.position).dot(axis)) < settings.height * 0.03
            }
            let r = near.map { Skeleton.distance(mesh.vertices[$0], j.position - axis * 1e3, j.position + axis * 1e3) }.max()
                ?? settings.height * 0.05
            planes[cut.name] = Plane3(point: j.position, axis: axis, radius: max(r, settings.height * 0.02))
        }
        var triangleGroup = mesh.triangles.map { t -> String in
            let g = [vertexGroup[t.a], vertexGroup[t.b], vertexGroup[t.c]]
            return g[1] == g[2] ? g[1] : g[0]
        }
        // Plusieurs passes : du plus proche du torse vers les extrémités.
        for cut in cuts {
            guard let plane = planes[cut.name] else { continue }
            let downstream = Set(descendants(of: cut.child))
            for (i, t) in mesh.triangles.enumerated() {
                let c = centroid(t)
                let side = (c - plane.point).dot(plane.axis)
                let lateral = Skeleton.distance(c, plane.point - plane.axis * 1e4, plane.point + plane.axis * 1e4)
                let inTube = lateral < plane.radius * 1.35
                if downstream.contains(triangleGroup[i]) || triangleGroup[i] == cut.child {
                    if side < 0, inTube || triangleGroup[i] == cut.child { triangleGroup[i] = cut.parent }
                } else if triangleGroup[i] == cut.parent, side > 0, inTube,
                          (c - plane.point).length < plane.radius * 3 {
                    triangleGroup[i] = cut.child
                }
            }
        }
        vertexGroup.removeAll()

        // 3. Morceaux refermés, percés, cheveux lissés.
        var pieces: [String: PaintedMesh] = [:]
        let names = Array(Set(groups.values)).sorted()
        for name in names {
            let ids = triangleGroup.indices.filter { triangleGroup[$0] == name }
            guard !ids.isEmpty else { continue }
            pieces[name] = extract(painted, triangles: ids)
        }
        var out: [DollPiece] = []
        var pinLengths: [(String, Double, Double)] = []
        for cut in cuts {
            guard let plane = planes[cut.name], var parent = pieces[cut.parent], var child = pieces[cut.child] else { continue }
            let half = settings.gap / 2
            let hole = holeSize(parent: parent.mesh, child: child.mesh, plane: plane.point, axis: plane.axis,
                                radius: plane.radius, height: settings.height)
            parent = cap(parent, at: plane.point - plane.axis * half, outward: plane.axis, center: plane.point,
                         radius: plane.radius, hole: hole)
            child = cap(child, at: plane.point + plane.axis * half, outward: -plane.axis, center: plane.point,
                        radius: plane.radius, hole: hole)
            pieces[cut.parent] = parent
            pieces[cut.child] = child
            pinLengths.append((cut.name, hole.diameter - 2 * settings.clearance, 2 * hole.depth + settings.gap - 0.6))
        }
        // Trous restants du scan : refermés en éventail.
        for (name, piece) in pieces { pieces[name] = closeRemaining(piece) }
        if var head = pieces["tête"], settings.hairSmoothing > 0, let neck = joints["neck"], let top = joints["head_end"] {
            head = smoothHair(head, from: neck.position.z + 0.45 * (top.position.z - neck.position.z),
                              to: top.position.z, strength: settings.hairSmoothing)
            pieces["tête"] = head
        }
        for name in names { if let p = pieces[name] { out.append(DollPiece(name: name, part: p)) } }
        for (name, d, length) in pinLengths where d > 0.8 && length > 1 {
            let pin = cylinder(base: Vec3(0, 0, 0), axis: Vec3(0, 0, 1), diameter: d, length: length, segments: 32)
            out.append(DollPiece(name: "cheville " + name, part: PaintedMesh(mesh: pin, color: RGB(0.9, 0.9, 0.9))))
        }
        return out
    }

    /// Morceau auquel appartient un os (doigts → avant-bras, visage → tête).
    static func group(of joint: String) -> String {
        if let g = groups[joint] { return g }
        if ["thumb", "index", "middle", "ring", "pinky"].contains(where: { joint.hasPrefix($0) }) {
            return joint.hasSuffix("_l") ? "avant-bras gauche" : "avant-bras droit"
        }
        if joint.hasPrefix("jaw") || joint.hasPrefix("eye") { return "tête" }
        return "torse"
    }

    static func descendants(of group: String) -> [String] {
        var out: [String] = []
        var frontier = [group]
        while let g = frontier.popLast() {
            for c in cuts where c.parent == g { out.append(c.child); frontier.append(c.child) }
        }
        return out
    }

    /// Sous-maillage fait des triangles choisis, sommets renumérotés.
    static func extract(_ painted: PaintedMesh, triangles ids: [Int]) -> PaintedMesh {
        var map: [Int: Int] = [:]
        var vertices: [Vec3] = []
        var triangles: [Triangle] = []
        var colors: [RGB] = []
        for i in ids {
            let t = painted.mesh.triangles[i]
            var v = [t.a, t.b, t.c]
            for k in 0..<3 {
                if let m = map[v[k]] { v[k] = m } else {
                    map[v[k]] = vertices.count
                    vertices.append(painted.mesh.vertices[v[k]])
                    v[k] = vertices.count - 1
                }
            }
            triangles.append(Triangle(v[0], v[1], v[2]))
            colors.append(painted.triangleColors[i])
        }
        // Un morceau découpé peut garder des miettes : on ne garde que le gros.
        let mesh = Mesh(vertices: vertices, triangles: triangles)
        return PaintedMesh(mesh: mesh, triangleColors: colors).keepingLargest()
    }

    struct Hole { var diameter: Double; var depth: Double }

    /// Logement assez petit pour laisser une paroi solide des deux côtés.
    static func holeSize(parent: Mesh, child: Mesh, plane: Vec3, axis: Vec3, radius: Double, height: Double) -> Hole {
        func inner(_ m: Mesh) -> Double {
            let loops = m.boundaryLoops().filter { loop in
                let c = loop.reduce(Vec3(0, 0, 0)) { $0 + m.vertices[$1] } / Double(loop.count)
                return (c - plane).length < radius * 2
            }
            let d = loops.flatMap { $0 }.map { i -> Double in
                let p = m.vertices[i] - plane
                return (p - axis * p.dot(axis)).length
            }
            return d.min() ?? radius
        }
        let r = min(inner(parent), inner(child))
        let diameter = min(max(r * 0.9, 2), height * 0.04)
        let depth = min(max(r * 2, 3), height * 0.05)
        return Hole(diameter: diameter, depth: depth)
    }

    /// Referme la coupe par un couvercle plan percé d'un logement cylindrique.
    static func cap(_ piece: PaintedMesh, at point: Vec3, outward n: Vec3, center: Vec3, radius: Double,
                    hole: Hole) -> PaintedMesh {
        var mesh = piece.mesh
        var colors = piece.triangleColors
        let loops = mesh.boundaryLoops().filter { loop in
            let c = loop.reduce(Vec3(0, 0, 0)) { $0 + mesh.vertices[$1] } / Double(loop.count)
            return (c - point).length < radius * 2.2
        }
        guard let loop = loops.max(by: { $0.count < $1.count }) else { return piece }
        // Bord ramené sur le plan de coupe.
        for i in loop {
            let d = (mesh.vertices[i] - point).dot(n)
            mesh.vertices[i] = mesh.vertices[i] - n * d
        }
        let c = center - n * (center - point).dot(n)
        let u = (abs(n.z) < 0.9 ? Vec3(0, 0, 1) : Vec3(1, 0, 0)).cross(n).normalized
        let v = n.cross(u)
        func angle(_ p: Vec3) -> Double { let q = p - c; return atan2(q.dot(v), q.dot(u)) }
        // Sens de parcours du bord autour du centre.
        var turn = 0.0
        for k in 0..<loop.count {
            var d = angle(mesh.vertices[loop[(k + 1) % loop.count]]) - angle(mesh.vertices[loop[k]])
            if d > .pi { d -= 2 * .pi } else if d < -.pi { d += 2 * .pi }
            turn += d
        }
        let dir = turn >= 0 ? 1.0 : -1.0
        let capColor = colors.first ?? .gray
        // Le sens des triangles découle du bord (déjà dans le sens du couvercle) :
        // aucune décision géométrique, donc pas de triangle retourné par erreur.
        func add(_ a: Int, _ b: Int, _ c3: Int) {
            mesh.triangles.append(Triangle(a, b, c3))
            colors.append(capColor)
        }
        let r = hole.diameter / 2
        let m = 32
        let theta0 = angle(mesh.vertices[loop[0]])
        let ring = (0..<m).map { k -> Int in
            let a = theta0 + dir * 2 * .pi * Double(k) / Double(m)
            mesh.vertices.append(c + u * (r * cos(a)) + v * (r * sin(a)))
            return mesh.vertices.count - 1
        }
        // Fermeture éclair entre le bord (angles croissants dans le sens `dir`) et le cercle.
        var loopAngles: [Double] = [0]
        for k in 1...loop.count {
            var d = angle(mesh.vertices[loop[k % loop.count]]) - angle(mesh.vertices[loop[k - 1]])
            if d > .pi { d -= 2 * .pi } else if d < -.pi { d += 2 * .pi }
            loopAngles.append(loopAngles[k - 1] + max(d * dir, 0))
        }
        let total = max(loopAngles.last ?? 2 * .pi, 1e-6)
        var i = 0, j = 0
        while i < loop.count || j < m {
            let li = Double(i + 1 <= loop.count ? loopAngles[i + 1] : total) / total
            let cj = Double(j + 1) / Double(m)
            if j >= m || (i < loop.count && li <= cj) {
                add(loop[i], loop[(i + 1) % loop.count], ring[j % m])
                i += 1
            } else {
                add(loop[i % loop.count], ring[(j + 1) % m], ring[j])
                j += 1
            }
        }
        // Puits : paroi tournée vers l'axe, fond tourné vers l'ouverture.
        let bottom = ring.map { idx -> Int in
            mesh.vertices.append(mesh.vertices[idx] - n * hole.depth)
            return mesh.vertices.count - 1
        }
        let bottomCenter = c - n * hole.depth
        for k in 0..<m {
            let a = ring[k], b = ring[(k + 1) % m], a2 = bottom[k], b2 = bottom[(k + 1) % m]
            add(a, b, b2)
            add(a, b2, a2)
        }
        mesh.vertices.append(bottomCenter)
        let bc = mesh.vertices.count - 1
        for k in 0..<m { add(bottom[k], bottom[(k + 1) % m], bc) }
        return PaintedMesh(mesh: mesh, triangleColors: colors)
    }

    /// Referme en éventail les trous qui restent (scan incomplet sous les pieds, etc.).
    static func closeRemaining(_ piece: PaintedMesh) -> PaintedMesh {
        var mesh = piece.mesh
        var colors = piece.triangleColors
        for loop in mesh.boundaryLoops() {
            let c = loop.reduce(Vec3(0, 0, 0)) { $0 + mesh.vertices[$1] } / Double(loop.count)
            mesh.vertices.append(c)
            let ci = mesh.vertices.count - 1
            // La boucle suit le sens attendu par le couvercle (inverse des arêtes du maillage).
            for k in 0..<loop.count {
                mesh.triangles.append(Triangle(loop[k], loop[(k + 1) % loop.count], ci))
                colors.append(colors.first ?? .gray)
            }
        }
        return PaintedMesh(mesh: mesh, triangleColors: colors)
    }

    /// Lissage de Taubin sur le haut de la tête : les mèches fines fondent dans une coque pleine.
    static func smoothHair(_ piece: PaintedMesh, from z0: Double, to z1: Double, strength: Double) -> PaintedMesh {
        var mesh = piece.mesh
        var neighbors = [Set<Int>](repeating: [], count: mesh.vertices.count)
        for t in mesh.triangles {
            neighbors[t.a].formUnion([t.b, t.c]); neighbors[t.b].formUnion([t.a, t.c]); neighbors[t.c].formUnion([t.a, t.b])
        }
        let span = max(z1 - z0, 1e-6)
        let weight = mesh.vertices.map { min(max(($0.z - z0) / span, 0), 1) * strength }
        let iterations = Int((8 * strength).rounded())
        for _ in 0..<iterations {
            for factor in [0.5, -0.53] {
                let current = mesh.vertices
                for i in current.indices where weight[i] > 0 && !neighbors[i].isEmpty {
                    let avg = neighbors[i].reduce(Vec3(0, 0, 0)) { $0 + current[$1] } / Double(neighbors[i].count)
                    mesh.vertices[i] = current[i] + (avg - current[i]) * (factor * weight[i])
                }
            }
        }
        return PaintedMesh(mesh: mesh, triangleColors: piece.triangleColors)
    }
}

extension PaintedMesh {
    /// Garde le plus gros morceau d'un seul tenant (avec ses couleurs).
    func keepingLargest() -> PaintedMesh {
        guard !mesh.triangles.isEmpty else { return self }
        var parent = Array(0..<mesh.vertices.count)
        func find(_ x: Int) -> Int {
            var x = x
            while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }
            return x
        }
        for t in mesh.triangles {
            for (a, b) in [(t.a, t.b), (t.b, t.c)] { let ra = find(a), rb = find(b); if ra != rb { parent[ra] = rb } }
        }
        var count: [Int: Int] = [:]
        for t in mesh.triangles { count[find(t.a), default: 0] += 1 }
        guard let biggest = count.max(by: { $0.value < $1.value })?.key, count.count > 1 else { return self }
        let ids = mesh.triangles.indices.filter { find(mesh.triangles[$0].a) == biggest }
        var map: [Int: Int] = [:]
        var vertices: [Vec3] = []
        var triangles: [Triangle] = []
        for i in ids {
            let t = mesh.triangles[i]
            var v = [t.a, t.b, t.c]
            for k in 0..<3 {
                if let m = map[v[k]] { v[k] = m } else { map[v[k]] = vertices.count; vertices.append(mesh.vertices[v[k]]); v[k] = vertices.count - 1 }
            }
            triangles.append(Triangle(v[0], v[1], v[2]))
        }
        return PaintedMesh(mesh: Mesh(vertices: vertices, triangles: triangles), triangleColors: ids.map { triangleColors[$0] })
    }
}

extension DollBuilder {
    /// Range les morceaux côte à côte sur le plateau (largeur de plateau en mm).
    public static func plate(_ pieces: [DollPiece], bedWidth: Double = 250, spacing: Double = 4) -> PaintedMesh {
        var x = 0.0, y = 0.0, rowDepth = 0.0
        var mesh = Mesh()
        var colors: [RGB] = []
        let sorted = pieces.sorted { $0.part.mesh.size.z > $1.part.mesh.size.z }
        for piece in sorted {
            let m = piece.part.mesh.placedOnBed()
            guard let b = m.bounds else { continue }
            let w = b.max.x - b.min.x, d = b.max.y - b.min.y
            if x > 0, x + w > bedWidth { x = 0; y += rowDepth + spacing; rowDepth = 0 }
            mesh.append(m.translated(by: Vec3(x - b.min.x, y - b.min.y, 0)))
            colors += piece.part.triangleColors
            x += w + spacing
            rowDepth = max(rowDepth, d)
        }
        return PaintedMesh(mesh: mesh, triangleColors: colors)
    }
}
