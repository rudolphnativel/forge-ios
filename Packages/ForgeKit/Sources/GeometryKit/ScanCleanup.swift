import Foundation

/// Nettoyage d'un objet scanné posé sur une table (millimètres, z vers le haut).
public enum ScanCleanup {
    /// Hauteur de la table sous l'objet, si le scan en contient un morceau.
    ///
    /// La table se reconnaît à ses faces tournées vers le haut, tout en bas du scan, qui
    /// couvrent une bonne part de la surface. (Le dessous plat d'un objet regarde vers le bas.)
    public static func tableHeight(of mesh: Mesh) -> Double? {
        guard let b = mesh.bounds, b.max.z - b.min.z > 1e-6 else { return nil }
        let lowBand = b.min.z + max((b.max.z - b.min.z) * 0.15, 3)
        var areaByLevel: [Int: Double] = [:]
        var upArea = 0.0
        let total = mesh.surfaceArea
        for t in mesh.triangles {
            let p0 = mesh.vertices[t.a], p1 = mesh.vertices[t.b], p2 = mesh.vertices[t.c]
            let cross = (p1 - p0).cross(p2 - p0)
            let area = cross.length / 2
            guard area > 1e-12, cross.normalized.z > 0.95 else { continue }
            let z = (p0.z + p1.z + p2.z) / 3
            guard z <= lowBand else { continue }
            areaByLevel[Int((z - b.min.z).rounded(.down)), default: 0] += area
            upArea += area
        }
        guard total > 0, upArea / total > 0.05,
              let best = areaByLevel.max(by: { $0.value < $1.value }) else { return nil }
        // Hauteur moyenne des faces de ce niveau (au millimètre près, puis affinée).
        var sum = 0.0, weight = 0.0
        for t in mesh.triangles {
            let p0 = mesh.vertices[t.a], p1 = mesh.vertices[t.b], p2 = mesh.vertices[t.c]
            let cross = (p1 - p0).cross(p2 - p0)
            guard cross.normalized.z > 0.95 else { continue }
            let z = (p0.z + p1.z + p2.z) / 3
            guard Int((z - b.min.z).rounded(.down)) == best.key else { continue }
            sum += z * cross.length
            weight += cross.length
        }
        return weight > 0 ? sum / weight : nil
    }

    /// Retire la table sous l'objet et referme le dessous à plat.
    /// Renvoie nil s'il n'y a pas de table à retirer.
    public static func removingTable(from input: Mesh, tolerance: Double = 1.5) -> Mesh? {
        let mesh = input.welded(tolerance: 1e-3)
        guard let h = tableHeight(of: mesh) else { return nil }
        let floor = h + tolerance
        var kept = mesh
        kept.triangles.removeAll { t in
            [t.a, t.b, t.c].allSatisfy { mesh.vertices[$0].z <= floor }
        }
        // On ne garde que le plus gros morceau : l'objet (le reste de table, des débris…).
        let parts = MeshQuality.components(of: kept)
        guard let biggest = parts.max(by: { $0.count < $1.count }), !biggest.isEmpty else { return nil }
        let all = kept.triangles
        var out = Mesh(vertices: kept.vertices, triangles: biggest.map { all[$0] }).compacted()
        // Le pied de l'objet, aplati à la hauteur de coupe, puis refermé.
        out.vertices = out.vertices.map { $0.z < floor ? Vec3($0.x, $0.y, floor) : $0 }
        for loop in out.boundaryLoops() { out.patch(loop) }
        return out.placedOnBed()
    }
}
