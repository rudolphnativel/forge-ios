import Foundation

/// Sujet détouré dans une photo, ramené à une grille : masque et couleurs.
public struct SubjectImage: Sendable, Equatable {
    public var width: Int
    public var height: Int
    /// Vrai si le pixel appartient au sujet. Rangé ligne par ligne, du haut vers le bas.
    public var mask: [Bool]
    /// Couleur de chaque pixel (même rangement).
    public var colors: [RGB]
    /// Relief mesuré au LiDAR : demi-épaisseur du sujet en chaque pixel, en pixels (nil = photo seule).
    public var relief: [Double]?
    /// Taille réelle d'un pixel (mm), connue grâce au LiDAR.
    public var pixelSize: Double?

    public init(width: Int, height: Int, mask: [Bool], colors: [RGB], relief: [Double]? = nil, pixelSize: Double? = nil) {
        self.width = width
        self.height = height
        self.mask = mask
        self.colors = colors.count == mask.count ? colors : Array(repeating: .gray, count: mask.count)
        self.relief = relief?.count == mask.count ? relief : nil
        self.pixelSize = pixelSize
    }

    /// Hauteur réelle du sujet (mm) quand le LiDAR l'a mesurée.
    public var realHeight: Double? {
        guard let pixelSize else { return nil }
        var minY = height, maxY = -1
        for y in 0..<height { for x in 0..<width where mask[y * width + x] { minY = min(minY, y); maxY = max(maxY, y) } }
        return maxY >= minY ? Double(maxY - minY + 1) * pixelSize : nil
    }

    func inside(_ x: Int, _ y: Int) -> Bool {
        x >= 0 && y >= 0 && x < width && y < height && mask[y * width + x]
    }
}

/// Réglages de la figurine tirée d'une photo.
public struct FigurineSettings: Sendable, Equatable {
    /// Hauteur de la figurine imprimée (mm).
    public var height: Double = 80
    /// Épaisseur relative : 1 = section ronde, moins = plus plat.
    public var roundness: Double = 0.8
    /// Ajoute un socle sous la figurine pour qu'elle tienne debout.
    public var base: Bool = true
    public var baseThickness: Double = 2.5

    public init() {}
}

