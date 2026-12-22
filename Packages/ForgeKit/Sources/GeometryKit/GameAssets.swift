import Foundation

// MARK: - Couleurs par sommet et allègement

extension PaintedMesh {
    /// Couleur par sommet : moyenne des triangles voisins, pondérée par leur surface.
    public func vertexColors() -> [RGB] {
        var sum = [Vec3](repeating: Vec3(0, 0, 0), count: mesh.vertices.count)
        var weight = [Double](repeating: 0, count: mesh.vertices.count)
        for (i, t) in mesh.triangles.enumerated() {
            let a = max(mesh.areaNormal(of: t).length, 1e-12)
            let c = triangleColors[i]
            for v in [t.a, t.b, t.c] {
                sum[v] += Vec3(c.r, c.g, c.b) * a
                weight[v] += a
            }
        }
        return sum.indices.map { i in
            weight[i] > 0 ? RGB(sum[i].x / weight[i], sum[i].y / weight[i], sum[i].z / weight[i]) : .gray
        }
    }

    /// Version allégée pour un jeu vidéo ou une animation : les sommets proches
    /// sont regroupés sur une grille jusqu'à tenir dans `targetTriangles`.
    public func simplified(targetTriangles: Int) -> PaintedMesh {
        guard mesh.triangles.count > targetTriangles, let b = mesh.bounds else { return self }
        let extent = max(b.max.x - b.min.x, b.max.y - b.min.y, b.max.z - b.min.z, 1e-9)
        var lo = 4, hi = 1024
        var best = self
        // Recherche du pas de grille le plus fin qui respecte le budget.
        while lo <= hi {
            let mid = (lo + hi) / 2
            let candidate = clustered(cell: extent / Double(mid), origin: b.min)
            if candidate.mesh.triangles.count <= targetTriangles {
                best = candidate
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return best
    }

    func clustered(cell: Double, origin: Vec3) -> PaintedMesh {
        var cellIndex: [SIMDKey: Int] = [:]
        var sums: [Vec3] = []
        var counts: [Double] = []
        var map = [Int](repeating: 0, count: mesh.vertices.count)
        for (i, p) in mesh.vertices.enumerated() {
            let key = SIMDKey(Int(((p.x - origin.x) / cell).rounded(.down)),
                              Int(((p.y - origin.y) / cell).rounded(.down)),
                              Int(((p.z - origin.z) / cell).rounded(.down)))
            if let k = cellIndex[key] {
                map[i] = k
                sums[k] += p
                counts[k] += 1
            } else {
                cellIndex[key] = sums.count
                map[i] = sums.count
                sums.append(p)
                counts.append(1)
            }
        }
        let vertices = sums.indices.map { sums[$0] / counts[$0] }
        var triangles: [Triangle] = []
        var colors: [RGB] = []
        var seen = Set<[Int]>()
        for (i, t) in mesh.triangles.enumerated() {
            let a = map[t.a], b = map[t.b], c = map[t.c]
            guard a != b, b != c, a != c else { continue }
            guard seen.insert([a, b, c].sorted()).inserted else { continue }
            triangles.append(Triangle(a, b, c))
            colors.append(triangleColors[i])
        }
        return PaintedMesh(mesh: Mesh(vertices: vertices, triangles: triangles), triangleColors: colors)
    }
}

extension Mesh {
    /// Normale non normalisée : sa longueur vaut deux fois l'aire du triangle.
    func areaNormal(of t: Triangle) -> Vec3 {
        (vertices[t.b] - vertices[t.a]).cross(vertices[t.c] - vertices[t.a])
    }
}

struct SIMDKey: Hashable {
    let x: Int, y: Int, z: Int
    init(_ x: Int, _ y: Int, _ z: Int) { self.x = x; self.y = y; self.z = z }
}

// MARK: - Squelette pour l'animation

/// Os d'un squelette d'animation, en millimètres dans le repère de la pièce (z vers le haut).
public struct Joint: Sendable, Equatable {
    public var name: String
    public var parent: Int?
    public var position: Vec3

    public init(_ name: String, parent: Int?, at position: Vec3) {
        self.name = name
        self.parent = parent
        self.position = position
    }
}

public struct Skeleton: Sendable, Equatable {
    public var joints: [Joint]
    /// Axe gauche → droite du sujet et direction de son regard (repère de la pièce).
    public var lateral: Vec3
    public var forward: Vec3
    public var body: AutoRig.Body

    public init(joints: [Joint], lateral: Vec3 = Vec3(1, 0, 0), forward: Vec3 = Vec3(0, -1, 0),
                body: AutoRig.Body = .human) {
        self.joints = joints
        self.lateral = lateral
        self.forward = forward
        self.body = body
    }

    public func index(of name: String) -> Int? { joints.firstIndex { $0.name == name } }

    /// Même squelette déplacé (mm).
    public func translated(by t: Vec3) -> Skeleton {
        var s = self
        for i in s.joints.indices { s.joints[i].position += t }
        return s
    }

    /// Influence des os sur chaque sommet (au plus 4 os par sommet, poids de somme 1).
    /// Chaque segment parent → enfant appartient au parent ; les deux plus proches se partagent le sommet.
    public func skinWeights(for mesh: Mesh) -> [(joints: [Int], weights: [Double])] {
        var segments: [(owner: Int, a: Vec3, b: Vec3)] = []
        for (i, j) in joints.enumerated() {
            if let p = j.parent { segments.append((p, joints[p].position, j.position)) }
            else if !joints.contains(where: { $0.parent == i }) { segments.append((i, j.position, j.position)) }
        }
        let scale = max((mesh.bounds.map { ($0.max - $0.min).length } ?? 1), 1e-6)
        return mesh.vertices.map { p in
            var best: [Int: Double] = [:]
            for s in segments {
                let d = Self.distance(p, s.a, s.b) / scale
                best[s.owner] = min(best[s.owner] ?? .infinity, d)
            }
            let nearest = best.sorted { $0.value < $1.value }.prefix(2)
            let raw = nearest.map { 1 / pow($0.value + 0.005, 4) }
            let total = raw.reduce(0, +)
            return (nearest.map(\.key), raw.map { $0 / total })
        }
    }

    static func distance(_ p: Vec3, _ a: Vec3, _ b: Vec3) -> Double {
        let ab = b - a
        let len2 = ab.dot(ab)
        guard len2 > 1e-12 else { return (p - a).length }
        let t = min(max((p - a).dot(ab) / len2, 0), 1)
        return (p - (a + ab * t)).length
    }
}

/// Pose automatique d'un squelette sur un scan debout (z vers le haut).
public enum AutoRig {
    public enum Body: String, CaseIterable, Sendable {
        case human
        case fourLegged
    }

    public static func skeleton(for mesh: Mesh, body: Body) -> Skeleton? {
        switch body {
        case .human: humanoid(mesh)
        case .fourLegged: quadruped(mesh)
        }
    }

    /// Personne debout, bras écartés (pose en T ou en A) ou le long du corps.
    public static func humanoid(_ mesh: Mesh) -> Skeleton? {
        guard let b = mesh.bounds else { return nil }
        let h = b.max.z - b.min.z
        guard h > 0 else { return nil }
        func at(_ f: Double) -> Double { b.min.z + f * h }
        // Axe latéral : le plus large des deux à hauteur des épaules.
        let shoulders = mesh.vertices.filter { abs($0.z - at(0.78)) < 0.08 * h }
        func spread(_ v: [Vec3], _ k: KeyPath<Vec3, Double>) -> Double {
            (v.map { $0[keyPath: k] }.max() ?? 0) - (v.map { $0[keyPath: k] }.min() ?? 0)
        }
        let lateralIsX = spread(shoulders, \.x) >= spread(shoulders, \.y)
        let torso = mesh.vertices.filter { abs($0.z - at(0.6)) < 0.05 * h }
        let cx = torso.isEmpty ? (b.min.x + b.max.x) / 2 : torso.map(\.x).reduce(0, +) / Double(torso.count)
        let cy = torso.isEmpty ? (b.min.y + b.max.y) / 2 : torso.map(\.y).reduce(0, +) / Double(torso.count)
        // Position à partir de (décalage latéral, hauteur relative).
        func p(_ lateral: Double, _ f: Double) -> Vec3 {
            lateralIsX ? Vec3(cx + lateral * h, cy, at(f)) : Vec3(cx, cy + lateral * h, at(f))
        }
        func lateral(_ v: Vec3) -> Double { (lateralIsX ? v.x - cx : v.y - cy) / h }

        var joints: [Joint] = []
        func add(_ name: String, _ parent: Int?, _ pos: Vec3) -> Int {
            joints.append(Joint(name, parent: parent, at: pos)); return joints.count - 1
        }
        let hips = add("hips", nil, p(0, 0.53))
        let spine = add("spine", hips, p(0, 0.63))
        let chest = add("chest", spine, p(0, 0.72))
        let neck = add("neck", chest, p(0, 0.84))
        let head = add("head", neck, p(0, 0.9))
        _ = add("head_end", head, p(0, 1))

        // Regard : les pieds dépassent vers l'avant des chevilles.
        let depth = lateralIsX ? Vec3(0, 1, 0) : Vec3(1, 0, 0)
        let feet = mesh.vertices.filter { $0.z < at(0.04) }
        let shins = mesh.vertices.filter { $0.z > at(0.12) && $0.z < at(0.2) }
        func meanDepth(_ v: [Vec3]) -> Double { v.isEmpty ? 0 : v.map { $0.dot(depth) }.reduce(0, +) / Double(v.count) }
        let forward = depth * (meanDepth(feet) - meanDepth(shins) >= 0 ? 1 : -1)
        let lateralAxis = lateralIsX ? Vec3(1, 0, 0) : Vec3(0, 1, 0)
        let up = Vec3(0, 0, 1)

        // Visage : mâchoire et yeux.
        let headR = 0.05 * h
        let headPos = joints[head].position
        let jaw = add("jaw", head, headPos + forward * (0.2 * headR) - up * (0.35 * headR))
        _ = add("jaw_end", jaw, headPos + forward * (0.9 * headR) - up * (0.75 * headR))
        for side in [1.0, -1.0] {
            _ = add("eye" + (side > 0 ? "_l" : "_r"), head,
                    headPos + forward * (0.75 * headR) + up * (0.25 * headR) + lateralAxis * (0.35 * headR * side))
        }

        // Mains : points les plus écartés entre la taille et les épaules.
        let armZone = mesh.vertices.filter { $0.z > at(0.4) && $0.z < at(0.88) }
        for side in [1.0, -1.0] {
            let suffix = side > 0 ? "_l" : "_r"
            let candidates = armZone.filter { lateral($0) * side > 0.17 }
            let shoulder = add("shoulder" + suffix, chest, p(0.05 * side, 0.8))
            let upper = add("upper_arm" + suffix, shoulder, p(0.11 * side, 0.8))
            let handPos: Vec3
            if let far = candidates.max(by: { lateral($0) * side < lateral($1) * side }), lateral(far) * side > 0.25 {
                handPos = far
            } else {
                handPos = p(0.15 * side, 0.42)            // bras le long du corps
            }
            let upperPos = joints[upper].position
            let forearm = add("forearm" + suffix, upper, upperPos + (handPos - upperPos) * 0.45)
            let wrist = upperPos + (handPos - upperPos) * 0.76
            let hand = add("hand" + suffix, forearm, wrist)
            // Doigts : quatre en éventail vers le bout de la main, le pouce vers l'avant.
            let along = handPos - wrist
            let length = max(along.length, 1e-6)
            let dir = along / length
            var spreadAxis = forward - dir * forward.dot(dir)
            if spreadAxis.length < 1e-3 { spreadAxis = up.cross(dir) }
            spreadAxis = spreadAxis.normalized
            let fingers: [(String, Double)] = [("index", 0.22), ("middle", 0.07), ("ring", -0.08), ("pinky", -0.22)]
            for (name, offset) in fingers {
                let base = wrist + dir * (0.45 * length) + spreadAxis * (offset * length)
                let reach = (name == "middle" ? 1.0 : name == "pinky" ? 0.8 : 0.92) * 0.55 * length
                var parent = hand
                for k in 1...3 {
                    parent = add("\(name)_\(k)" + suffix, parent, base + dir * (reach * Double(k - 1) / 3))
                }
                _ = add("\(name)_end" + suffix, parent, base + dir * reach)
            }
            let thumbDir = (dir + spreadAxis).normalized
            let thumbBase = wrist + dir * (0.15 * length) + spreadAxis * (0.25 * length)
            var parent = hand
            for k in 1...3 { parent = add("thumb_\(k)" + suffix, parent, thumbBase + thumbDir * (0.13 * length * Double(k - 1))) }
            _ = add("thumb_end" + suffix, parent, thumbBase + thumbDir * (0.4 * length))
        }
        for side in [1.0, -1.0] {
            let suffix = side > 0 ? "_l" : "_r"
            let thigh = add("thigh" + suffix, hips, p(0.09 * side, 0.5))
            let shin = add("shin" + suffix, thigh, p(0.09 * side, 0.28))
            let foot = add("foot" + suffix, shin, p(0.09 * side, 0.05))
            _ = add("foot_end" + suffix, foot, p(0.09 * side, 0) + forward * (0.06 * h))
        }
        return Skeleton(joints: joints, lateral: lateralAxis, forward: forward, body: .human)
    }

    /// Animal à quatre pattes debout : corps le long de l'axe horizontal le plus long.
    public static func quadruped(_ mesh: Mesh) -> Skeleton? {
        guard let b = mesh.bounds else { return nil }
        let h = b.max.z - b.min.z
        guard h > 0 else { return nil }
        let alongX = (b.max.x - b.min.x) >= (b.max.y - b.min.y)
        let c = (b.min + b.max) / 2
        func axial(_ v: Vec3) -> Double { alongX ? v.x - c.x : v.y - c.y }
        func side(_ v: Vec3) -> Double { alongX ? v.y - c.y : v.x - c.x }
        let length = alongX ? b.max.x - b.min.x : b.max.y - b.min.y
        func p(_ a: Double, _ s: Double, _ z: Double) -> Vec3 {
            alongX ? Vec3(c.x + a, c.y + s, z) : Vec3(c.x + s, c.y + a, z)
        }
        // Tête : l'extrémité dont le haut est le plus haut.
        func topAt(_ sign: Double) -> Double {
            let end = mesh.vertices.filter { axial($0) * sign > 0.35 * length }
            return end.map(\.z).max() ?? b.min.z
        }
        let dir = topAt(1) >= topAt(-1) ? 1.0 : -1.0
        let spineZ = b.min.z + 0.68 * h

        var joints: [Joint] = []
        func add(_ name: String, _ parent: Int?, _ pos: Vec3) -> Int {
            joints.append(Joint(name, parent: parent, at: pos)); return joints.count - 1
        }
        let hips = add("hips", nil, p(-0.28 * length * dir, 0, spineZ))
        let spine = add("spine", hips, p(0, 0, spineZ))
        let chest = add("chest", spine, p(0.25 * length * dir, 0, spineZ))
        let headEnd = mesh.vertices.max { axial($0) * dir < axial($1) * dir } ?? p(0.5 * length * dir, 0, b.max.z)
        let neck = add("neck", chest, p(0.33 * length * dir, 0, spineZ + 0.12 * h))
        let head = add("head", neck, p(0.4 * length * dir, 0, max(spineZ + 0.2 * h, headEnd.z - 0.05 * h)))
        _ = add("head_end", head, Vec3(headEnd.x, headEnd.y, joints[head].position.z))
        let tailEnd = mesh.vertices.max { axial($0) * -dir < axial($1) * -dir } ?? p(-0.5 * length * dir, 0, spineZ)
        let tail = add("tail", hips, p(-0.4 * length * dir, 0, spineZ))
        _ = add("tail_end", tail, tailEnd)

        // Pattes : groupes de points près du sol, par quart (avant/arrière, gauche/droite).
        let low = mesh.vertices.filter { $0.z < b.min.z + 0.25 * h }
        for (front, parent) in [(1.0, chest), (-1.0, hips)] {
            for s in [1.0, -1.0] {
                let group = low.filter { axial($0) * dir * front > 0 && side($0) * s > 0 }
                let foot: Vec3
                if group.isEmpty {
                    foot = p(0.28 * length * dir * front, 0.15 * h * s, b.min.z)
                } else {
                    let m = group.reduce(Vec3(0, 0, 0), +) / Double(group.count)
                    foot = Vec3(m.x, m.y, b.min.z)
                }
                let name = (front > 0 ? "front" : "back") + (s > 0 ? "_l" : "_r")
                let top = add("leg_" + name, parent, Vec3(foot.x, foot.y, spineZ - 0.05 * h))
                let knee = add("knee_" + name, top, Vec3(foot.x, foot.y, b.min.z + 0.4 * h))
                let paw = add("paw_" + name, knee, Vec3(foot.x, foot.y, b.min.z + 0.06 * h))
                _ = add("paw_end_" + name, paw, foot)
            }
        }
        let jaw = add("jaw", head, joints[head].position - Vec3(0, 0, 0.08 * h))
        _ = add("jaw_end", jaw, Vec3(headEnd.x, headEnd.y, joints[jaw].position.z))
        let forwardAxis = (alongX ? Vec3(1, 0, 0) : Vec3(0, 1, 0)) * dir
        let lateralAxis = alongX ? Vec3(0, 1, 0) : Vec3(1, 0, 0)
        return Skeleton(joints: joints, lateral: lateralAxis, forward: forwardAxis, body: .fourLegged)
    }
}

// MARK: - Export glTF binaire (.glb) pour les jeux et l'animation

/// Un élément d'une scène .glb : un décor, un personnage…
public struct SceneItem: Sendable {
    public var name: String
    public var mesh: Mesh
    public var vertexColors: [RGB]?
    public var skeleton: Skeleton?
    public var clips: [AnimationClip]

    public init(name: String, mesh: Mesh, vertexColors: [RGB]? = nil, skeleton: Skeleton? = nil,
                clips: [AnimationClip] = []) {
        self.name = name
        self.mesh = mesh
        self.vertexColors = vertexColors
        self.skeleton = skeleton
        self.clips = clips
    }

    /// Personnage prêt à animer : squelette posé automatiquement et animations de base.
    public static func character(name: String, painted: PaintedMesh, body: AutoRig.Body) -> SceneItem {
        let rig = AutoRig.skeleton(for: painted.mesh, body: body)
        return SceneItem(name: name, mesh: painted.mesh, vertexColors: painted.vertexColors(), skeleton: rig,
                         clips: rig.map { AnimationLibrary.clips(for: $0) } ?? [])
    }

    /// Même élément déplacé (mm, repère de la pièce).
    public func translated(by t: Vec3) -> SceneItem {
        var item = self
        item.mesh = mesh.translated(by: t)
        item.skeleton = skeleton?.translated(by: t)
        return item
    }
}

extension MeshExporter {
    /// Fichier .glb lu par Blender, Unity, Unreal, Godot, Reality Composer, Mixamo.
    /// Unités converties en mètres, axe vertical y. Couleurs par sommet facultatives,
    /// squelette facultatif (os et poids calculés automatiquement).
    public static func glb(_ mesh: Mesh, vertexColors: [RGB]? = nil, skeleton: Skeleton? = nil,
                           clips: [AnimationClip] = [], name: String = "Forge") -> Data {
        glbScene([SceneItem(name: name, mesh: mesh, vertexColors: vertexColors, skeleton: skeleton, clips: clips)])
    }

    /// Scène complète : plusieurs éléments, chacun avec son squelette et ses animations.
    /// Les animations portant le même nom sont réunies (tous les personnages marchent ensemble).
    public static func glbScene(_ items: [SceneItem]) -> Data {
        func gl(_ v: Vec3) -> [Float] { [Float(v.x / 1000), Float(v.z / 1000), Float(-v.y / 1000)] }
        func glQuat(_ q: Quat) -> [Float] { [Float(q.x), Float(q.z), Float(-q.y), Float(q.w)] }

        var bin = Data()
        var views: [[String: Any]] = []
        var accessors: [[String: Any]] = []
        func addView(_ data: Data, target: Int?) -> Int {
            while bin.count % 4 != 0 { bin.append(0) }
            var view: [String: Any] = ["buffer": 0, "byteOffset": bin.count, "byteLength": data.count]
            if let target { view["target"] = target }
            bin.append(data)
            views.append(view)
            return views.count - 1
        }
        func addAccessor(_ data: Data, componentType: Int, count: Int, type: String, target: Int?,
                         minMax: ([Float], [Float])? = nil) -> Int {
            var a: [String: Any] = ["bufferView": addView(data, target: target), "componentType": componentType,
                                    "count": count, "type": type]
            if let minMax { a["min"] = minMax.0; a["max"] = minMax.1 }
            accessors.append(a)
            return accessors.count - 1
        }

        var nodes: [[String: Any]] = []
        var meshes: [[String: Any]] = []
        var skins: [[String: Any]] = []
        var sceneNodes: [Int] = []
        // Nom d'animation → (canaux, échantillonneurs).
        var animations: [(name: String, channels: [[String: Any]], samplers: [[String: Any]])] = []

        for item in items {
            let mesh = item.mesh
            var normals = [Vec3](repeating: Vec3(0, 0, 0), count: mesh.vertices.count)
            for t in mesh.triangles {
                let n = mesh.areaNormal(of: t)
                normals[t.a] += n; normals[t.b] += n; normals[t.c] += n
            }
            var positions = Data(), normalData = Data()
            var lo: [Float] = [.infinity, .infinity, .infinity], hi: [Float] = [-.infinity, -.infinity, -.infinity]
            for (i, v) in mesh.vertices.enumerated() {
                let p = gl(v)
                for k in 0..<3 { positions.appendLE(p[k]); lo[k] = min(lo[k], p[k]); hi[k] = max(hi[k], p[k]) }
                let n = normals[i].length > 1e-12 ? normals[i].normalized : Vec3(0, 0, 1)
                for g in [Float(n.x), Float(n.z), Float(-n.y)] { normalData.appendLE(g) }
            }
            var attributes: [String: Int] = [
                "POSITION": addAccessor(positions, componentType: 5126, count: mesh.vertices.count, type: "VEC3",
                                        target: 34962, minMax: (lo, hi)),
                "NORMAL": addAccessor(normalData, componentType: 5126, count: mesh.vertices.count, type: "VEC3",
                                      target: 34962),
            ]
            if let colors = item.vertexColors, colors.count == mesh.vertices.count {
                var d = Data()
                for c in colors { for v in [c.r, c.g, c.b] { d.appendLE(Float(min(max(v, 0), 1))) } }
                attributes["COLOR_0"] = addAccessor(d, componentType: 5126, count: colors.count, type: "VEC3", target: 34962)
            }
            var indices = Data()
            for t in mesh.triangles { indices.appendLE(UInt32(t.a)); indices.appendLE(UInt32(t.b)); indices.appendLE(UInt32(t.c)) }
            let indexAccessor = addAccessor(indices, componentType: 5125, count: mesh.triangles.count * 3,
                                            type: "SCALAR", target: 34963)

            let meshNode = nodes.count
            nodes.append(["name": item.name, "mesh": meshes.count])
            sceneNodes.append(meshNode)

            if let skeleton = item.skeleton, !skeleton.joints.isEmpty {
                let weights = skeleton.skinWeights(for: mesh)
                var jd = Data(), wd = Data()
                for w in weights {
                    for k in 0..<4 {
                        jd.appendLE(UInt16(k < w.joints.count ? w.joints[k] : 0))
                        wd.appendLE(Float(k < w.weights.count ? w.weights[k] : 0))
                    }
                }
                attributes["JOINTS_0"] = addAccessor(jd, componentType: 5123, count: weights.count, type: "VEC4", target: 34962)
                attributes["WEIGHTS_0"] = addAccessor(wd, componentType: 5126, count: weights.count, type: "VEC4", target: 34962)

                let first = nodes.count
                var ibm = Data()
                for (i, j) in skeleton.joints.enumerated() {
                    let world = gl(j.position)
                    let parentWorld = j.parent.map { gl(skeleton.joints[$0].position) } ?? [0, 0, 0]
                    var node: [String: Any] = ["name": item.name + "_" + j.name,
                                               "translation": (0..<3).map { world[$0] - parentWorld[$0] }]
                    let children = skeleton.joints.indices.filter { skeleton.joints[$0].parent == i }.map { first + $0 }
                    if !children.isEmpty { node["children"] = children }
                    nodes.append(node)
                    // Matrice inverse de pose (colonnes) : simple translation opposée.
                    let m: [Float] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -world[0], -world[1], -world[2], 1]
                    for v in m { ibm.appendLE(v) }
                }
                let roots = skeleton.joints.indices.filter { skeleton.joints[$0].parent == nil }.map { first + $0 }
                nodes[meshNode]["skin"] = skins.count
                skins.append(["name": item.name,
                              "joints": Array(first..<(first + skeleton.joints.count)),
                              "inverseBindMatrices": addAccessor(ibm, componentType: 5126, count: skeleton.joints.count,
                                                                 type: "MAT4", target: nil),
                              "skeleton": roots.first ?? first])
                sceneNodes += roots

                for clip in item.clips where !clip.rotations.isEmpty {
                    var timeData = Data()
                    for t in clip.times { timeData.appendLE(Float(t)) }
                    let input = addAccessor(timeData, componentType: 5126, count: clip.times.count, type: "SCALAR",
                                            target: nil, minMax: ([Float(clip.times.first ?? 0)], [Float(clip.times.last ?? 0)]))
                    let slot: Int
                    if let k = animations.firstIndex(where: { $0.name == clip.name }) { slot = k } else {
                        animations.append((clip.name, [], []))
                        slot = animations.count - 1
                    }
                    for (joint, rotations) in clip.rotations.sorted(by: { $0.key < $1.key }) {
                        var out = Data()
                        for q in rotations { for v in glQuat(q.normalized) { out.appendLE(v) } }
                        let output = addAccessor(out, componentType: 5126, count: rotations.count, type: "VEC4", target: nil)
                        animations[slot].samplers.append(["input": input, "output": output, "interpolation": "LINEAR"])
                        animations[slot].channels.append(["sampler": animations[slot].samplers.count - 1,
                                                          "target": ["node": first + joint, "path": "rotation"]])
                    }
                }
            }
            meshes.append(["name": item.name, "primitives": [["attributes": attributes, "indices": indexAccessor, "material": 0]]])
        }
        while bin.count % 4 != 0 { bin.append(0) }

        var json: [String: Any] = [
            "asset": ["version": "2.0", "generator": "Forge"],
            "scene": 0,
            "scenes": [["nodes": sceneNodes]],
            "nodes": nodes,
            "meshes": meshes,
            "materials": [["name": "matiere", "doubleSided": false,
                           "pbrMetallicRoughness": ["baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0,
                                                    "roughnessFactor": 0.8]]],
            "buffers": [["byteLength": bin.count]],
            "bufferViews": views,
            "accessors": accessors,
        ]
        if !skins.isEmpty { json["skins"] = skins }
        if !animations.isEmpty {
            json["animations"] = animations.map { ["name": $0.name, "channels": $0.channels, "samplers": $0.samplers] }
        }
        var jsonData = (try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])) ?? Data()
        while jsonData.count % 4 != 0 { jsonData.append(0x20) }

        var out = Data()
        out.appendLE(UInt32(0x4654_6C67))           // « glTF »
        out.appendLE(UInt32(2))
        out.appendLE(UInt32(12 + 8 + jsonData.count + 8 + bin.count))
        out.appendLE(UInt32(jsonData.count)); out.appendLE(UInt32(0x4E4F_534A)); out.append(jsonData)
        out.appendLE(UInt32(bin.count)); out.appendLE(UInt32(0x004E_4942)); out.append(bin)
        return out
    }
}
