import Foundation

/// Écart d'une surface à une autre, en millimètres (F-76, F-77). Les deux pièces doivent déjà être
/// posées l'une sur l'autre (`MeshAlign`).
///
/// La mesure a un sens. De la pièce « photos » vers le laser : ce que les photos ont inventé.
/// Du laser vers la pièce « photos » : ce que les photos ont perdu, par exemple un creux bouché.
/// Pour choisir entre les deux pièces, il faut regarder les deux sens.
public struct MeshDeviation: Sendable, Equatable {
    /// Écart moyen, chaque partie de la surface comptant selon son aire.
    public var mean: Double
    /// 95 % de la surface est à moins de cet écart.
    public var percentile95: Double
    /// Écart moyen de chaque triangle de la pièce, dans l'ordre du maillage : la carte à colorer.
    public var perTriangle: [Double]

    /// Nil si l'une des deux pièces est vide.
    public static func measure(_ mesh: Mesh, against reference: Mesh, samples: Int = 6000) -> MeshDeviation? {
        guard let tree = TriangleTree(reference),
              let (mean, p95) = spread(mesh.surfacePoints(samples), tree) else { return nil }
        // Carte : les trois coins (partagés entre voisins) et le centre de chaque triangle.
        var used = [Bool](repeating: false, count: mesh.vertices.count)
        for t in mesh.triangles { used[t.a] = true; used[t.b] = true; used[t.c] = true }
        let atVertex = mesh.vertices.indices.map { used[$0] ? tree.closest(to: mesh.vertices[$0]).distance : 0 }
        let map = mesh.triangles.map { t in
            let middle = (mesh.vertices[t.a] + mesh.vertices[t.b] + mesh.vertices[t.c]) / 3
            return (atVertex[t.a] + atVertex[t.b] + atVertex[t.c] + tree.closest(to: middle).distance) / 4
        }
        return MeshDeviation(mean: mean, percentile95: p95, perTriangle: map)
    }

    /// Écart moyen et 95e centile d'une liste de points à une surface.
    static func spread(_ points: [Vec3], _ tree: TriangleTree) -> (mean: Double, percentile95: Double)? {
        guard !points.isEmpty else { return nil }
        let d = points.map { tree.closest(to: $0).distance }.sorted()
        return (d.reduce(0, +) / Double(d.count), d[min(Int(Double(d.count) * 0.95), d.count - 1)])
    }
}
