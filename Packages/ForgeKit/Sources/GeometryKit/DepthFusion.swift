import Foundation

/// Fusion des cartes de profondeur du LiDAR dans une grille de petits cubes limitée à la boîte
/// de l'objet (distance signée tronquée, moyenne pondérée par la confiance), plus une « sculpture »
/// de l'espace vide : ce qu'une caméra a vu à travers est vide, le reste est de la matière.
///
/// Donne la surface de la pièce seule (le filet affiché, le modèle « laser seul ») et la part
/// de surface vraiment vue. Millimètres, z vers le haut.
public struct DepthFusion: Sendable {
    public let box: ObjectBox
    /// Côté d'un cube (mm).
    public let voxel: Double
    /// Distance de troncature (mm).
    public let truncation: Double
    /// Nombre de cases par côté (la grille a `cells + 1` points par côté).
    public let cells: Int
    public let origin: Vec3

    var tsdf: [Float]
    var weight: [Float]
    var directions: [UInt16]
    /// Point dans la boîte (et au-dessus de la table) : seuls ceux-là comptent.
    let active: [Bool]
    public private(set) var frameCount = 0

    /// `maxCells` limite la taille de la grille : le cube grandit pour les grands objets.
    public init(box: ObjectBox, voxel: Double = 4, truncation: Double = 12, maxCells: Int = 90) {
        self.box = box
        let corners = box.corners
        var lo = corners[0], hi = corners[0]
        for c in corners {
            lo = Vec3(min(lo.x, c.x), min(lo.y, c.y), min(lo.z, c.z))
            hi = Vec3(max(hi.x, c.x), max(hi.y, c.y), max(hi.z, c.z))
        }
        let extent = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
        let v = max(voxel, extent / Double(maxCells - 3))
        self.voxel = v
        self.truncation = max(truncation, 2.5 * v)
        let n = Int((extent / v).rounded(.up)) + 3
        cells = n
        origin = lo - Vec3(v, v, v)
        let side = n + 1
        let count = side * side * side
        tsdf = [Float](repeating: 1, count: count)
        weight = [Float](repeating: 0, count: count)
        directions = [UInt16](repeating: 0, count: count)
        var act = [Bool](repeating: false, count: count)
        for k in 1..<n { for j in 1..<n { for i in 1..<n {
            let p = origin + Vec3(Double(i), Double(j), Double(k)) * v
            act[(k * side + j) * side + i] = box.contains(p, above: 0)
        } } }
        active = act
    }

    var side: Int { cells + 1 }

    func position(_ i: Int, _ j: Int, _ k: Int) -> Vec3 {
        origin + Vec3(Double(i), Double(j), Double(k)) * voxel
    }

    /// Ajoute une carte de profondeur (caméra à la taille de la carte).
    public mutating func integrate(_ frame: DepthFrame) {
        let cam = frame.camera
        let w = cam.width, h = cam.height
        let trunc = truncation
        let side = self.side
        for k in 0..<side { for j in 0..<side { for i in 0..<side {
            let idx = (k * side + j) * side + i
            guard active[idx] else { continue }
            let p = position(i, j, k)
            guard let proj = cam.project(p) else { continue }
            let u = Int(proj.u), v = Int(proj.v)
            guard proj.u >= 0, proj.v >= 0, u < w, v < h else { continue }
            let d = frame.depth[v * w + u]
            guard d.isFinite, d > 0 else { continue }
            let sdf = Double(d) * 1000 - proj.depth
            // Caché derrière la surface vue : on n'en sait rien.
            if sdf < -trunc { continue }
            var wNew: Float = 1
            if let conf = frame.confidence { wNew = Self.confidenceWeight[Int(min(conf[v * w + u], 2))] }
            // Vu à travers (vide) : compte comme « dehors », ce qui efface les fantômes
            // laissés par une autre vue.
            let value = Float(min(sdf / trunc, 1))
            let wOld = weight[idx]
            tsdf[idx] = (tsdf[idx] * wOld + value * wNew) / (wOld + wNew)
            weight[idx] = wOld + wNew
            if sdf <= trunc { directions[idx] |= Self.directionBit(from: p, to: cam.position) }
        } } }
        frameCount += 1
    }

    static let confidenceWeight: [Float] = [0.2, 0.6, 1]

    /// Une des 16 directions de vue (8 autour × 2 hauteurs).
    static func directionBit(from p: Vec3, to camera: Vec3) -> UInt16 {
        let d = (camera - p).normalized
        var az = atan2(d.y, d.x)
        if az < 0 { az += 2 * .pi }
        let sector = min(Int(az / (2 * .pi) * 8), 7)
        let high = d.z > 0.6 ? 8 : 0
        return UInt16(1) << UInt16(sector + high)
    }

