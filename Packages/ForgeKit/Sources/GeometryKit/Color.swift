import Foundation

/// Couleur RVB, composantes de 0 à 1.
public struct RGB: Hashable, Sendable, Codable {
    public var r: Double
    public var g: Double
    public var b: Double

    public init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    public static let gray = RGB(0.78, 0.78, 0.8)

    /// « #F26B1D ».
    public var hex: String {
        func c(_ v: Double) -> String { String(format: "%02X", Int((min(max(v, 0), 1) * 255).rounded())) }
        return "#" + c(r) + c(g) + c(b)
    }

    func distanceSquared(to o: RGB) -> Double {
        // Pondération proche de la perception (le vert compte plus).
        let dr = r - o.r, dg = g - o.g, db = b - o.b
        return 0.3 * dr * dr + 0.59 * dg * dg + 0.11 * db * db
    }

    static func + (a: RGB, b: RGB) -> RGB { RGB(a.r + b.r, a.g + b.g, a.b + b.b) }
    static func / (a: RGB, s: Double) -> RGB { RGB(a.r / s, a.g / s, a.b / s) }
}

/// Pièce colorée : une couleur par triangle. Sert à l'impression multicolore.
public struct PaintedMesh: Sendable, Equatable {
    public var mesh: Mesh
    public var triangleColors: [RGB]

    public init(mesh: Mesh, triangleColors: [RGB]) {
        self.mesh = mesh
        self.triangleColors = triangleColors
    }

    /// Pièce d'une seule couleur.
    public init(mesh: Mesh, color: RGB = .gray) {
        self.init(mesh: mesh, triangleColors: Array(repeating: color, count: mesh.triangles.count))
    }

    public func mapped(_ f: (Mesh) -> Mesh) -> PaintedMesh {
        PaintedMesh(mesh: f(mesh), triangleColors: triangleColors)
    }

    /// Fusionne les sommets en double en gardant chaque couleur sur son triangle.
    public func welded(tolerance: Double = 1e-4) -> PaintedMesh {
        let w = mesh.weldedKeepingTriangles(tolerance: tolerance)
        return PaintedMesh(mesh: w.mesh, triangleColors: w.kept.map { triangleColors[$0] })
    }

    /// Ramène les couleurs à `count` filaments.
    public func quantized(to count: Int) -> MultiColorPart {
        let q = ColorQuantizer.quantize(triangleColors, count: count)
        return MultiColorPart(mesh: mesh, palette: q.palette, materialIndex: q.indices)
    }
}

/// Pièce prête pour l'impression multicolore : une palette de filaments, un filament par triangle.
public struct MultiColorPart: Sendable, Equatable {
    public var mesh: Mesh
    public var palette: [RGB]
    public var materialIndex: [Int]

    public init(mesh: Mesh, palette: [RGB], materialIndex: [Int]) {
        self.mesh = mesh
        self.palette = palette
        self.materialIndex = materialIndex
    }

    /// Part de la surface de chaque filament (0 à 1).
    public var surfaceShare: [Double] {
        var areas = [Double](repeating: 0, count: palette.count)
        for (i, t) in mesh.triangles.enumerated() {
            let p0 = mesh.vertices[t.a], p1 = mesh.vertices[t.b], p2 = mesh.vertices[t.c]
            areas[materialIndex[i]] += (p1 - p0).cross(p2 - p0).length / 2
        }
        let total = areas.reduce(0, +)
        return total > 0 ? areas.map { $0 / total } : areas
    }
}

/// Réduction des couleurs (k-moyennes) au nombre de filaments de l'imprimante.
public enum ColorQuantizer {
    public static func quantize(_ colors: [RGB], count k: Int, iterations: Int = 12) -> (palette: [RGB], indices: [Int]) {
        guard !colors.isEmpty else { return ([], []) }
        // Échantillon pour aller vite sur les gros maillages.
        let stride = max(1, colors.count / 20_000)
        let sample = Swift.stride(from: 0, to: colors.count, by: stride).map { colors[$0] }
        let k = max(1, min(k, Set(sample).count))

        // Départ « le plus éloigné » : déterministe, couvre bien les couleurs franches.
        var centers = [sample.reduce(RGB(0, 0, 0), +) / Double(sample.count)]
        while centers.count < k {
            var best = sample[0], bestD = -1.0
            for c in sample {
                let d = centers.map { c.distanceSquared(to: $0) }.min() ?? 0
                if d > bestD { bestD = d; best = c }
            }
            centers.append(best)
        }
        for _ in 0..<iterations {
            var sums = [RGB](repeating: RGB(0, 0, 0), count: k)
            var counts = [Int](repeating: 0, count: k)
            for c in sample {
                let i = nearest(c, centers)
                sums[i] = sums[i] + c
                counts[i] += 1
            }
            for i in 0..<k where counts[i] > 0 { centers[i] = sums[i] / Double(counts[i]) }
        }
        let indices = colors.map { nearest($0, centers) }
        // Retire les couleurs inutilisées et renumérote.
        let used = Array(Set(indices)).sorted()
        let remap = Dictionary(uniqueKeysWithValues: used.enumerated().map { ($1, $0) })
        return (used.map { centers[$0] }, indices.map { remap[$0]! })
    }

