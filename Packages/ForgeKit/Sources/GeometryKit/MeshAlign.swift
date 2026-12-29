import Foundation

/// Déplacement rigide : une rotation puis une translation (mm), sans changement de taille.
public struct RigidTransform: Sendable, Codable, Equatable {
    /// Images des axes x, y et z (colonnes de la matrice de rotation).
    public var xAxis: Vec3
    public var yAxis: Vec3
    public var zAxis: Vec3
    public var translation: Vec3

    public static let identity = RigidTransform(xAxis: Vec3(1, 0, 0), yAxis: Vec3(0, 1, 0), zAxis: Vec3(0, 0, 1), translation: .zero)

    public init(xAxis: Vec3, yAxis: Vec3, zAxis: Vec3, translation: Vec3) {
        self.xAxis = xAxis; self.yAxis = yAxis; self.zAxis = zAxis; self.translation = translation
    }

    /// Rotation de `degrees` autour d'un axe qui passe par `center`, puis translation.
    public init(degrees: Double, around axis: Vec3, center: Vec3 = .zero, translation: Vec3 = .zero) {
        let k = axis.normalized, a = degrees * .pi / 180
        func turn(_ v: Vec3) -> Vec3 {
            v * cos(a) + k.cross(v) * sin(a) + k * (k.dot(v) * (1 - cos(a)))
        }
        self.init(xAxis: turn(Vec3(1, 0, 0)), yAxis: turn(Vec3(0, 1, 0)), zAxis: turn(Vec3(0, 0, 1)),
                  translation: center - turn(center) + translation)
    }

    /// Tourne un vecteur, sans le déplacer.
    public func rotate(_ v: Vec3) -> Vec3 { xAxis * v.x + yAxis * v.y + zAxis * v.z }
    public func apply(_ p: Vec3) -> Vec3 { rotate(p) + translation }

    /// Ce déplacement, puis `next`.
    public func then(_ next: RigidTransform) -> RigidTransform {
        RigidTransform(xAxis: next.rotate(xAxis), yAxis: next.rotate(yAxis), zAxis: next.rotate(zAxis),
                       translation: next.apply(translation))
    }

    /// Angle total de la rotation, en degrés (0 à 180).
    public var degrees: Double {
        let c = (xAxis.x + yAxis.y + zAxis.z - 1) / 2
        return acos(min(max(c, -1), 1)) * 180 / .pi
    }
}

extension Mesh {
    public func transformed(by t: RigidTransform) -> Mesh { mapped(t.apply) }
}

/// Pose une pièce sur une autre (F-76) : la pièce tirée des photos sur la surface vue par le laser.
///
/// Recalage rigide par plus proche point : on associe chaque point de la pièce au point le plus proche
/// de l'autre surface, on bouge pour réduire les écarts, on recommence. Départ : les deux pièces debout
/// (z vers le haut), centres confondus, même taille ; plusieurs orientations sont essayées autour de la verticale.
public enum MeshAlign {
    public struct Result: Sendable, Equatable {
        /// Déplacement à appliquer à la pièce pour la poser sur l'autre.
        public var transform: RigidTransform
        /// Écart moyen (mm) de la pièce à l'autre surface, une fois posée.
        public var error: Double
        /// Faux si le calcul s'est arrêté avant de se stabiliser.
        public var converged: Bool
    }

    /// Orientations de départ autour de la verticale, en degrés.
    public static let fullTurn: [Double] = [0, 45, -45, 90, -90, 135, -135, 180]

    /// - Parameters:
    ///   - moving: la pièce à déplacer ; `fixed` : celle qui ne bouge pas.
    ///   - startYaws: orientations essayées. À qualité égale, la première de la liste gagne :
    ///     une pièce ronde ou carrée n'est pas tournée pour rien.
    /// - Returns: nil si l'une des deux pièces est vide.
    public static func align(_ moving: Mesh, to fixed: Mesh, startYaws: [Double] = fullTurn) -> Result? {
        guard let tree = TriangleTree(fixed) else { return nil }
        let points = moving.surfacePoints(3000), target = fixed.surfacePoints(3000)
        guard !points.isEmpty, !target.isEmpty else { return nil }
        let from = center(points), to = center(target)

        // Dégrossissage sur peu de points, pour chaque orientation.
        let rough = stride(from: 0, to: points.count, by: 6).map { points[$0] }
        var best: Result?
        for yaw in startYaws.isEmpty ? [0] : startYaws {
            let start = RigidTransform(degrees: yaw, around: Vec3(0, 0, 1), center: from, translation: to - from)
            let r = refine(rough, on: tree, from: start, iterations: 40)
            // Il faut un vrai gain pour préférer une orientation plus lointaine.
            if let b = best, r.error > b.error * 0.8 - 0.05 { continue }
            best = r
        }
        return best.map { refine(points, on: tree, from: $0.transform, iterations: 60) }
    }

