import Foundation

// MARK: - Standards (F-15)

/// Goulots de bouteille normalisés : on ne scanne jamais un filet, on reconnaît le goulot à deux mesures.
public struct BottleNeck: Sendable, Equatable, Identifiable {
    public var id: String { name }
    public var name: String
    /// Diamètre extérieur au sommet du filet (mm).
    public var threadDiameter: Double
    /// Diamètre au fond du filet (mm).
    public var rootDiameter: Double
    /// Pas du filet (mm par tour).
    public var pitch: Double
    /// Hauteur filetée utile (mm).
    public var threadHeight: Double
    /// Nombre de tours du filet.
    public var turns: Double

    /// Valeurs publiques des normes de bouchage (hypothèse : à vérifier au pied à coulisse sur la bouteille).
    public static let all: [BottleNeck] = [
        BottleNeck(name: "PCO 1881 (eau gazeuse, soda, 28 mm)", threadDiameter: 27.4, rootDiameter: 25.1, pitch: 2.7, threadHeight: 11.0, turns: 2.5),
        BottleNeck(name: "PCO 1810 (ancien soda, 28 mm)", threadDiameter: 27.4, rootDiameter: 25.1, pitch: 3.2, threadHeight: 13.0, turns: 2.75),
        BottleNeck(name: "38 mm (jus, lait)", threadDiameter: 37.7, rootDiameter: 35.5, pitch: 3.2, threadHeight: 11.0, turns: 2.0),
    ]

    /// Reconnaît le goulot le plus proche de deux mesures au pied à coulisse ; `nil` si rien n'est assez proche.
    public static func match(threadDiameter d: Double, pitch p: Double? = nil) -> BottleNeck? {
        let candidates = all.filter { abs($0.threadDiameter - d) <= 0.8 }
        guard !candidates.isEmpty else { return nil }
        guard let p else { return candidates.first }
        return candidates.min { abs($0.pitch - p) < abs($1.pitch - p) }
    }
}

/// Petites pièces du commerce : « n'imprime pas, ça existe en magasin ».
public enum StoreBoughtAdvice {
    /// Vis métriques : on n'imprime jamais un filet sous M6.
    public static let metricScrews: [Double] = [2, 2.5, 3, 4, 5, 6, 8, 10]
    /// Rondelles plates courantes : intérieur → extérieur (mm).
    public static let washers: [(inner: Double, outer: Double)] = [(3.2, 7), (4.3, 9), (5.3, 10), (6.4, 12), (8.4, 16), (10.5, 20)]

    /// Conseil si la pièce décrite existe toute faite en magasin.
    public static func advice(forScrewDiameter d: Double) -> String? {
        guard let m = metricScrews.min(by: { abs($0 - d) < abs($1 - d) }), abs(m - d) <= 0.3 else { return nil }
        if m < 6 {
            return "N'imprime pas : c'est une vis M\(format(m)) du commerce. Un filet imprimé aussi fin ne tiendrait pas. Si la pièce doit recevoir la vis, Forge prévoit un trou pour vis auto-taraudeuse ou un insert en laiton."
        }
        return "Une vis M\(format(m)) du commerce sera plus solide qu'une vis imprimée. Achète-la en quincaillerie."
    }

    public static func advice(forWasherInner inner: Double, outer: Double) -> String? {
        guard washers.contains(where: { abs($0.inner - inner) <= 0.3 && abs($0.outer - outer) <= 0.6 }) else { return nil }
        return "N'imprime pas : c'est une rondelle standard (\(format(inner)) × \(format(outer)) mm), quelques centimes en quincaillerie."
    }

    static func format(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }
}

// MARK: - Ajouter à un objet (F-13)

public enum AddOns {
    /// Bouchon vissé pour un goulot normalisé : coque (paroi + dessus) et filet intérieur en hélice.
    /// Le bouchon s'imprime à l'envers, dessus sur le plateau.
    public static func screwCap(for neck: BottleNeck, clearance: Double = 0.3, wall: Double = 1.6, top: Double = 2.0) -> Mesh {
        let innerD = neck.threadDiameter + 2 * clearance
        let outerD = innerD + 2 * wall
        let height = neck.threadHeight + top + 1
        let segments = 96
        var cap = tube(outer: .circle(diameter: outerD, segments: segments),
                       inner: .circle(diameter: innerD, segments: segments),
                       from: top, to: height)
        // Dessus : il entre de 0,5 mm dans la paroi pour former un seul volume au tranchage,
        // sans sommet commun avec elle (deux corps fermés qui se recouvrent).
        cap.append(extrude(.circle(diameter: outerD, segments: segments), from: 0, to: top + 0.5))
        // Stries de préhension à l'extérieur.
        for k in 0..<24 {
            let a = Double(k) / 24 * 2 * .pi
            let r = outerD / 2
            cap.append(extrude(.roundedRectangle(width: 1.2, height: 1.2, cornerRadius: 0.2), from: 0, to: height)
                .mapped { p in Vec3(p.x * cos(a) - p.y * sin(a) + r * cos(a), p.x * sin(a) + p.y * cos(a) + r * sin(a), p.z) })
        }
        // Filet : profil triangulaire balayé en hélice, collé à l'intérieur de la paroi.
        let depth = (neck.threadDiameter - neck.rootDiameter) / 2
        cap.append(helicalRib(radius: innerD / 2 + 0.2, depth: depth, width: neck.pitch * 0.45,
                              pitch: neck.pitch, turns: neck.turns, startZ: top + 1.2))
        return cap
    }

