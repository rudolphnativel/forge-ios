import Foundation

/// Plan défini par un point et une normale, avec un repère 2D (u, v) pour projeter les contours.
public struct Plane: Sendable, Codable, Equatable {
    public var origin: Vec3
    public var normal: Vec3

    public init(origin: Vec3, normal: Vec3) {
        self.origin = origin
        self.normal = normal.normalized
    }

    /// Axe u du repère 2D du plan.
    public var u: Vec3 {
        let helper = abs(normal.x) < 0.9 ? Vec3(1, 0, 0) : Vec3(0, 1, 0)
        return normal.cross(helper).normalized
    }

    /// Axe v du repère 2D du plan ; (u, v, normale) est direct.
    public var v: Vec3 { normal.cross(u).normalized }

    public func signedDistance(_ p: Vec3) -> Double { (p - origin).dot(normal) }

    public func project(_ p: Vec3) -> Vec2 {
        let d = p - origin
        return Vec2(d.dot(u), d.dot(v))
    }

    public func lift(_ q: Vec2, height: Double = 0) -> Vec3 {
        origin + u * q.x + v * q.y + normal * height
    }

    /// Plan des moindres carrés passant au mieux par les points (analyse en composantes principales).
    /// La normale est orientée vers `towards` si fourni (par exemple la position de la caméra).
    public static func fit(_ points: [Vec3], towards: Vec3? = nil) -> Plane? {
        guard points.count >= 3 else { return nil }
        let c = points.reduce(Vec3.zero, +) / Double(points.count)
        var m = [[Double]](repeating: [0, 0, 0], count: 3)
        for p in points {
            let d = p - c
            let a = [d.x, d.y, d.z]
            for i in 0..<3 { for j in 0..<3 { m[i][j] += a[i] * a[j] } }
        }
        let (values, vectors) = symmetricEigen3(m)
        // Normale = vecteur propre de la plus petite valeur propre.
        guard let iMin = values.indices.min(by: { values[$0] < values[$1] }) else { return nil }
        var n = Vec3(vectors[0][iMin], vectors[1][iMin], vectors[2][iMin]).normalized
        if let t = towards, (t - c).dot(n) < 0 { n = -n }
        return Plane(origin: c, normal: n)
    }

    /// Écart quadratique moyen des points au plan (mm) : sert d'indice de confiance.
    public func rmsError(_ points: [Vec3]) -> Double {
        guard !points.isEmpty else { return 0 }
        let s = points.reduce(0.0) { $0 + pow(signedDistance($1), 2) }
        return (s / Double(points.count)).squareRoot()
    }
}

/// Valeurs et vecteurs propres d'une matrice symétrique 3×3 (méthode de Jacobi).
/// Les vecteurs propres sont les colonnes de la matrice renvoyée.
func symmetricEigen3(_ input: [[Double]]) -> ([Double], [[Double]]) {
    var a = input
    var v: [[Double]] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
    for _ in 0..<50 {
        // Plus grand élément hors diagonale.
        var p = 0, q = 1
        var maxOff = abs(a[0][1])
        if abs(a[0][2]) > maxOff { p = 0; q = 2; maxOff = abs(a[0][2]) }
        if abs(a[1][2]) > maxOff { p = 1; q = 2; maxOff = abs(a[1][2]) }
        if maxOff < 1e-15 { break }
        let theta = (a[q][q] - a[p][p]) / (2 * a[p][q])
        let t = (theta >= 0 ? 1.0 : -1.0) / (abs(theta) + (theta * theta + 1).squareRoot())
        let c = 1 / (t * t + 1).squareRoot()
        let s = t * c
        for k in 0..<3 {
            let akp = a[k][p], akq = a[k][q]
            a[k][p] = c * akp - s * akq
            a[k][q] = s * akp + c * akq
        }
        for k in 0..<3 {
            let apk = a[p][k], aqk = a[q][k]
            a[p][k] = c * apk - s * aqk
            a[q][k] = s * apk + c * aqk
        }
        for k in 0..<3 {
            let vkp = v[k][p], vkq = v[k][q]
            v[k][p] = c * vkp - s * vkq
            v[k][q] = s * vkp + c * vkq
        }
    }
    return ([a[0][0], a[1][1], a[2][2]], v)
}