    /// Valeur pour l'extraction : positive dans la matière.
    func value(_ idx: Int) -> Float {
        guard active[idx] else { return -1 }
        // Jamais vu : supposé plein (le dessous posé sur la table, l'intérieur caché).
        return weight[idx] > 0 ? -tsdf[idx] : 1
    }

    /// Surface de la pièce seule, fermée (le dessous est refermé au niveau de la table).
    public func surface() -> Mesh {
        let values = (0..<(side * side * side)).map { value($0) }
        return IsoSurface.extract(values: values, cells: cells, origin: origin, step: voxel, threshold: 0)
    }

    /// Nombre d'angles différents sous lesquels le voisinage de `p` a été vu (0 : jamais).
    public func views(at p: Vec3) -> Int {
        let q = (p - origin) / voxel
        let i0 = Int(q.x.rounded()), j0 = Int(q.y.rounded()), k0 = Int(q.z.rounded())
        var bits: UInt16 = 0
        for k in (k0 - 1)...(k0 + 1) where k >= 0 && k <= cells {
            for j in (j0 - 1)...(j0 + 1) where j >= 0 && j <= cells {
                for i in (i0 - 1)...(i0 + 1) where i >= 0 && i <= cells {
                    bits |= directions[(k * side + j) * side + i]
                }
            }
        }
        return bits.nonzeroBitCount
    }

    /// Surface de la pièce et, pour chaque triangle, le nombre d'angles sous lesquels il a été vu.
    public func surfaceWithViews() -> (mesh: Mesh, views: [Int]) {
        let mesh = surface()
        let counts = mesh.triangles.map { t in
            self.views(at: (mesh.vertices[t.a] + mesh.vertices[t.b] + mesh.vertices[t.c]) / 3)
        }
        return (mesh, counts)
    }

    /// Ce que le scan a vu de la surface de la pièce.
    public func coverage() -> SurfaceCoverage {
        let side = self.side
        let near = Float(voxel / truncation) * 1.5
        var surface = 0, well = 0, top = false
        for idx in weight.indices where active[idx] && weight[idx] > 0 && abs(tsdf[idx]) < near {
            surface += 1
            if directions[idx].nonzeroBitCount >= 2 { well += 1 }
            if directions[idx] & 0xFF00 != 0 { top = true }
        }
        // Zones jamais vues qui touchent le vide : la surface qui manque (hors dessous posé).
        var unseen = [Bool](repeating: false, count: weight.count)
        func idx(_ i: Int, _ j: Int, _ k: Int) -> Int { (k * side + j) * side + i }
        let lowest = 2 // les deux premières couches au-dessus de la table : le dessous, normal de ne pas le voir
        for k in (lowest + 1)..<cells { for j in 1..<cells { for i in 1..<cells {
            let c = idx(i, j, k)
            guard active[c], weight[c] == 0 else { continue }
            let around = [idx(i + 1, j, k), idx(i - 1, j, k), idx(i, j + 1, k), idx(i, j - 1, k), idx(i, j, k + 1), idx(i, j, k - 1)]
            if around.contains(where: { active[$0] && weight[$0] > 0 && tsdf[$0] > 0 }) { unseen[c] = true }
        } } }
        // Plus grande zone d'un seul tenant.
        var seen = [Bool](repeating: false, count: weight.count)
        var bestCount = 0
        var bestCenter = Vec3(0, 0, 0)
        var totalUnseen = 0
        for start in unseen.indices where unseen[start] && !seen[start] {
            var stack = [start]
            seen[start] = true
            var count = 0
            var sum = Vec3(0, 0, 0)
            while let c = stack.popLast() {
                count += 1
                let i = c % side, j = (c / side) % side, k = c / (side * side)
                sum = sum + position(i, j, k)
                for (di, dj, dk) in [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)] {
                    let n = idx(i + di, j + dj, k + dk)
                    if unseen[n] && !seen[n] { seen[n] = true; stack.append(n) }
                }
            }
            totalUnseen += count
            if count > bestCount { bestCount = count; bestCenter = sum / Double(count) }
        }
        let cellArea = voxel * voxel
        return SurfaceCoverage(seenWell: surface > 0 ? Double(well) / Double(surface + totalUnseen) : 0,
                               topSeen: top,
                               seenArea: Double(surface) * cellArea,
                               largestGapArea: Double(bestCount) * cellArea,
                               largestGapCenter: bestCount > 0 ? bestCenter : nil)
    }
}

/// Surface vue par le scan.
public struct SurfaceCoverage: Sendable, Equatable {
    /// Part de la surface vue sous deux angles au moins (0 à 1).
    public var seenWell: Double
    public var topSeen: Bool
    /// Surface vue (mm²).
    public var seenArea: Double
    /// Plus grande zone jamais vue (mm²) et son centre.
    public var largestGapArea: Double
    public var largestGapCenter: Vec3?