    /// Nervure en hélice tournée vers l'axe : un tube de section triangulaire, fermé aux deux bouts.
    static func helicalRib(radius: Double, depth: Double, width: Double, pitch: Double, turns: Double, startZ: Double) -> Mesh {
        let steps = max(24, Int(turns * 72))
        var m = Mesh()
        // Section : base contre la paroi (rayon `radius`), pointe vers l'axe.
        for s in 0...steps {
            let t = Double(s) / Double(steps)
            let a = t * turns * 2 * .pi
            let z = startZ + t * turns * pitch
            let dir = Vec3(cos(a), sin(a), 0)
            m.vertices.append(dir * radius + Vec3(0, 0, z - width / 2))
            m.vertices.append(dir * radius + Vec3(0, 0, z + width / 2))
            m.vertices.append(dir * (radius - depth - 0.2) + Vec3(0, 0, z))
        }
        for s in 0..<steps {
            let i = s * 3, j = (s + 1) * 3
            // Trois faces de la section qui avancent : base (paroi), flanc haut, flanc bas.
            for (u, v) in [(0, 1), (1, 2), (2, 0)] {
                m.triangles.append(Triangle(i + u, j + u, j + v))
                m.triangles.append(Triangle(i + u, j + v, i + v))
            }
        }
        // Bouts fermés.
        m.triangles.append(Triangle(0, 1, 2))
        let e = steps * 3
        m.triangles.append(Triangle(e, e + 2, e + 1))
        if m.signedVolume < 0 { m = Mesh(vertices: m.vertices, triangles: m.triangles.map(\.flipped)) }
        return m
    }

    /// Pince de paquet (chips, café) : deux barres serrées qui pincent le paquet roulé, reliées par une
    /// boucle qui fait ressort. Il suffit de la largeur du paquet.
    public static func bagClip(bagWidth: Double, thickness: Double = 4, height: Double = 10) -> Mesh {
        let length = bagWidth + 10
        let gap = 0.6 // fente serrée : le paquet replié s'y coince
        var m = Mesh()
        // Barre basse et barre haute.
        m.append(extrude(.roundedRectangle(width: length, height: thickness, cornerRadius: 1), from: 0, to: height)
            .translated(by: Vec3(length / 2, 0, 0)))
        m.append(extrude(.roundedRectangle(width: length, height: thickness, cornerRadius: 1), from: 0, to: height)
            .translated(by: Vec3(length / 2, thickness + gap, 0)))
        // Boucle ressort au bout : un anneau qui chevauche les deux barres.
        let loopD = 2 * thickness + gap + 6
        m.append(tube(outer: .circle(diameter: loopD, segments: 48),
                      inner: .circle(diameter: loopD - 2 * 1.6, segments: 48),
                      from: 0, to: height)
            .translated(by: Vec3(-loopD / 2 + 2, (thickness + gap) / 2, 0)))
        return m
    }
}

// MARK: - Carénage en écailles (F-14)

/// Un segment de robot à habiller : sa longueur, son diamètre, et le débattement de l'articulation au bout.
public struct LimbSegment: Sendable, Equatable {
    public var length: Double
    public var diameter: Double
    /// Angle maximal de l'articulation en bout de segment (degrés).
    public var jointAngle: Double
    public init(length: Double, diameter: Double, jointAngle: Double) {
        self.length = length; self.diameter = diameter; self.jointAngle = jointAngle
    }
}

public enum Fairing {
    /// Marge autour du mouvement (spécialiste : 3 mm, le scan est trop imprécis pour le volume balayé).
    public static let margin = 3.0
    public static let shell = 1.6
    public static let overlap = 4.0

    /// Longueur laissée libre près de l'articulation pour qu'elle tourne sans toucher la coque.
    public static func freeLength(for s: LimbSegment) -> Double {
        let r = s.diameter / 2 + margin + shell
        return margin + r * sin(min(s.jointAngle, 170) * .pi / 360)
    }

    /// Écailles en demi-coquille autour du segment : elles se chevauchent de 4 mm et s'arrêtent
    /// avant l'articulation. Chaque écaille est une pièce fermée, imprimée à part.
    public static func scales(for s: LimbSegment, count: Int = 3) -> [Mesh] {
        let usable = s.length - freeLength(for: s)
        guard usable > 10, count > 0 else { return [] }
        let step = usable / Double(count)
        let inner = s.diameter / 2 + margin
        return (0..<count).map { i in
            let z0 = Double(i) * step
            let z1 = min(usable, z0 + step + overlap)
            // Chaque écaille est un peu plus large que la précédente pour glisser dessus.
            let r = inner + Double(i) * (shell + 0.3)
            return halfShell(innerRadius: r, thickness: shell, from: z0, to: z1)
        }
    }

    /// Demi-cylindre creux (180°), fermé.
    static func halfShell(innerRadius r: Double, thickness t: Double, from z0: Double, to z1: Double, segments: Int = 32) -> Mesh {
        var pts: [Vec2] = []
        for k in 0...segments {
            let a = Double(k) / Double(segments) * .pi
            pts.append(Vec2((r + t) * cos(a), (r + t) * sin(a)))
        }
        for k in (0...segments).reversed() {
            let a = Double(k) / Double(segments) * .pi
            pts.append(Vec2(r * cos(a), r * sin(a)))
        }
        return extrude(Contour(pts), from: z0, to: z1)
    }
}