    static func nearest(_ c: RGB, _ centers: [RGB]) -> Int {
        var best = 0, bestD = Double.infinity
        for (i, p) in centers.enumerated() {
            let d = c.distanceSquared(to: p)
            if d < bestD { bestD = d; best = i }
        }
        return best
    }
}

extension MeshExporter {
    /// 3MF multicolore : une matière de base par filament, attribuée à chaque triangle.
    /// Bambu Studio, OrcaSlicer et PrusaSlicer proposent alors d'associer chaque couleur à un filament.
    public static func threeMF(_ part: MultiColorPart, name: String = "Forge") -> Data {
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/>
        </Types>
        """
        let rels = """
        <?xml version="1.0" encoding="UTF-8"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Target="/3D/3dmodel.model" Id="rel0" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/>
        </Relationships>
        """
        var model = """
        <?xml version="1.0" encoding="UTF-8"?>
        <model unit="millimeter" xml:lang="fr-FR" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">
        <metadata name="Title">\(xmlEscape(name))</metadata>
        <metadata name="Application">Forge</metadata>
        <resources>
        <basematerials id="1">

        """
        for (i, c) in part.palette.enumerated() {
            model += "<base name=\"Filament \(i + 1)\" displaycolor=\"\(c.hex)\"/>\n"
        }
        model += "</basematerials>\n<object id=\"2\" type=\"model\" pid=\"1\" pindex=\"0\">\n<mesh>\n<vertices>\n"
        for v in part.mesh.vertices {
            model += "<vertex x=\"\(fmt(v.x))\" y=\"\(fmt(v.y))\" z=\"\(fmt(v.z))\"/>\n"
        }
        model += "</vertices>\n<triangles>\n"
        for (i, t) in part.mesh.triangles.enumerated() {
            model += "<triangle v1=\"\(t.a)\" v2=\"\(t.b)\" v3=\"\(t.c)\" pid=\"1\" p1=\"\(part.materialIndex[i])\"/>\n"
        }
        model += """
        </triangles>
        </mesh>
        </object>
        </resources>
        <build>
        <item objectid="2"/>
        </build>
        </model>
        """
        return ZipWriter.archive([
            ("[Content_Types].xml", Data(contentTypes.utf8)),
            ("_rels/.rels", Data(rels.utf8)),
            ("3D/3dmodel.model", Data(model.utf8)),
        ])
    }

    /// OBJ + MTL dans une archive ZIP : une matière par filament (import couleur de Bambu Studio).
    public static func coloredOBJArchive(_ part: MultiColorPart, name: String = "forge") -> Data {
        let base = name.replacingOccurrences(of: " ", with: "_")
        var mtl = "# Forge\n"
        for (i, c) in part.palette.enumerated() {
            mtl += "newmtl filament\(i + 1)\nKd \(fmt(c.r)) \(fmt(c.g)) \(fmt(c.b))\n\n"
        }
        var obj = "# Forge\nmtllib \(base).mtl\n"
        for v in part.mesh.vertices { obj += "v \(fmt(v.x)) \(fmt(v.y)) \(fmt(v.z))\n" }
        // Triangles regroupés par filament.
        for m in part.palette.indices {
            obj += "usemtl filament\(m + 1)\n"
            for (i, t) in part.mesh.triangles.enumerated() where part.materialIndex[i] == m {
                obj += "f \(t.a + 1) \(t.b + 1) \(t.c + 1)\n"
            }
        }
        return ZipWriter.archive([
            ("\(base).obj", Data(obj.utf8)),
            ("\(base).mtl", Data(mtl.utf8)),
        ])
    }
}
