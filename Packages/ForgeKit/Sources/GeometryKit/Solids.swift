import Foundation

/// Triangulation d'un polygone simple par « oreilles » (ear clipping).
/// Renvoie des triplets d'indices dans le sens trigonométrique.
public func triangulate(_ contour: Contour) -> [(Int, Int, Int)] {
    let pts = contour.points
    let n = pts.count
    guard n >= 3 else { return [] }
    var idx = Array(0..<n)
    if contour.signedArea < 0 { idx.reverse() }
    var result: [(Int, Int, Int)] = []
    result.reserveCapacity(n - 2)

    func isConvex(_ a: Vec2, _ b: Vec2, _ c: Vec2) -> Bool { (b - a).cross(c - b) > 1e-12 }
    func inside(_ p: Vec2, _ a: Vec2, _ b: Vec2, _ c: Vec2) -> Bool {
        (b - a).cross(p - a) >= -1e-12 && (c - b).cross(p - b) >= -1e-12 && (a - c).cross(p - c) >= -1e-12
    }

    var guardCounter = 0
    while idx.count > 3 && guardCounter < n * n {
        guardCounter += 1
        var clipped = false
        let m = idx.count
        for i in 0..<m {
            let ia = idx[(i + m - 1) % m], ib = idx[i], ic = idx[(i + 1) % m]
            let a = pts[ia], b = pts[ib], c = pts[ic]
            guard isConvex(a, b, c) else { continue }
            var ear = true
            for j in idx where j != ia && j != ib && j != ic {
                if inside(pts[j], a, b, c) { ear = false; break }
            }
            if ear {
                result.append((ia, ib, ic))
                idx.remove(at: i)
                clipped = true
                break
            }
        }
        if !clipped {
            // Polygone dégénéré (points alignés, léger croisement) : on coupe quand même.
            result.append((idx[m - 1], idx[0], idx[1]))
            idx.remove(at: 0)
        }
    }
    if idx.count == 3 { result.append((idx[0], idx[1], idx[2])) }
    return result
}

/// Une couche d'un solide empilé : un contour placé à une hauteur z.
public struct Layer: Sendable {
    public var contour: Contour
    public var z: Double
    public init(_ contour: Contour, z: Double) { self.contour = contour; self.z = z }
}

/// Construit un solide fermé en reliant des couches successives (de bas en haut).
/// Toutes les couches doivent avoir le même nombre de points, dans le même ordre :
/// c'est le cas des contours obtenus par `offset(by:)` d'un même contour.
/// Deux couches à la même hauteur forment un épaulement plat (une lèvre).
public func loft(_ layers: [Layer]) -> Mesh {
    guard layers.count >= 2, let n = layers.first?.contour.count, n >= 3,
          layers.allSatisfy({ $0.contour.count == n }) else { return Mesh() }
    // Tous les contours dans le sens trigonométrique, en gardant la correspondance des points.
    let ccw = layers[0].contour.signedArea >= 0
    let ordered = layers.map { l -> Layer in
        ccw ? l : Layer(Contour(l.contour.points.reversed()), z: l.z)
    }
    var mesh = Mesh()
    for l in ordered {
        mesh.vertices.append(contentsOf: l.contour.points.map { Vec3($0.x, $0.y, l.z) })
    }
    // Parois : bande de quadrilatères entre deux couches.
    for k in 0..<(ordered.count - 1) {
        let lo = k * n, hi = (k + 1) * n
        for i in 0..<n {
            let j = (i + 1) % n
            mesh.triangles.append(Triangle(lo + i, lo + j, hi + j))
            mesh.triangles.append(Triangle(lo + i, hi + j, hi + i))
        }
    }
    // Fond (normale vers le bas) et dessus (normale vers le haut).
    for (a, b, c) in triangulate(ordered[0].contour) {
        mesh.triangles.append(Triangle(a, c, b))
    }
    let top = (ordered.count - 1) * n
    for (a, b, c) in triangulate(ordered[ordered.count - 1].contour) {
        mesh.triangles.append(Triangle(top + a, top + b, top + c))
    }
    return mesh
}

