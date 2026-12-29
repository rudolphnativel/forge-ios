import Foundation

/// Compare les deux moitiés d'une pièce symétrique ou ronde (F-77) : la pièce sert de témoin à elle-même.
///
/// Une erreur identique des deux côtés (pièce trop grande, par exemple) ne se voit pas ainsi :
/// l'écart s'annonce donc toujours « au moins », et ne remplace jamais une cote.
/// Sur une pièce ronde, tous les plans conviennent et le meilleur est gardé : un seul creux isolé
/// peut tomber pile dans l'axe et passer inaperçu. L'écart photos/laser (`MeshDeviation`) le verra.
public struct SymmetryCheck: Sendable, Equatable {
    /// Plan qui sépare les deux moitiés.
    public var plane: Plane
    /// Écart moyen entre les deux moitiés (mm).
    public var mean: Double
    /// 95 % de la surface est à moins de cet écart de son reflet (mm).
    public var percentile95: Double
    /// Vrai si les moitiés se ressemblent assez pour que l'écart vienne du scan et non de la forme.
    public var isSymmetric: Bool

    /// Au-delà de cette part de la diagonale de la pièce, elle n'est pas symétrique. À régler sur un essai gardé.
    public static let maxShare = 0.05

    /// Phrase à afficher, ou nil si la pièce n'est pas symétrique. Arrondi vers le haut, au dixième.
    public var message: String? {
        guard isSymmetric else { return nil }
        let v = max((percentile95 * 10).rounded(.up) / 10, 0.1)
        return "précision : au moins " + String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") + " mm"
    }

    /// Cherche le meilleur plan de symétrie debout (z vers le haut) et mesure l'écart entre les moitiés.
    /// Nil si la pièce est vide.
    public static func check(_ mesh: Mesh) -> SymmetryCheck? {
        guard let tree = TriangleTree(mesh) else { return nil }
        let points = mesh.surfacePoints(4000)
        guard !points.isEmpty else { return nil }
        let middle = MeshAlign.center(points)
        let rough = stride(from: 0, to: points.count, by: 10).map { points[$0] }

        func gap(_ plane: Plane, _ list: [Vec3]) -> (mean: Double, percentile95: Double) {
            MeshDeviation.spread(list.map { reflect($0, plane) }, tree)!
        }

        // Un plan tous les 10°, puis les trois meilleurs sont affinés.
        let starts = (0..<18).map { k -> (Plane, Double) in
            let a = Double(k) * 10 * .pi / 180
            let plane = Plane(origin: middle, normal: Vec3(cos(a), sin(a), 0))
            return (plane, gap(plane, rough).mean)
        }.sorted { $0.1 < $1.1 }

        var best: (plane: Plane, mean: Double)?
        for (start, startMean) in starts.prefix(3) {
            var candidate = (plane: start, mean: startMean)
            for _ in 0..<3 {
                let next = adjusted(candidate.plane, rough, tree)
                let mean = gap(next, rough).mean
                guard mean < candidate.mean else { break }
                candidate = (next, mean)
            }
            if candidate.mean < (best?.mean ?? .infinity) { best = candidate }
        }
        guard let plane = best?.plane else { return nil }
        let final = gap(plane, points)
        return SymmetryCheck(plane: plane, mean: final.mean, percentile95: final.percentile95,
                             isSymmetric: final.percentile95 <= mesh.size.length * maxShare)
    }

    static func reflect(_ p: Vec3, _ plane: Plane) -> Vec3 { p - plane.normal * (2 * plane.signedDistance(p)) }

    /// Pose le reflet sur la pièce, puis en déduit le plan qui envoie le mieux chaque point sur son reflet recalé.
    private static func adjusted(_ plane: Plane, _ points: [Vec3], _ tree: TriangleTree) -> Plane {
        let mirrored = points.map { reflect($0, plane) }
        let t = MeshAlign.refine(mirrored, on: tree, from: .identity, iterations: 30).transform
        // Un reflet retourne la normale : son image par le recalage donne la nouvelle, à mi-chemin.
        let normal = (plane.normal + t.rotate(plane.normal)).normalized
        let c = MeshAlign.center(points)
        return Plane(origin: (c + t.apply(reflect(c, plane))) / 2, normal: normal)
    }
}
