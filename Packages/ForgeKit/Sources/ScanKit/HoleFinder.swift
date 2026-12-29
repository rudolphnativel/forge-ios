import Foundation
import GeometryKit

/// Carte de profondeur du LiDAR, en millimètres, avec les paramètres de la caméra
/// ramenés à la taille de la carte. Repère de la caméra ARKit : x à droite, y en haut, z vers l'arrière.
///
/// Calcul pur (sans ARKit) : testé avec des cartes simulées.
struct DepthMap: Sendable {
    let width: Int
    let height: Int
    /// Profondeur par pixel, ligne par ligne ; 0 ou non fini = pas de mesure.
    let values: [Float]
    let fx: Double, fy: Double, cx: Double, cy: Double

    /// Direction visée par un point de la carte, pour une profondeur de 1 (centre d'un pixel = i + 0,5).
    func ray(_ x: Double, _ y: Double) -> Vec3 {
        Vec3((x - cx) / fx, -(y - cy) / fy, -1)
    }

    func depth(_ i: Int, _ j: Int) -> Double? {
        guard i >= 0, j >= 0, i < width, j < height else { return nil }
        let d = Double(values[j * width + i])
        return d.isFinite && d > 50 && d < 5000 ? d : nil
    }

    func point(_ i: Int, _ j: Int) -> Vec3? {
        depth(i, j).map { ray(Double(i) + 0.5, Double(j) + 0.5) * $0 }
    }

    /// Point du plan vu à cet endroit de la carte.
    func onPlane(_ x: Double, _ y: Double, _ plane: Plane) -> Vec3? {
        let r = ray(x, y)
        let k = r.dot(plane.normal)
        guard abs(k) > 1e-6 else { return nil }
        let t = plane.origin.dot(plane.normal) / k
        return t > 0 ? r * t : nil
    }

    /// Enfoncement du pixel derrière le plan (mm), positif dans le trou ; nil sans mesure.
    func behind(_ i: Int, _ j: Int, _ plane: Plane) -> Double? {
        guard let d = depth(i, j) else { return nil }
        let n = plane.normal
        let k = (Double(i) + 0.5 - cx) / fx * n.x - (Double(j) + 0.5 - cy) / fy * n.y - n.z
        return plane.origin.dot(n) - d * k
    }
}

/// Forme devinée d'un trou.
enum HoleShape: Sendable, Equatable {
    case circle(diameter: Double)
    case oblong(width: Double, height: Double)
    case rectangle(width: Double, height: Double)
    case free
}

/// Contour proposé, avec ses points à tirer.
struct HoleProposal: Sendable, Equatable {
    var plane: Plane
    /// Contour détaillé dans le plan (mm), sens trigonométrique.
    var contour: Contour
    /// Indices, dans le contour, des points que l'utilisateur peut tirer.
    var handles: [Int]
    var shape: HoleShape
    /// Incertitude estimée du bord (mm), jamais nulle : le LiDAR ne donne pas une cote.
    var uncertainty: Double

    var handlePoints: [Vec3] { handles.map { plane.lift(contour.points[$0]) } }
    var center: Vec3 { plane.lift(contour.centroid) }

    /// Même contour dans un autre repère (caméra → monde).
    func mapped(point: (Vec3) -> Vec3, direction: (Vec3) -> Vec3) -> HoleProposal {
        var out = self
        out.plane = Plane(origin: point(plane.origin), normal: direction(plane.normal))
        out.contour = Contour(contour.points.map { out.plane.project(point(plane.lift($0))) })
        return out
    }

