import Foundation

/// Verdict du contrôle qualité avant export (F-54).
public enum QualityVerdict: Sendable, Equatable {
    /// Le modèle est propre : il part tel quel.
    case ready
    /// Le modèle a été nettoyé automatiquement ; chaque note dit ce qui a été fait.
    case repaired([String])
    /// Le modèle ne peut pas partir à l'impression ; la raison dit quoi faire.
    case notPrintable(String)

    public var isPrintable: Bool {
        if case .notPrintable = self { return false }
        return true
    }

    public var title: String {
        switch self {
        case .ready: "Prêt à imprimer"
        case .repaired: "Réparé automatiquement"
        case .notPrintable: "Pas imprimable"
        }
    }
}

/// Résultat du contrôle : le modèle à exporter (nettoyé) et le verdict.
public struct QualityReport: Sendable, Equatable {
    public var mesh: Mesh
    public var verdict: QualityVerdict
}

/// Contrôle qualité d'un modèle destiné à l'impression : soudure des sommets, retrait des
/// triangles plats et des petits morceaux qui flottent, fermeture des petits trous, sens des faces.
/// Un modèle qui reste ouvert ou en « écailles » n'est jamais déclaré imprimable.
public enum MeshQuality {
    /// Un morceau qui pèse moins que cette part des triangles du plus gros est considéré comme un débris.
    public static let debrisShare = 0.02
    /// Un trou dont le bord compte au plus ce nombre de sommets est bouché automatiquement.
    public static let maxPatchedLoop = 64
    /// Volume (mm³) à partir duquel un petit morceau fermé est gardé comme pièce voulue.
    public static let minKeptVolume = 1.0

    public static func check(_ input: Mesh) -> QualityReport {
        guard !input.isEmpty else {
            return QualityReport(mesh: input, verdict: .notPrintable("Le modèle est vide : refais le scan ou la saisie."))
        }
        var notes: [String] = []
        var mesh = input.welded(tolerance: 1e-3)
        let merged = input.vertices.count - mesh.vertices.count
        if merged > 0, !input.isWatertight { notes.append("Sommets en double soudés.") }

        // Triangles plats (aire quasi nulle) : ils trompent le logiciel d'impression.
        let flatBefore = mesh.triangles.count
        let points = mesh.vertices
        mesh.triangles.removeAll { t in
            let p0 = points[t.a], p1 = points[t.b], p2 = points[t.c]
            return (p1 - p0).cross(p2 - p0).length < 1e-9
        }
        if mesh.triangles.count < flatBefore { notes.append("\(flatBefore - mesh.triangles.count) triangle(s) plat(s) retiré(s).") }

        // Morceaux isolés : on garde les vrais corps, on retire les débris (F-56).
        // Un morceau fermé qui a du volume est voulu (forme ajoutée, fixation, vis) : il reste, même petit.
        let parts = components(of: mesh)
        if parts.count > 1 {
            let biggest = parts.map(\.count).max() ?? 0
            let all = mesh.triangles
            let keep = parts.filter { part in
                if Double(part.count) >= Double(biggest) * debrisShare && part.count >= 4 { return true }
                let piece = Mesh(vertices: mesh.vertices, triangles: part.map { all[$0] }).compacted()
                return piece.isWatertight && abs(piece.signedVolume) >= minKeptVolume
            }
            let removed = parts.count - keep.count
            if removed > 0 {
                mesh = Mesh(vertices: mesh.vertices, triangles: keep.flatMap { $0.map { all[$0] } }).compacted()
                notes.append("\(removed) petit(s) morceau(x) flottant(s) retiré(s).")
            }
        }

        // Petits trous : bouchés par un éventail autour de leur centre.
        if !mesh.isWatertight {
            let loops = mesh.boundaryLoops()
            if !loops.isEmpty, loops.allSatisfy({ $0.count <= maxPatchedLoop }) {
                for loop in loops { mesh.patch(loop) }
                notes.append("\(loops.count) petit(s) trou(s) bouché(s).")
            }
        }

        guard mesh.isWatertight else {
            return QualityReport(mesh: mesh, verdict: .notPrintable(
                "La surface reste ouverte ou en écailles. Refais le scan plus près et plus lentement, ou passe par la mesure au pied à coulisse."))
        }

        // Faces tournées vers l'intérieur : on retourne le morceau entier.
        if mesh.signedVolume < 0 {
            mesh = Mesh(vertices: mesh.vertices, triangles: mesh.triangles.map(\.flipped))
            notes.append("Faces retournées vers l'extérieur.")
        }
        guard abs(mesh.signedVolume) > 1 else {
            return QualityReport(mesh: mesh, verdict: .notPrintable("Le modèle n'a presque pas de volume : il ne s'imprimera pas."))
        }
        let size = mesh.size
        guard min(size.x, size.y, size.z) >= 0.4 else {
            return QualityReport(mesh: mesh, verdict: .notPrintable("Le modèle fait moins de 0,4 mm d'épaisseur : trop fin pour la buse."))
        }
        return QualityReport(mesh: mesh, verdict: notes.isEmpty ? .ready : .repaired(notes))
    }

    /// Groupes de triangles reliés par une arête ou un sommet commun.
    static func components(of mesh: Mesh) -> [[Int]] {
        var parent = Array(0..<mesh.vertices.count)
        func find(_ x: Int) -> Int {
            var x = x
            while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }
            return x
        }
        func union(_ a: Int, _ b: Int) {
            let ra = find(a), rb = find(b)
            if ra != rb { parent[ra] = rb }
        }
        for t in mesh.triangles { union(t.a, t.b); union(t.b, t.c) }
        var groups: [Int: [Int]] = [:]
        for (i, t) in mesh.triangles.enumerated() { groups[find(t.a), default: []].append(i) }
        return groups.values.sorted { $0.count > $1.count }
    }
}

extension Mesh {
    /// Retire les sommets inutilisés et renumérote.
    func compacted() -> Mesh {
        var remap = [Int](repeating: -1, count: vertices.count)
        var verts: [Vec3] = []
        var tris: [Triangle] = []
        tris.reserveCapacity(triangles.count)
        func index(_ i: Int) -> Int {
            if remap[i] < 0 { remap[i] = verts.count; verts.append(vertices[i]) }
            return remap[i]
        }
        for t in triangles { tris.append(Triangle(index(t.a), index(t.b), index(t.c))) }
        return Mesh(vertices: verts, triangles: tris)
    }

    /// Bouche une boucle de bord (telle que renvoyée par `boundaryLoops`) par un éventail
    /// autour de son centre, dans le sens qui referme la surface.
    mutating func patch(_ loop: [Int]) {
        guard loop.count >= 3 else { return }
        let center = loop.reduce(Vec3.zero) { $0 + vertices[$1] } / Double(loop.count)
        let c = vertices.count
        vertices.append(center)
        for k in 0..<loop.count {
            let u = loop[k], v = loop[(k + 1) % loop.count]
            // La boucle parcourt le bord à l'envers des arêtes existantes : (u, v) est libre.
            triangles.append(Triangle(u, v, c))
        }
    }
}