/// Coque ouverte par-dessous : surface extérieure empilée (comme `loft`), cavité intérieure
/// de contour `inner` qui monte du fond jusqu'à `innerTop`. Un seul maillage fermé, sans booléen.
/// `inner` doit avoir le même nombre de points que les couches, et rester à l'intérieur de chacune.
public func loftShell(outer layers: [Layer], inner: Contour, innerTop: Double) -> Mesh {
    guard layers.count >= 2, let n = layers.first?.contour.count, n >= 3, inner.count == n,
          layers.allSatisfy({ $0.contour.count == n }), let bottom = layers.first?.z, innerTop > bottom else { return Mesh() }
    let ccw = layers[0].contour.signedArea >= 0
    let ordered = layers.map { l -> Layer in ccw ? l : Layer(Contour(l.contour.points.reversed()), z: l.z) }
    let core = inner.signedArea >= 0 ? inner : Contour(inner.points.reversed())

    var mesh = Mesh()
    for l in ordered {
        mesh.vertices.append(contentsOf: l.contour.points.map { Vec3($0.x, $0.y, l.z) })
    }
    let innerBottom = mesh.vertices.count
    mesh.vertices.append(contentsOf: core.points.map { Vec3($0.x, $0.y, bottom) })
    let innerTopIndex = mesh.vertices.count
    mesh.vertices.append(contentsOf: core.points.map { Vec3($0.x, $0.y, innerTop) })

    for k in 0..<(ordered.count - 1) {
        let lo = k * n, hi = (k + 1) * n
        for i in 0..<n {
            let j = (i + 1) % n
            mesh.triangles.append(Triangle(lo + i, lo + j, hi + j))
            mesh.triangles.append(Triangle(lo + i, hi + j, hi + i))
        }
    }
    let top = (ordered.count - 1) * n
    for (a, b, c) in triangulate(ordered[ordered.count - 1].contour) {
        mesh.triangles.append(Triangle(top + a, top + b, top + c))
    }
    for i in 0..<n {
        let j = (i + 1) % n
        // Paroi de la cavité, normale vers l'axe.
        mesh.triangles.append(Triangle(innerBottom + i, innerTopIndex + j, innerBottom + j))
        mesh.triangles.append(Triangle(innerBottom + i, innerTopIndex + i, innerTopIndex + j))
        // Anneau du fond, normale vers le bas.
        mesh.triangles.append(Triangle(i, innerBottom + j, j))
        mesh.triangles.append(Triangle(i, innerBottom + i, innerBottom + j))
    }
    // Plafond de la cavité, normale vers le bas.
    for (a, b, c) in triangulate(core) {
        mesh.triangles.append(Triangle(innerTopIndex + a, innerTopIndex + c, innerTopIndex + b))
    }
    return mesh
}

/// Cylindre plein (pion de fixation) de `base` vers `base + axis * length`.
public func cylinder(base: Vec3, axis: Vec3, diameter: Double, length: Double, segments: Int = 32) -> Mesh {
    let a = axis.normalized
    let frame = Plane(origin: base, normal: a)
    let local = extrude(.circle(diameter: diameter, segments: segments), from: 0, to: length)
    return local.mapped { frame.lift(Vec2($0.x, $0.y), height: $0.z) }
}

/// Extrusion simple d'un contour entre deux hauteurs.
public func extrude(_ contour: Contour, from z0: Double, to z1: Double) -> Mesh {
    loft([Layer(contour, z: min(z0, z1)), Layer(contour, z: max(z0, z1))])
}

/// Tube (entretoise, rondelle) : contour extérieur et contour intérieur de même nombre de points.
public func tube(outer: Contour, inner: Contour, from z0: Double, to z1: Double) -> Mesh {
    let o = outer.counterClockwise.points, i = inner.counterClockwise.points
    let n = o.count
    guard n >= 3, i.count == n, z1 > z0 else { return Mesh() }
    var m = Mesh()
    // Ordre des sommets : extérieur bas, extérieur haut, intérieur bas, intérieur haut.
    for (pts, z) in [(o, z0), (o, z1), (i, z0), (i, z1)] {
        m.vertices.append(contentsOf: pts.map { Vec3($0.x, $0.y, z) })
    }
    let ob = 0, ot = n, ib = 2 * n, it = 3 * n
    for k in 0..<n {
        let l = (k + 1) % n
        // Paroi extérieure, normale vers l'extérieur.
        m.triangles.append(Triangle(ob + k, ob + l, ot + l))
        m.triangles.append(Triangle(ob + k, ot + l, ot + k))
        // Paroi intérieure, normale vers l'axe.
        m.triangles.append(Triangle(ib + k, it + l, ib + l))
        m.triangles.append(Triangle(ib + k, it + k, it + l))
        // Dessus, normale vers le haut.
        m.triangles.append(Triangle(ot + k, ot + l, it + l))
        m.triangles.append(Triangle(ot + k, it + l, it + k))
        // Dessous, normale vers le bas.
        m.triangles.append(Triangle(ob + k, ib + l, ob + l))
        m.triangles.append(Triangle(ob + k, ib + k, ib + l))
    }
    return m
}