    /// Déplace un point ; le contour suit entre les deux points voisins, sans bouger ailleurs.
    mutating func moveHandle(_ k: Int, to target: Vec2) {
        guard handles.indices.contains(k), handles.count >= 3 else { return }
        let n = contour.count
        let at = handles[k]
        let delta = target - contour.points[at]
        let original = contour.points
        for (step, limit) in [(1, handles[(k + 1) % handles.count]), (n - 1, handles[(k + handles.count - 1) % handles.count])] {
            var path = [at]
            var lengths = [0.0]
            while path[path.count - 1] != limit, path.count <= n {
                let i = path[path.count - 1], next = (i + step) % n
                lengths.append(lengths[lengths.count - 1] + original[i].distance(to: original[next]))
                path.append(next)
            }
            let total = max(lengths[lengths.count - 1], 1e-9)
            for (i, l) in zip(path, lengths).dropFirst() {
                contour.points[i] = original[i] + delta * (1 - l / total)
            }
        }
        contour.points[at] = target
        shape = .free
    }
}

/// Trouve le bord d'un trou dans la carte de profondeur : le plan qui l'entoure, puis la ligne
/// où la profondeur « tombe » derrière ce plan.
enum HoleFinder {
    /// En dessous, le creux se confond avec le bruit du LiDAR (mm).
    static let minimumDepth = 4.0
    /// Enfoncement maximal où l'on place le bord : plus bas, on suivrait la paroi d'un trou vu de biais (mm).
    static let maximumLevel = 5.0

    /// Contour du trou visé, dans le repère de la caméra.
    static func find(in map: DepthMap, at x: Double, _ y: Double) -> HoleProposal? {
        for radius in [24, 48, 90] {
            if let p = find(in: map, at: x, y, radius: radius) { return p }
        }
        return nil
    }

    private static func find(in map: DepthMap, at x: Double, _ y: Double, radius: Int) -> HoleProposal? {
        let si = Int(x), sj = Int(y)
        guard let plane = frontPlane(map, si, sj, radius: radius, aimed: true) else { return nil }
        guard let first = component(map, plane, si, sj, radius: radius, level: minimumDepth) else { return nil }
        let level = edgeLevel(first.compactMap { map.behind($0 % map.width, $0 / map.width, plane) })
        guard let inside = component(map, plane, si, sj, radius: radius, level: level), inside.count >= 16 else { return nil }
        let line = boundary(map, plane, inside, level: level)
        guard line.count >= 12, isSurrounded(map, plane, line) else { return nil }

        let raw = Contour(line.compactMap { map.onPlane($0.x, $0.y, plane) }.map(plane.project)).counterClockwise
        guard raw.count == line.count, raw.equivalentDiameter >= 8, raw.equivalentDiameter <= 400 else { return nil }
        let pixel = (map.depth(si, sj) ?? plane.origin.length) / map.fx
        let fit = ShapeFit.best(for: raw)
        let contour = fit.contour
        return HoleProposal(plane: plane, contour: contour, handles: handleIndices(contour, count: 12), shape: fit.shape,
                            uncertainty: max(1, pixel, fit.error))
    }

    /// Bord le plus proche d'un point touché, à moins de `reach` mm. Le plan est cherché autour du doigt s'il n'est pas connu.
    static func snap(in map: DepthMap, at x: Double, _ y: Double, plane known: Plane? = nil, reach: Double = 10) -> Vec3? {
        let ci = Int(x), cj = Int(y)
        guard let plane = known ?? frontPlane(map, ci, cj, radius: 14, aimed: false),
              let touched = map.onPlane(x, y, plane) else { return nil }
        let pixel = -touched.z / map.fx
        let r = min(max(Int((reach / pixel).rounded(.up)), 4), 20)
        var deep: [Double] = []
        for j in (cj - r)...(cj + r) {
            for i in (ci - r)...(ci + r) {
                if let s = map.behind(i, j, plane), s > minimumDepth { deep.append(s) }
            }
        }
        guard deep.count >= 4 else { return nil }
        let level = edgeLevel(deep)
        func f(_ i: Int, _ j: Int) -> Double? {
            guard i >= 0, j >= 0, i < map.width, j < map.height else { return nil }
            return field(map.behind(i, j, plane), level)
        }
        var best: (point: Vec3, distance: Double)?
        for j in (cj - r)...(cj + r) {
            for i in (ci - r)...(ci + r) {
                guard let a = f(i, j) else { continue }
                for (di, dj) in [(1, 0), (0, 1)] {
                    guard let b = f(i + di, j + dj), (a > 0) != (b > 0) else { continue }
                    let t = a / (a - b)
                    guard let p = map.onPlane(Double(i) + 0.5 + Double(di) * t, Double(j) + 0.5 + Double(dj) * t, plane) else { continue }
                    let d = p.distance(to: touched)
                    if d <= reach, d < best?.distance ?? .infinity { best = (p, d) }
                }
            }
        }
        return best?.point
    }