    static func center(_ points: [Vec3]) -> Vec3 { points.reduce(.zero, +) / Double(max(points.count, 1)) }

    /// Itérations de plus proche point à partir d'une position de départ.
    ///
    /// Un point très éloigné compte moins (poids de Huber) : le dessous que le laser n'a pas vu ou un creux
    /// bouché ne tirent pas la pièce de travers. Il compte quand même un peu : sur un bol, seul le bord,
    /// donc peu de points, dit si la pièce est penchée.
    static func refine(_ points: [Vec3], on tree: TriangleTree, from start: RigidTransform, iterations: Int) -> Result {
        var transform = start
        // Un point peut glisser le long de la surface presque sans frein ; ce petit frein évite
        // qu'une pièce ronde ne tourne au hasard autour de son axe.
        let slide = 0.02

        func pairs() -> [(p: Vec3, q: Vec3, d: Double)] {
            points.map { let p = transform.apply($0), hit = tree.closest(to: p); return (p, hit.point, hit.distance) }
        }
        func error(_ list: [(p: Vec3, q: Vec3, d: Double)]) -> Double {
            list.reduce(0) { $0 + $1.d } / Double(max(list.count, 1))
        }

        for _ in 0..<iterations {
            let list = pairs()
            // Au-delà du double de l'écart médian (0,2 mm au moins), le poids baisse.
            let limit = max(2 * list.map(\.d).sorted()[list.count / 2], 0.2)
            let c = center(list.map(\.p))
            // Moindres carrés sur (rotation, translation) : 6 inconnues.
            var m = [[Double]](repeating: [Double](repeating: 0, count: 7), count: 6)
            func add(_ axis: Vec3, _ arm: Vec3, _ gap: Double, _ weight: Double) {
                let r = arm.cross(axis)
                let row = [r.x, r.y, r.z, axis.x, axis.y, axis.z, gap]
                for i in 0..<6 { for j in i..<7 { m[i][j] += weight * row[i] * row[j] } }
            }
            var reach = 0.0
            for (p, q, d) in list {
                let gap = q - p, arm = p - c
                reach = max(reach, arm.length)
                let weight = d > limit ? limit / d : 1
                if d > 1e-9 { add(gap / d, arm, d, weight) }
                add(Vec3(1, 0, 0), arm, gap.x, weight * slide)
                add(Vec3(0, 1, 0), arm, gap.y, weight * slide)
                add(Vec3(0, 0, 1), arm, gap.z, weight * slide)
            }
            for i in 0..<6 { for j in 0..<i { m[i][j] = m[j][i] } }
            guard let x = solve(m) else { break }
            let turn = Vec3(x[0], x[1], x[2]), move = Vec3(x[3], x[4], x[5])
            transform = transform.then(RigidTransform(degrees: turn.length * 180 / .pi, around: turn, center: c, translation: move))
            if move.length + turn.length * reach < 1e-3 {
                return Result(transform: transform, error: error(pairs()), converged: true)
            }
        }
        return Result(transform: transform, error: error(pairs()), converged: false)
    }

    /// Pivot de Gauss sur une matrice n × (n + 1). Nil si le système n'a pas de solution unique.
    private static func solve(_ input: [[Double]]) -> [Double]? {
        var m = input
        let n = m.count
        for c in 0..<n {
            let pivot = (c..<n).max { abs(m[$0][c]) < abs(m[$1][c]) }!
            guard abs(m[pivot][c]) > 1e-12 else { return nil }
            m.swapAt(c, pivot)
            for r in 0..<n where r != c {
                let f = m[r][c] / m[c][c]
                for k in c...n { m[r][k] -= f * m[c][k] }
            }
        }
        return (0..<n).map { m[$0][n] / m[$0][$0] }
    }
}