/// Photo → figurine : le volume caché est extrapolé à partir de la silhouette.
///
/// Chaque point du sujet reçoit une épaisseur qui dépend de sa distance au bord
/// (section arrondie, comme un objet gonflé) ; la face cachée est le reflet de la face visible.
/// Les membres fins restent fins, le corps devient épais : pour un animal vu de profil,
/// on obtient une figurine pleine et imprimable, aux couleurs de la photo.
public enum ImageVolume {
    public static func figurine(from subject: SubjectImage, settings s: FigurineSettings) throws -> PaintedMesh {
        let cleaned = withoutPinches(largestComponent(subject))
        let count = cleaned.mask.filter { $0 }.count
        guard count >= 50 else { throw GeometryError.invalidSettings("sujet introuvable ou trop petit sur la photo") }

        // Taille d'un pixel en mm, d'après la hauteur du sujet dans l'image.
        var minY = cleaned.height, maxY = 0
        for y in 0..<cleaned.height {
            for x in 0..<cleaned.width where cleaned.inside(x, y) {
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        let pixel = s.height / Double(max(maxY - minY + 1, 1))

        let dist = distanceToEdge(cleaned)
        let rMax = max(dist.max() ?? 1, 1)
        let minHalf = 0.5 / pixel // demi-épaisseur minimale : 1 mm au total
        // Avec le LiDAR, la face visible suit le relief mesuré (lissé) ; sinon section arrondie.
        let relief = cleaned.relief.map { smoothed($0, cleaned, passes: 2) }
        func halfThickness(_ i: Int) -> Double {
            let d = min(dist[i], rMax)
            let round = (2 * rMax * d - d * d).squareRoot()
            if let relief {
                // Le relief mesuré ne dépasse pas deux fois la section arrondie (bruit au bord).
                return max(min(relief[i], 2 * round + 1) * s.roundness / 0.8, minHalf)
            }
            return max(round * s.roundness, minHalf)
        }

        // Sommets : un dessus et un dessous par pixel du sujet.
        let w = cleaned.width, h = cleaned.height
        var topIndex = [Int](repeating: -1, count: w * h)
        var vertices: [Vec3] = []
        for y in 0..<h {
            for x in 0..<w where cleaned.inside(x, y) {
                let i = y * w + x
                let z = halfThickness(i)
                topIndex[i] = vertices.count
                // Repère de la figurine debout : x = largeur, y = épaisseur, z = hauteur (haut de l'image en haut).
                vertices.append(Vec3(Double(x) * pixel, z * pixel, Double(maxY - y) * pixel))
                vertices.append(Vec3(Double(x) * pixel, -z * pixel, Double(maxY - y) * pixel))
            }
        }
        var mesh = Mesh(vertices: vertices, triangles: [])
        var colors: [RGB] = []

        // Carrés de 4 pixels du sujet : face avant et face arrière.
        func quadInside(_ x: Int, _ y: Int) -> Bool {
            cleaned.inside(x, y) && cleaned.inside(x + 1, y) && cleaned.inside(x, y + 1) && cleaned.inside(x + 1, y + 1)
        }
        for y in 0..<(h - 1) {
            for x in 0..<(w - 1) where quadInside(x, y) {
                let a = topIndex[y * w + x], b = topIndex[y * w + x + 1]
                let c = topIndex[(y + 1) * w + x + 1], d = topIndex[(y + 1) * w + x]
                let col = averageColor(cleaned, [(x, y), (x + 1, y), (x + 1, y + 1), (x, y + 1)])
                // Face avant (+y) : sommets pairs ; face arrière (−y) : sommets impairs, sens inverse.
                mesh.triangles.append(Triangle(a, b, c)); mesh.triangles.append(Triangle(a, c, d))
                mesh.triangles.append(Triangle(a + 1, c + 1, b + 1)); mesh.triangles.append(Triangle(a + 1, d + 1, c + 1))
                colors += [col, col, col, col]
            }
        }
        // Bord : chaque arête de carré qui n'est partagée qu'avec un seul carré reçoit une paroi.
        // Arêtes orientées dans le sens de parcours de la face avant.
        struct E: Hashable { let u: Int; let v: Int }
        var frontEdges = Set<E>()
        var edgeColor: [E: RGB] = [:]
        for (k, t) in mesh.triangles.enumerated() where t.a % 2 == 0 {
            for (u, v) in [(t.a, t.b), (t.b, t.c), (t.c, t.a)] {
                frontEdges.insert(E(u: u, v: v))
                edgeColor[E(u: u, v: v)] = colors[k]
            }
        }
        for e in frontEdges where !frontEdges.contains(E(u: e.v, v: e.u)) {
            // Paroi entre l'arête avant (u → v) et l'arête arrière correspondante.
            mesh.triangles.append(Triangle(e.v, e.u, e.u + 1))
            mesh.triangles.append(Triangle(e.v, e.u + 1, e.v + 1))
            let col = edgeColor[e] ?? .gray
            colors += [col, col]
        }

        var painted = PaintedMesh(mesh: mesh, triangleColors: colors)
        if s.base {
            painted = withBase(painted, thickness: s.baseThickness)
        }
        return painted.mapped { $0.placedOnBed() }
    }

    /// Socle arrondi sous l'empreinte de la figurine, légèrement enfoncé dans ses pieds.
    static func withBase(_ part: PaintedMesh, thickness: Double) -> PaintedMesh {
        guard let b = part.mesh.bounds else { return part }
        let size = b.max - b.min
        let w = size.x + 6, l = max(size.y + 6, 20)
        let plate = extrude(.roundedRectangle(width: w, height: l, cornerRadius: min(w, l) / 4),
                            from: b.min.z - thickness, to: b.min.z + 0.6)
            .translated(by: Vec3((b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2, 0))
        var out = part
        out.mesh.append(plate)
        out.triangleColors += Array(repeating: RGB(0.2, 0.2, 0.22), count: plate.triangles.count)
        return out
    }

    /// Moyenne 3 × 3 limitée au sujet, répétée `passes` fois.
    static func smoothed(_ values: [Double], _ img: SubjectImage, passes: Int) -> [Double] {
        var v = values
        for _ in 0..<passes {
            var out = v
            for y in 0..<img.height {
                for x in 0..<img.width where img.inside(x, y) {
                    var sum = 0.0, n = 0.0
                    for dy in -1...1 { for dx in -1...1 where img.inside(x + dx, y + dy) {
                        sum += v[(y + dy) * img.width + x + dx]; n += 1
                    } }
                    out[y * img.width + x] = sum / n
                }
            }
            v = out
        }
        return v
    }

    // MARK: Outils d'image

    /// Garde la plus grande zone d'un seul tenant (retire les miettes du détourage).
    static func largestComponent(_ img: SubjectImage) -> SubjectImage {
        let w = img.width, h = img.height
        var label = [Int](repeating: -1, count: w * h)
        var best = (id: -1, size: 0)
        var id = 0
        for start in 0..<(w * h) where img.mask[start] && label[start] < 0 {
            var stack = [start]
            label[start] = id
            var size = 0
            while let i = stack.popLast() {
                size += 1
                let x = i % w, y = i / w
                for (nx, ny) in [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)] where img.inside(nx, ny) {
                    let j = ny * w + nx
                    if label[j] < 0 { label[j] = id; stack.append(j) }
                }
            }
            if size > best.size { best = (id, size) }
            id += 1
        }
        var out = img
        out.mask = label.map { $0 == best.id && best.id >= 0 }
        return out
    }

    /// Distance de chaque pixel du sujet au bord (en pixels), transformée exacte de Felzenszwalb.
    static func distanceToEdge(_ img: SubjectImage) -> [Double] {
        let w = img.width, h = img.height
        let inf = 1e20
        var f = [Double](repeating: 0, count: w * h)
        for i in 0..<(w * h) { f[i] = img.mask[i] ? inf : 0 }
        // Colonnes puis lignes.
        for x in 0..<w {
            let col = edt1D((0..<h).map { f[$0 * w + x] })
            for y in 0..<h { f[y * w + x] = col[y] }
        }
        for y in 0..<h {
            let row = edt1D(Array(f[(y * w)..<(y * w + w)]))
            for x in 0..<w { f[y * w + x] = row[x] }
        }
        // Les pixels hors de l'image comptent comme du fond : on borne par la distance au cadre.
        var d = [Double](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                guard img.mask[i] else { continue }
                let frame = Double(min(x + 1, y + 1, w - x, h - y))
                d[i] = min(f[i].squareRoot(), frame)
            }
        }
        return d
    }

    static func edt1D(_ f: [Double]) -> [Double] {
        let n = f.count
        guard n > 1 else { return f }
        var v = [Int](repeating: 0, count: n)
        var z = [Double](repeating: 0, count: n + 1)
        var k = 0
        z[0] = -.infinity; z[1] = .infinity
        func intersection(_ q: Int, _ p: Int) -> Double {
            ((f[q] + Double(q * q)) - (f[p] + Double(p * p))) / Double(2 * q - 2 * p)
        }
        for q in 1..<n {
            var s = intersection(q, v[k])
            while s <= z[k] {
                k -= 1
                s = intersection(q, v[k])
            }
            k += 1
            v[k] = q
            z[k] = s
            z[k + 1] = .infinity
        }
        var d = [Double](repeating: 0, count: n)
        k = 0
        for q in 0..<n {
            while z[k + 1] < Double(q) { k += 1 }
            let p = v[k]
            d[q] = Double((q - p) * (q - p)) + f[p]
        }
        return d
    }

    /// Supprime les « pincements » : deux carrés du sujet qui ne se touchent que par un coin
    /// rendraient la surface non imprimable. On comble le coin manquant.
    static func withoutPinches(_ img: SubjectImage) -> SubjectImage {
        var out = img
        let w = img.width, h = img.height
        func quad(_ x: Int, _ y: Int) -> Bool {
            out.inside(x, y) && out.inside(x + 1, y) && out.inside(x, y + 1) && out.inside(x + 1, y + 1)
        }
        func fill(_ x: Int, _ y: Int) {
            for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] where x + dx < w && y + dy < h {
                out.mask[(y + dy) * w + x + dx] = true
            }
        }
        for _ in 0..<20 {
            var changed = false
            for y in 0..<max(h - 2, 0) {
                for x in 0..<max(w - 2, 0) {
                    let a = quad(x, y), b = quad(x + 1, y), c = quad(x, y + 1), d = quad(x + 1, y + 1)
                    if a && d && !b && !c { fill(x + 1, y); changed = true }
                    else if b && c && !a && !d { fill(x, y); changed = true }
                }
            }
            if !changed { break }
        }
        return out
    }

    static func averageColor(_ img: SubjectImage, _ pts: [(Int, Int)]) -> RGB {
        let sum = pts.reduce(RGB(0, 0, 0)) { $0 + img.colors[$1.1 * img.width + $1.0] }
        return sum / Double(pts.count)
    }
}