    // MARK: Étapes

    /// Hauteur où l'on place le bord : à mi-chute, sans descendre trop bas le long de la paroi.
    private static func edgeLevel(_ depths: [Double]) -> Double {
        let s = depths.sorted()
        guard !s.isEmpty else { return minimumDepth / 2 }
        return min(max(s[s.count * 7 / 10] / 2, minimumDepth / 2), maximumLevel)
    }

    /// Champ positif dans le trou, négatif sur la plaque. Il est borné pour qu'une chute franche
    /// entre deux pixels place le bord au milieu ; un pixel sans mesure compte comme un trou.
    private static func field(_ behind: Double?, _ level: Double) -> Double {
        let v = min(max(behind ?? 2 * level, 0), 2 * level) - level
        return v == 0 ? 1e-9 : v
    }

    /// Plan de la surface qui entoure le trou (tirages au hasard répétables, puis moindres carrés).
    private static func frontPlane(_ map: DepthMap, _ ci: Int, _ cj: Int, radius: Int, aimed: Bool) -> Plane? {
        let step = max(1, radius / 14)
        var points: [Vec3] = []
        for j in stride(from: cj - radius, through: cj + radius, by: step) {
            for i in stride(from: ci - radius, through: ci + radius, by: step) {
                let di = i - ci, dj = j - cj
                if di * di + dj * dj <= radius * radius, let p = map.point(i, j) { points.append(p) }
            }
        }
        guard points.count >= 40 else { return nil }
        // Fond visé : médiane de quelques pixels, pour ne pas dépendre d'un seul.
        var around: [Vec3] = []
        if aimed {
            for j in (cj - 1)...(cj + 1) { for i in (ci - 1)...(ci + 1) { if let p = map.point(i, j) { around.append(p) } } }
        }
        let seed = around.sorted { $0.z < $1.z }.dropFirst(around.count / 2).first
        let tolerance = max(1.5, -points[points.count / 2].z * 0.006)

        var random = Repeatable(state: 0x9E37)
        var best: (plane: Plane, inliers: Int)?
        for _ in 0..<90 {
            let a = points[random.next(points.count)], b = points[random.next(points.count)], c = points[random.next(points.count)]
            let n = (b - a).cross(c - a)
            guard n.length > 20 else { continue }
            var plane = Plane(origin: a, normal: n)
            if plane.normal.dot(a) > 0 { plane.normal = -plane.normal } // vers la caméra
            guard plane.normal.z > 0.3 else { continue } // surface vue de trop biais
            if let seed, -plane.signedDistance(seed) < minimumDepth { continue }
            var inliers = 0, front = 0, back = 0
            for p in points {
                let s = plane.signedDistance(p)
                if abs(s) < tolerance { inliers += 1 } else if s > 2 * tolerance { front += 1 } else if s < -minimumDepth { back += 1 }
            }
            if !aimed, front * 10 > points.count || back * 10 < points.count { continue }
            if inliers > best?.inliers ?? 0 { best = (plane, inliers) }
        }
        guard var plane = best?.plane, let count = best?.inliers, count * 100 >= points.count * (aimed ? 35 : 20) else { return nil }
        for _ in 0..<2 {
            guard let better = Plane.fit(points.filter { abs(plane.signedDistance($0)) < tolerance }, towards: .zero) else { return nil }
            plane = better
        }
        if let seed, -plane.signedDistance(seed) < minimumDepth { return nil }
        return plane
    }