    /// Note de 0 à 100, plafonnée à 70 tant que le dessus n'est pas vu.
    public var score: Int {
        let raw = Int((seenWell * 100).rounded())
        return topSeen ? raw : min(raw, 70)
    }

    /// Côté où regarder pour combler la plus grande zone vue nulle part, vu depuis le centre de l'objet.
    public func gapHint(objectCenter: Vec3) -> String? {
        guard let c = largestGapCenter, largestGapArea >= 200 else { return nil }
        let d = c - objectCenter
        if d.z > 0 && d.z > (d.x * d.x + d.y * d.y).squareRoot() { return "Il manque le dessus : lève le téléphone au-dessus de la pièce." }
        return "Il reste un trou dans la surface : tourne vers la zone hachurée."
    }
}

/// « Je la vois bien / mal / pas » : sur les premières secondes, ce que le LiDAR renvoie de l'objet.
public struct SeeCheck: Sendable {
    public enum Verdict: String, Sendable {
        case good, poor, none

        public var title: String {
            switch self {
            case .good: "Je la vois bien"
            case .poor: "Je la vois mal"
            case .none: "Je ne la vois pas"
            }
        }

        public var remedy: String? {
            switch self {
            case .good: nil
            case .poor: "Glisse une feuille de journal dessous, et un peu de talc si elle est claire ou brillante."
            case .none: "Elle est sans doute transparente, noire ou brillante : un peu de talc ou de spray mat, une feuille de journal dessous."
            }
        }
    }

    public private(set) var frames = 0
    /// Part des pixels de la boîte qui tombent sur l'objet (moyenne).
    public private(set) var objectShare = 0.0
    /// Confiance moyenne des points de l'objet (0 à 2).
    public private(set) var confidence = 0.0
    var confidenceCount = 0
    /// Hauteur la plus haute mesurée sur l'objet (mm au-dessus de la table).
    public private(set) var heightSeen = 0.0
    /// Distance moyenne de l'objet à chaque image (mesurée, pas encore dans le verdict).
    var meanDepths: [Double] = []
    var boxHeight = 0.0

    public init() {}

    public mutating func add(_ frame: DepthFrame, box: ObjectBox) {
        let cam = frame.camera
        boxHeight = box.height
        let mask = BoxMask.mask(of: box, in: cam)
        var inMask = 0, onObject = 0
        var depthSum = 0.0
        for j in 0..<cam.height {
            for i in 0..<cam.width where mask[j * cam.width + i] != 0 {
                inMask += 1
                guard let p = frame.point(i, j), box.contains(p, above: 3) else { continue }
                onObject += 1
                depthSum += Double(frame.depth[j * cam.width + i]) * 1000
                heightSeen = max(heightSeen, (p - box.base).dot(box.floor.normal))
                if let c = frame.confidence?[j * cam.width + i] {
                    confidence = (confidence * Double(confidenceCount) + Double(c)) / Double(confidenceCount + 1)
                    confidenceCount += 1
                }
            }
        }
        guard inMask > 0 else { return }
        let share = Double(onObject) / Double(inMask)
        objectShare = (objectShare * Double(frames) + share) / Double(frames + 1)
        if onObject > 0 { meanDepths.append(depthSum / Double(onObject)) }
        frames += 1
    }

    /// Écart type de la distance moyenne à l'objet d'une image à l'autre (mm).
    public var wobble: Double {
        guard meanDepths.count >= 2 else { return 0 }
        let m = meanDepths.reduce(0, +) / Double(meanDepths.count)
        return (meanDepths.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(meanDepths.count)).squareRoot()
    }

    /// Toutes les mesures, pour le journal et l'essai gardé.
    public var measures: [String: Double] {
        ["images": Double(frames), "partObjet": objectShare, "confiance": confidence,
         "hauteurVue": heightSeen, "hauteurBoite": boxHeight, "flottement": wobble]
    }

    /// Verdict. Seuils de départ prudents, à régler sur les essais gardés.
    public var verdict: Verdict {
        let confOK = confidenceCount == 0 || confidence >= 1.2
        let heightOK = boxHeight <= 0 || heightSeen >= boxHeight * 0.5
        if objectShare >= 0.25 && confOK && heightOK { return .good }
        if objectShare >= 0.08 { return .poor }
        return .none
    }

    /// La cause probable, en mots (nil si tout va bien).
    public var cause: String? {
        switch verdict {
        case .good: return nil
        case .none: return "Le laser passe à travers : elle laisse passer la lumière, ou elle est noire ou brillante."
        case .poor:
            if confidenceCount > 0 && confidence < 1.2 { return "Le laser revient mal : elle brille, ou le fond est trop sombre." }
            return "Je ne vois qu'une partie de la pièce."
        }
    }
}