    /// Pixels du trou reliés au point visé ; nil si le trou déborde de la zone ou de l'image.
    private static func component(_ map: DepthMap, _ plane: Plane, _ si: Int, _ sj: Int, radius: Int, level: Double) -> Set<Int>? {
        func inside(_ i: Int, _ j: Int) -> Bool { map.behind(i, j, plane).map { $0 > level } ?? true }
        guard si > 0, sj > 0, si < map.width - 1, sj < map.height - 1, inside(si, sj) else { return nil }
        var seen: Set<Int> = [sj * map.width + si]
        var stack = [(si, sj)]
        while let (i, j) = stack.popLast() {
            for (a, b) in [(i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)] where inside(a, b) {
                guard a > 0, b > 0, a < map.width - 1, b < map.height - 1, abs(a - si) < radius, abs(b - sj) < radius else { return nil }
                if seen.insert(b * map.width + a).inserted { stack.append((a, b)) }
            }
        }
        return seen
    }

    /// Ligne du bord, au pixel près et mieux (marching squares), dans le repère de la carte.
    private static func boundary(_ map: DepthMap, _ plane: Plane, _ inside: Set<Int>, level: Double) -> [Vec2] {
        let w = map.width
        let xs = inside.map { $0 % w }, ys = inside.map { $0 / w }
        guard let x0 = xs.min(), let x1 = xs.max(), let y0 = ys.min(), let y1 = ys.max() else { return [] }
        func f(_ i: Int, _ j: Int) -> Double {
            let v = field(map.behind(i, j, plane), level)
            return inside.contains(j * w + i) ? max(v, 1e-9) : (v > 0 ? -level : v)
        }
        // Une arête de la grille : son premier pixel, et son sens (0 horizontal, 1 vertical).
        func key(_ i: Int, _ j: Int, _ d: Int) -> Int { (j * w + i) * 2 + d }
        var links: [Int: [Int]] = [:]
        var crossing: [Int: Vec2] = [:]
        func link(_ a: Int, _ b: Int) { links[a, default: []].append(b); links[b, default: []].append(a) }
        for j in (y0 - 1)...y1 {
            for i in (x0 - 1)...x1 {
                let c = [f(i, j), f(i + 1, j), f(i + 1, j + 1), f(i, j + 1)]
                let e = [key(i, j, 0), key(i + 1, j, 1), key(i, j + 1, 0), key(i, j, 1)]
                let x = Double(i) + 0.5, y = Double(j) + 0.5
                let corner = [Vec2(x, y), Vec2(x + 1, y), Vec2(x + 1, y + 1), Vec2(x, y + 1)]
                var cut: [Int] = []
                for k in 0..<4 where (c[k] > 0) != (c[(k + 1) % 4] > 0) {
                    let a = c[k], b = c[(k + 1) % 4]
                    crossing[e[k]] = corner[k] + (corner[(k + 1) % 4] - corner[k]) * (a / (a - b))
                    cut.append(e[k])
                }
                if cut.count == 2 {
                    link(cut[0], cut[1])
                } else if cut.count == 4 {
                    // Deux coins opposés : la moyenne dit s'ils sont reliés.
                    if (c.reduce(0, +) > 0) == (c[0] > 0) { link(e[0], e[1]); link(e[2], e[3]) } else { link(e[3], e[0]); link(e[1], e[2]) }
                }
            }
        }
        // Plusieurs boucles possibles (un îlot dans le trou) : on garde la plus grande.
        var best: [Vec2] = [], bestArea = 0.0
        var used: Set<Int> = []
        for start in links.keys.sorted() where !used.contains(start) {
            var loop: [Vec2] = []
            var current: Int? = start
            while let k = current {
                used.insert(k)
                if let p = crossing[k] { loop.append(p) }
                current = links[k]?.first { !used.contains($0) }
            }
            let area = Contour(loop).area
            if area > bestArea { best = loop; bestArea = area }
        }
        return best
    }

    /// Vrai si la surface continue tout autour du bord : sinon c'est le bord d'un objet, pas un trou.
    private static func isSurrounded(_ map: DepthMap, _ plane: Plane, _ line: [Vec2]) -> Bool {
        let c = Contour(line)
        let ring = c.resampled(count: 48).offset(by: 3.5).points
        let near = ring.filter { p in
            guard let s = map.behind(Int(p.x), Int(p.y), plane) else { return false }
            return abs(s) < minimumDepth
        }
        return near.count * 100 >= ring.count * 85
    }

    /// Points à tirer, répartis à égale distance le long du contour.
    static func handleIndices(_ contour: Contour, count: Int) -> [Int] {
        let total = contour.perimeter
        guard contour.count > count, total > 0 else { return Array(0..<contour.count) }
        var out: [Int] = []
        var length = 0.0
        for i in 0..<contour.count {
            if out.count < count, length >= Double(out.count) * total / Double(count) - 1e-9 { out.append(i) }
            length += contour.points[i].distance(to: contour.points[(i + 1) % contour.count])
        }
        return out
    }

    /// Tirage répétable : la même image donne toujours le même contour.
    private struct Repeatable {
        var state: UInt64
        mutating func next(_ n: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(n))
        }
    }
}

/// Reconnaît un trou rond, oblong ou rectangulaire dans un contour relevé.
enum ShapeFit {
    static func best(for raw: Contour) -> (shape: HoleShape, contour: Contour, error: Double) {
        let pts = raw.points
        let box = fitBox(pts)
        let small = 2 * min(box.a, box.b), large = 2 * max(box.a, box.b)
        let boxError = box.error(pts)

        let circle = fitCircle(pts)
        if large < small * 1.15, circle.error <= max(0.8, circle.diameter * 0.03), boxError > circle.error * 0.6 {
            return (.circle(diameter: circle.diameter), Contour.circle(diameter: circle.diameter).translated(by: circle.center), circle.error)
        }
        guard boxError <= max(0.8, small * 0.03) else {
            let free = raw.smoothedLaplacian(iterations: 2).resampled(count: 96)
            return (.free, free, 1)
        }
        let shape: HoleShape = large >= small * 1.15 && box.r >= 0.8 * small / 2
            ? .oblong(width: large, height: small) : .rectangle(width: large, height: small)
        let outline = Contour.roundedRectangle(width: 2 * box.a, height: 2 * box.b, cornerRadius: box.r)
        let c = cos(box.angle), s = sin(box.angle)
        let placed = Contour(outline.points.map { Vec2(box.x + c * $0.x - s * $0.y, box.y + s * $0.x + c * $0.y) })
        return (shape, subdivided(placed, maximum: 3), boxError)
    }

    /// Cercle des moindres carrés.
    static func fitCircle(_ pts: [Vec2]) -> (center: Vec2, diameter: Double, error: Double) {
        var center = Contour(pts).centroid
        var r = 0.0
        for _ in 0..<30 {
            var shift = Vec2.zero
            r = pts.reduce(0) { $0 + $1.distance(to: center) } / Double(pts.count)
            for p in pts { shift = shift + (p - center).normalized * (p.distance(to: center) - r) }
            center = center + shift * (2 / Double(pts.count))
        }
        let e = pts.reduce(0) { $0 + pow($1.distance(to: center) - r, 2) } / Double(pts.count)
        return (center, 2 * r, e.squareRoot())
    }

    /// Rectangle à coins arrondis : demi-côtés a et b, rayon r, centre et angle.
    struct Box {
        var x: Double, y: Double, angle: Double, a: Double, b: Double, r: Double

        func error(_ pts: [Vec2]) -> Double {
            let c = cos(angle), s = sin(angle)
            var sum = 0.0
            for p in pts {
                let dx = p.x - x, dy = p.y - y
                let qx = abs(c * dx + s * dy) - a + r, qy = abs(c * dy - s * dx) - b + r
                let out = (pow(max(qx, 0), 2) + pow(max(qy, 0), 2)).squareRoot()
                sum += pow(out + min(max(qx, qy), 0) - r, 2)
            }
            return (sum / Double(pts.count)).squareRoot()
        }
    }

    static func fitBox(_ pts: [Vec2]) -> Box {
        // Départ : le plus petit rectangle qui contient tout.
        var best = Box(x: 0, y: 0, angle: 0, a: 1, b: 1, r: 0), bestArea = Double.infinity
        for k in 0..<45 {
            let angle = Double(k) * .pi / 90, c = cos(angle), s = sin(angle)
            let u = pts.map { c * $0.x + s * $0.y }, v = pts.map { c * $0.y - s * $0.x }
            guard let u0 = u.min(), let u1 = u.max(), let v0 = v.min(), let v1 = v.max(), (u1 - u0) * (v1 - v0) < bestArea else { continue }
            bestArea = (u1 - u0) * (v1 - v0)
            let mu = (u0 + u1) / 2, mv = (v0 + v1) / 2
            best = Box(x: c * mu - s * mv, y: s * mu + c * mv, angle: angle, a: (u1 - u0) / 2, b: (v1 - v0) / 2, r: 0)
        }
        best.r = min(best.a, best.b) / 2
        // Puis on affine chaque valeur, à pas de plus en plus fins.
        var error = best.error(pts)
        var step = max(best.a, best.b) / 8
        while step > 0.02 {
            var improved = false
            for k in 0..<6 {
                for sign in [1.0, -1.0] {
                    var t = best
                    switch k {
                    case 0: t.x += sign * step
                    case 1: t.y += sign * step
                    case 2: t.angle += sign * step / max(t.a, t.b)
                    case 3: t.a += sign * step
                    case 4: t.b += sign * step
                    default: t.r += sign * step
                    }
                    t.a = max(t.a, 1); t.b = max(t.b, 1)
                    t.r = min(max(t.r, 0), min(t.a, t.b))
                    let e = t.error(pts)
                    if e < error - 1e-9 { best = t; error = e; improved = true }
                }
            }
            if !improved { step /= 2 }
        }
        return best
    }

    /// Coupe les longs côtés en morceaux, pour que le contour puisse suivre un point tiré.
    static func subdivided(_ c: Contour, maximum: Double) -> Contour {
        var out: [Vec2] = []
        for i in 0..<c.count {
            let p = c.points[i], q = c.points[(i + 1) % c.count]
            let n = max(1, Int((p.distance(to: q) / maximum).rounded(.up)))
            for k in 0..<n { out.append(p + (q - p) * (Double(k) / Double(n))) }
        }
        return Contour(out).removingDuplicates()
    }
}

/// Évite le clignotement : un contour s'affiche après deux avis concordants,
/// et disparaît après trois images sans trou.
struct ProposalFilter: Sendable {
    private(set) var shown: HoleProposal?
    private var last: HoleProposal?
    private var misses = 0

    init() {}

    mutating func update(_ new: HoleProposal?) {
        guard let new else {
            last = nil
            misses += 1
            if misses >= 3 { shown = nil }
            return
        }
        misses = 0
        if let last, Self.agree(last, new) { shown = new }
        last = new
    }

    static func agree(_ a: HoleProposal, _ b: HoleProposal) -> Bool {
        let da = a.contour.equivalentDiameter, db = b.contour.equivalentDiameter
        return a.center.distance(to: b.center) < max(4, da * 0.1) && abs(da - db) < max(3, da * 0.1)
    }
}
