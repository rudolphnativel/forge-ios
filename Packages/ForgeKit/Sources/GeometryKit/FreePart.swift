import Foundation

// MARK: - Création libre (F-55)
//
// Une pièce libre est un assemblage de formes aux cotes : cylindre, boîte, hexagone, cône, dôme,
// tige filetée ou contour relevé. Chaque forme est placée, tournée ou couchée, et peut porter des
// trous lisses ou taraudés, débouchants ou borgnes. L'IA ne dessine rien : elle remplit cette liste,
// et le moteur construit la pièce aux cotes. Les formes qui se touchent forment un seul volume
// au tranchage (les trancheurs réunissent les volumes qui se recouvrent d'un même objet).

/// Forme de base d'un élément de pièce libre.
public enum FreeShape: String, Codable, Sendable, CaseIterable, Identifiable {
    case cylinder, box, hexagon, cone, dome, threadedRod, profile

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cylinder: "Cylindre"
        case .box: "Boîte"
        case .hexagon: "Hexagone"
        case .cone: "Cône"
        case .dome: "Dôme"
        case .threadedRod: "Tige filetée"
        case .profile: "Contour relevé"
        }
    }

    /// Formes droites, qui peuvent recevoir des trous.
    public var acceptsHoles: Bool { [.cylinder, .box, .hexagon, .profile].contains(self) }
}

/// Trou percé depuis le dessus d'un élément. Position relative au centre de l'élément.
public struct FreeHole: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    /// Diamètre nominal (pour un trou taraudé : celui de la vis, ex. 8 pour M8).
    public var diameter: Double
    public var x: Double
    public var y: Double
    /// Profondeur depuis le dessus ; nil = débouchant.
    public var depth: Double?
    /// Pas du taraudage ; nil = trou lisse.
    public var threadPitch: Double?

    public init(id: UUID = UUID(), diameter: Double, x: Double = 0, y: Double = 0, depth: Double? = nil, threadPitch: Double? = nil) {
        self.id = id
        self.diameter = diameter
        self.x = x
        self.y = y
        self.depth = depth
        self.threadPitch = threadPitch
    }

    public var isThreaded: Bool { (threadPitch ?? 0) > 0 }
}

/// Un élément de la pièce : une forme aux cotes, placée dans la pièce. Cotes en mm.
public struct FreeElement: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var shape: FreeShape
    /// Diamètre (cylindre, dôme, tige, bas du cône), largeur (boîte, contour) ou cote sur plats (hexagone).
    public var width: Double
    /// Longueur de la boîte ou du contour, diamètre du haut du cône. Sans objet pour les autres formes.
    public var length: Double
    public var height: Double
    /// Rayon des angles d'une boîte.
    public var cornerRadius: Double
    /// Pas du filet d'une tige filetée.
    public var pitch: Double
    /// Position du centre de la base.
    public var x: Double
    public var y: Double
    public var z: Double
    /// Rotation autour de la verticale, en degrés.
    public var rotation: Double
    /// Forme couchée : son axe est horizontal (une tige, un axe, une poignée).
    public var lying: Bool
    public var holes: [FreeHole]
    /// Contour relevé (scan d'un trou, projet Combler) pour la forme `profile`.
    public var profile: Contour?
    /// Forme qui creuse au lieu d'ajouter (F-57) : poche, fente, logement, intérieur d'un bouchon.
    public var cut: Bool?
    /// Forme évidée (F-57) : épaisseur de paroi gardée, ouverte en haut.
    public var wall: Double?
    /// Profondeur du filet d'une forme creusée et filetée (F-58) ; par défaut 0,6 × pas.
    public var threadDepth: Double?
    /// Cote tenue (F-66) : la forme s'emboîte sur l'objet, ses cotes ne changent pas quand on retouche le reste.
    public var locked: Bool?
    /// Arêtes du haut arrondies (F-63), rayon en mm ; les angles d'une boîte aussi.
    public var fillet: Double?

    public var isCut: Bool { cut ?? false }
    public var isLocked: Bool { locked ?? false }

    public init(id: UUID = UUID(), shape: FreeShape, width: Double, length: Double = 0, height: Double,
                cornerRadius: Double = 0, pitch: Double = 0, x: Double = 0, y: Double = 0, z: Double = 0,
                rotation: Double = 0, lying: Bool = false, holes: [FreeHole] = [], profile: Contour? = nil,
                cut: Bool? = nil, wall: Double? = nil, threadDepth: Double? = nil, locked: Bool? = nil, fillet: Double? = nil) {
        self.id = id
        self.shape = shape
        self.width = width
        self.length = length
        self.height = height
        self.cornerRadius = cornerRadius
        self.pitch = pitch
        self.x = x
        self.y = y
        self.z = z
        self.rotation = rotation
        self.lying = lying
        self.holes = holes
        self.profile = profile
        self.cut = cut
        self.wall = wall
        self.threadDepth = threadDepth
        self.locked = locked
        self.fillet = fillet
    }

    /// Description courte en français : « Cylindre Ø 30 × 6 mm, trou taraudé M8 ».
    public var summary: String {
        let f = FreePart.fmt
        var s: String
        switch shape {
        case .cylinder: s = "Cylindre Ø \(f(width)) × \(f(height)) mm"
        case .box: s = "Boîte \(f(width)) × \(f(length)) × \(f(height)) mm"
        case .hexagon: s = "Hexagone \(f(width)) sur plats × \(f(height)) mm"
        case .cone: s = "Cône Ø \(f(width)) → Ø \(f(length)) × \(f(height)) mm"
        case .dome: s = "Dôme Ø \(f(width)) × \(f(height)) mm"
        case .threadedRod: s = "Tige filetée \(FreePart.threadName(diameter: width, pitch: pitch)) × \(f(height)) mm"
        case .profile: s = "Contour relevé \(f(width)) × \(f(length)) × \(f(height)) mm"
        }
        if isCut {
            s = "Creux : " + s.prefix(1).lowercased() + s.dropFirst()
            if pitch > 0 { s += ", fileté pas \(f(pitch))" }
        }
        if let wall { s += ", évidé (paroi \(f(wall)) mm)" }
        if lying { s += ", couché" }
        if let fillet, fillet > 0 { s += ", arêtes arrondies \(f(fillet)) mm" }
        if isLocked { s += ", cotes tenues" }
        if !holes.isEmpty {
            let parts = holes.map { h -> String in
                let kind = h.isThreaded ? "taraudé \(FreePart.threadName(diameter: h.diameter, pitch: h.threadPitch ?? 0))" : "Ø \(f(h.diameter))"
                let depth = h.depth.map { " prof. \(f($0))" } ?? ""
                return kind + depth
            }
            s += holes.count == 1 ? ", trou \(parts[0])" : ", \(holes.count) trous (\(parts.joined(separator: ", ")))"
        }
        return s
    }
}

public enum FreePartError: Error, Equatable, LocalizedError {
    case empty
    case tooSmall(String)
    case tooBig(String)
    case holeOutside(String)
    case holesOverlap(String)
    case holeNotAllowed(String)
    case badThread(String)
    case missingProfile
    case onlyCuts
    case cannotHollow(String)
    case wallTooThin(String)

    public var errorDescription: String? {
        switch self {
        case .empty: "La pièce n'a encore aucune forme."
        case .tooSmall(let w): "\(w) : une cote est trop petite pour s'imprimer (0,4 mm au moins)."
        case .tooBig(let w): "\(w) : la pièce dépasse 300 mm, trop grande pour une imprimante courante."
        case .holeOutside(let w): "\(w) : un trou sort de la forme ou laisse moins de 0,8 mm de matière au bord."
        case .holesOverlap(let w): "\(w) : deux trous se touchent. Écarte-les ou réduis-les."
        case .holeNotAllowed(let w): "\(w) : on ne perce que les cylindres, boîtes, hexagones et contours."
        case .badThread(let w): "\(w) : ce filetage n'est pas réalisable (diamètre 3 mm et pas entre 0,35 et 6 mm)."
        case .missingProfile: "Le contour relevé est introuvable. Choisis à nouveau le projet de départ."
        case .onlyCuts: "Il n'y a que des formes qui creusent : ajoute une forme pleine à creuser."
        case .cannotHollow(let w): "\(w) : on n'évide que les cylindres, boîtes, hexagones et contours debout."
        case .wallTooThin(let w): "\(w) : la paroi doit faire au moins 0,8 mm et laisser un creux."
        }
    }
}

/// Une pièce libre : une liste de formes aux cotes.
public struct FreePart: Codable, Sendable, Equatable {
    public var name: String
    public var elements: [FreeElement]

    public init(name: String = "Pièce", elements: [FreeElement] = []) {
        self.name = name
        self.elements = elements
    }

    public var summary: String { elements.map(\.summary).joined(separator: " + ") }

    /// Vérifie toutes les cotes et construit la pièce (F-55, F-57).
    ///
    /// Les formes pleines sont posées les unes contre les autres (le trancheur les réunit). Les formes
    /// creuses, l'intérieur des formes évidées et les trous débouchants traversent toute la pièce :
    /// sur une forme droite, ils deviennent des trous de ses tranches (construction exacte et fermée) ;
    /// sinon, le moteur de creusement (CSG) les retire du volume.
    public func build() throws -> Mesh {
        guard !elements.isEmpty else { throw FreePartError.empty }
        let labels = elements.enumerated().map { i, e in "Forme \(i + 1) (\(e.shape.displayName.lowercased()))" }
        let adds = elements.indices.filter { !elements[$0].isCut }
        guard !adds.isEmpty else { throw FreePartError.onlyCuts }

        // Ce qui creuse, en coordonnées de la pièce.
        var tools: [Tool] = []
        for (i, e) in elements.enumerated() where e.isCut {
            try Self.checkSizes(e, label: labels[i])
            tools.append(Tool(owner: i, element: e, z0: e.z, z1: e.z + e.height, mesh: try Self.build(e, label: labels[i])))
        }
        if adds.count > 1 {
            // Un trou débouchant traverse aussi les autres formes.
            for i in adds where !elements[i].lying {
                let e = elements[i]
                for h in e.holes where h.depth == nil {
                    var col = FreeElement(shape: .cylinder, width: Self.drilled(h), height: Self.maxSize * 2 + 2,
                                          x: h.x, y: h.y, z: -Self.maxSize - 1)
                    col = Self.transform(col, by: e)
                    tools.append(Tool(owner: i, element: col, z0: col.z, z1: col.z + col.height,
                                      mesh: Self.place(extrude(.circle(diameter: col.width, segments: 48), from: 0, to: col.height), col)))
                }
            }
        }

        var mesh = Mesh()
        for i in adds {
            mesh.append(try Self.buildAdded(elements[i], index: i, label: labels[i], tools: tools.filter { $0.owner != i }))
        }
        // Filets intérieurs des formes creusées (bouchon qui se visse, F-58).
        for (i, e) in elements.enumerated() where e.isCut && e.pitch > 0 && e.shape == .cylinder {
            guard e.pitch >= 0.35, e.pitch <= 6, e.width >= 3 else { throw FreePartError.badThread(labels[i]) }
            let start = min(1.2, e.height / 4)
            let turns = (e.height - start - e.pitch) / e.pitch
            guard turns > 0.5 else { continue }
            let depth = e.threadDepth ?? 0.6 * e.pitch
            let rib = AddOns.helicalRib(radius: e.width / 2 + 0.2, depth: depth, width: e.pitch * 0.45,
                                        pitch: e.pitch, turns: turns, startZ: start)
            mesh.append(Self.place(rib, e))
        }
        if let b = mesh.bounds {
            let size = b.max - b.min
            if max(size.x, size.y, size.z) > 300 { throw FreePartError.tooBig("La pièce") }
        }
        return mesh
    }

    /// Une forme qui creuse, déjà placée dans la pièce.
    struct Tool {
        var owner: Int
        var element: FreeElement
        var z0: Double
        var z1: Double
        var mesh: Mesh
    }

    /// Place un élément décrit dans le repère de `parent` (non couché) dans le repère de la pièce.
    static func transform(_ child: FreeElement, by parent: FreeElement) -> FreeElement {
        var c = child
        let a = parent.rotation * .pi / 180
        c.x = parent.x + cos(a) * child.x - sin(a) * child.y
        c.y = parent.y + sin(a) * child.x + cos(a) * child.y
        c.z = parent.z + child.z
        c.rotation = parent.rotation + child.rotation
        return c
    }

    static let prismShapes: Set<FreeShape> = [.cylinder, .box, .hexagon, .profile]

    static func checkSizes(_ e: FreeElement, label: String) throws {
        for v in [e.width, e.height] + ([.box, .cone, .profile].contains(e.shape) ? [e.length] : []) {
            if v < minSize { throw FreePartError.tooSmall(label) }
            if v > maxSize { throw FreePartError.tooBig(label) }
        }
    }

    /// Une forme pleine, creusée par ses trous, son évidement et les formes creuses qui la touchent.
    static func buildAdded(_ e: FreeElement, index: Int, label: String, tools: [Tool]) throws -> Mesh {
        try checkSizes(e, label: label)
        if !e.holes.isEmpty && !e.shape.acceptsHoles { throw FreePartError.holeNotAllowed(label) }
        let isPrism = prismShapes.contains(e.shape) && !e.lying
        if e.wall != nil && !isPrism { throw FreePartError.cannotHollow(label) }
        let mine = CSG.overlaps
        guard isPrism else {
            var body = try build(e, label: label)
            let cuts = tools.map(\.mesh).filter { mine(body, $0) }
            if !cuts.isEmpty { body = CSG.subtract(body, all: cuts) }
            return body
        }

        var outer = try outline(e)
        try checkHoles(outer: outer, holes: e.holes, label: label)
        let h = e.height
        // Arêtes arrondies (F-63) : rayon borné par la forme et par la paroi.
        let round: Double = {
            guard let f = e.fillet, f > 0.1 else { return 0 }
            var r = min(f, h * 0.45, min(e.width, e.shape == .box || e.shape == .profile ? e.length : e.width) * 0.3)
            if let wall = e.wall { r = min(r, wall * 0.8) }
            return r >= 0.2 ? r : 0
        }()
        if round > 0, e.shape == .box {
            var er = e
            er.cornerRadius = max(e.cornerRadius, min(round, min(e.width, e.length) / 2 - 0.05))
            outer = try outline(er)
        }
        // Trous de la forme : du fond (ou du bas) jusqu'en haut.
        var rings: [Ring] = e.holes.map { hole in
            let bottom: Double = {
                guard let d = hole.depth, d < h - minSize else { return 0 }
                return max(0, h - d)
            }()
            return Ring(contour: Contour.circle(diameter: drilled(hole), segments: 48).translated(by: Vec2(hole.x, hole.y)),
                        z0: bottom, z1: h)
        }
        // Évidement : la même forme réduite de la paroi, ouverte en haut.
        if let wall = e.wall {
            guard wall >= wallMargin, let inner = try? outline(shrunk(e, by: wall)), inner.area > 1 else {
                throw FreePartError.wallTooThin(label)
            }
            guard wall < h - minSize else { throw FreePartError.wallTooThin(label) }
            rings.append(Ring(contour: inner, z0: wall, z1: h))
        }
        // Formes creuses : en tranche si elles sont droites et à l'intérieur, sinon par le moteur de creusement.
        var leftovers: [Mesh] = []
        let a = -e.rotation * .pi / 180
        for t in tools {
            let z0 = t.z0 - e.z, z1 = t.z1 - e.z
            guard z1 > 0, z0 < h else { continue }
            let c = t.element
            guard prismShapes.contains(c.shape), !c.lying, let shape = try? outline(c) else {
                leftovers.append(t.mesh)
                continue
            }
            // Contour de l'outil dans le repère de la forme.
            let ca = c.rotation * .pi / 180
            let local = Contour(shape.points.map { p -> Vec2 in
                let w = Vec2(c.x + cos(ca) * p.x - sin(ca) * p.y, c.y + sin(ca) * p.x + cos(ca) * p.y) - Vec2(e.x, e.y)
                return Vec2(cos(a) * w.x - sin(a) * w.y, sin(a) * w.x + cos(a) * w.y)
            }).counterClockwise
            if local.points.allSatisfy({ !outer.contains($0) }) && outer.points.allSatisfy({ !local.contains($0) }) {
                continue // l'outil passe à côté
            }
            if inside(local, outer, margin: wallMargin) {
                rings.append(Ring(contour: local, z0: max(0, z0), z1: min(h, z1)))
            } else {
                leftovers.append(t.mesh)
            }
        }
        let threadRibs = place(threads(holes: e.holes, height: h), e)
        guard round <= 0, let sliced = slabs(outer: outer, rings: rings, height: h) else {
            // Arêtes arrondies, ou creux qui se chevauchent : le moteur de creusement s'en charge.
            var whole = round > 0 ? roundedTop(outer, height: h, radius: round) : extrude(outer, from: 0, to: h)
            if let wall = e.wall {
                let inner = try outline(shrunk(e, by: wall))
                whole = CSG.subtract(whole, extrude(inner, from: wall, to: h + 1))
            }
            var body = place(whole, e)
            let holeTools = e.holes.map { hole -> Mesh in
                let bottom = hole.depth.map { max(0, h - $0) } ?? -1
                return place(extrude(Contour.circle(diameter: drilled(hole), segments: 48).translated(by: Vec2(hole.x, hole.y)),
                                     from: bottom, to: h + 1), e)
            }
            body = CSG.subtract(body, all: (holeTools + tools.map(\.mesh)).filter { mine(body, $0) })
            body.append(threadRibs)
            return body
        }
        var body = place(sliced, e)
        let cuts = leftovers.filter { mine(body, $0) }
        if !cuts.isEmpty { body = CSG.subtract(body, all: cuts) }
        body.append(threadRibs)
        return body
    }

    /// Forme droite dont les arêtes du haut sont arrondies d'un quart de cercle (F-63).
    /// Le bas reste à angle vif : il colle au plateau de l'imprimante.
    public static func roundedTop(_ c: Contour, height h: Double, radius r: Double, steps: Int = 6) -> Mesh {
        guard r > 0, h > r else { return extrude(c, from: 0, to: h) }
        var layers = [Layer(c, z: 0), Layer(c, z: h - r)]
        for k in 1...steps {
            let t = Double(k) / Double(steps) * .pi / 2
            layers.append(Layer(c.offset(by: -(r - r * cos(t))), z: h - r + r * sin(t)))
        }
        return loft(layers)
    }

    /// Un creux vertical dans une forme droite : contour et hauteurs (repère de la forme).
    struct Ring {
        var contour: Contour
        var z0: Double
        var z1: Double
    }

    /// Forme droite découpée en tranches ; dans chaque tranche, les creux actifs sont des trous.
    /// Renvoie nil si deux creux se chevauchent sans que l'un contienne l'autre.
    static func slabs(outer: Contour, rings: [Ring], height h: Double) -> Mesh? {
        let levels = Array(Set([0.0, h] + rings.flatMap { [$0.z0, $0.z1] }.filter { $0 > 1e-6 && $0 < h - 1e-6 }))
            .sorted()
        var mesh = Mesh()
        for k in 0..<(levels.count - 1) {
            let z0 = levels[k], z1 = levels[k + 1]
            let mid = (z0 + z1) / 2
            var active = rings.filter { $0.z0 <= mid && $0.z1 >= mid }.map(\.contour)
            // Un creux contenu dans un autre disparaît dans cette tranche.
            active = active.enumerated().filter { i, c in
                !active.enumerated().contains { j, other in j != i && inside(c, other, margin: 0) && (other.area > c.area || j < i) }
            }.map(\.element)
            for i in active.indices {
                for j in active.indices where j > i {
                    if overlap(active[i], active[j]) { return nil }
                }
            }
            if active.contains(where: { !inside($0, outer, margin: 0) }) { return nil }
            // Toute la tranche est creusée : rien à construire.
            let top = k < levels.count - 2 ? z1 + 0.05 : z1
            mesh.append(active.isEmpty ? extrude(outer, from: z0, to: top) : extrude(outer, holes: active, from: z0, to: top))
        }
        return mesh
    }

    /// `c` est-il entièrement dans `outer`, à au moins `margin` de son bord ?
    static func inside(_ c: Contour, _ outer: Contour, margin: Double) -> Bool {
        guard c.points.allSatisfy({ outer.contains($0) }) else { return false }
        guard !overlapEdges(c, outer) else { return false }
        guard margin > 0 else { return true }
        let pts = outer.points
        for p in c.points {
            for i in pts.indices where distance(p, pts[i], pts[(i + 1) % pts.count]) < margin { return false }
        }
        return true
    }

    /// Deux contours se touchent-ils (bords qui se croisent ou l'un dans l'autre) ?
    static func overlap(_ a: Contour, _ b: Contour) -> Bool {
        if overlapEdges(a, b) { return true }
        return a.points.contains { b.contains($0) } || b.points.contains { a.contains($0) }
    }

    static func overlapEdges(_ a: Contour, _ b: Contour) -> Bool {
        let p = a.points, q = b.points
        for i in p.indices {
            let a0 = p[i], a1 = p[(i + 1) % p.count]
            for j in q.indices where segmentsIntersect(a0, a1, q[j], q[(j + 1) % q.count]) { return true }
        }
        return false
    }

    static func segmentsIntersect(_ p1: Vec2, _ p2: Vec2, _ q1: Vec2, _ q2: Vec2) -> Bool {
        let d1 = (p2 - p1).cross(q1 - p1), d2 = (p2 - p1).cross(q2 - p1)
        let d3 = (q2 - q1).cross(p1 - q1), d4 = (q2 - q1).cross(p2 - q1)
        return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))
    }

    static func distance(_ p: Vec2, _ a: Vec2, _ b: Vec2) -> Double {
        let d = b - a
        let l2 = d.dot(d)
        guard l2 > 1e-12 else { return p.distance(to: a) }
        let t = max(0, min(1, (p - a).dot(d) / l2))
        return p.distance(to: a + d * t)
    }

    /// La même forme, plus petite de `wall` tout autour (intérieur d'une forme évidée).
    static func shrunk(_ e: FreeElement, by wall: Double) -> FreeElement {
        var s = e
        s.width = e.width - 2 * wall
        s.length = e.length - 2 * wall
        s.cornerRadius = max(0, e.cornerRadius - wall)
        s.holes = []
        s.wall = nil
        return s
    }

    // MARK: Poser à l'endroit touché (F-59)

    /// Pose des formes à l'endroit touché d'une pièce : sur le dessus, dessous, ou couchée contre un flanc
    /// (une forme seule sort alors perpendiculaire au flanc). `normal` est la normale de la surface touchée.
    public static func placed(_ elements: [FreeElement], at point: Vec3, normal: Vec3) -> [FreeElement] {
        guard let first = elements.first else { return elements }
        let n = normal.normalized
        var out = elements
        let bottom = elements.map(\.z).min() ?? 0
        let top = elements.map { $0.z + ($0.lying ? $0.width : $0.height) }.max() ?? 0
        func shift(dz: Double) {
            let dx = point.x - first.x, dy = point.y - first.y
            for i in out.indices { out[i].x += dx; out[i].y += dy; out[i].z += dz }
        }
        if n.z >= 0.6 {
            shift(dz: point.z - 0.05 - bottom)
        } else if n.z <= -0.6 {
            shift(dz: point.z + 0.05 - top)
        } else if elements.count == 1, !first.lying {
            // Contre un flanc : la forme se couche et sort dans le sens de la normale.
            let h = Vec2(n.x, n.y).normalized
            var e = first
            e.lying = true
            e.rotation = atan2(h.y, h.x) * 180 / .pi
            let reach = e.height / 2 - 0.05
            e.x = point.x + h.x * reach
            e.y = point.y + h.y * reach
            e.z = point.z - e.width / 2
            out = [e]
        } else {
            shift(dz: point.z - bottom)
        }
        return out
    }

    // MARK: Filetages ISO

    /// Pas ISO gros des vis métriques courantes.
    public static let isoCoarse: [Double: Double] = [
        2: 0.4, 2.5: 0.45, 3: 0.5, 4: 0.7, 5: 0.8, 6: 1, 8: 1.25, 10: 1.5, 12: 1.75, 14: 2, 16: 2, 18: 2.5, 20: 2.5, 24: 3, 30: 3.5,
    ]

    public static func isoPitch(for diameter: Double) -> Double? { isoCoarse[diameter] }

    /// « M8 » si le pas est le pas ISO, sinon « Ø 8 pas 1 ».
    public static func threadName(diameter: Double, pitch: Double) -> String {
        if let iso = isoPitch(for: diameter), abs(iso - pitch) < 0.01 { return "M\(fmt(diameter))" }
        return "Ø \(fmt(diameter)) pas \(fmt(pitch))"
    }

    public static func fmt(_ v: Double) -> String {
        v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }

    // MARK: Construction d'un élément

    static let maxSize = 300.0
    static let minSize = 0.4
    static let wallMargin = 0.8
    /// Jeu d'un taraudage imprimé : le trou est un peu plus large que la vis.
    static let threadClearance = 0.3

    static func build(_ e: FreeElement, label: String) throws -> Mesh {
        for v in [e.width, e.height] + ([.box, .cone, .profile].contains(e.shape) ? [e.length] : []) {
            if v < minSize { throw FreePartError.tooSmall(label) }
            if v > maxSize { throw FreePartError.tooBig(label) }
        }
        if !e.holes.isEmpty && !e.shape.acceptsHoles { throw FreePartError.holeNotAllowed(label) }
        let local: Mesh
        switch e.shape {
        case .cylinder, .box, .hexagon, .profile:
            local = try prism(outer: try outline(e), holes: e.holes, height: e.height, label: label)
        case .cone:
            let segs = 96
            local = loft([Layer(.circle(diameter: e.width, segments: segs), z: 0),
                          Layer(.circle(diameter: max(e.length, minSize), segments: segs), z: e.height)])
        case .dome:
            local = dome(diameter: e.width, height: e.height)
        case .threadedRod:
            guard e.width >= 3, e.pitch >= 0.35, e.pitch <= 6, e.pitch < e.width / 2 else { throw FreePartError.badThread(label) }
            local = threadedRod(diameter: e.width, pitch: e.pitch, length: e.height)
        }
        return place(local, e)
    }

    /// Contour extérieur d'une forme droite, centré sur l'origine.
    static func outline(_ e: FreeElement) throws -> Contour {
        switch e.shape {
        case .cylinder: return .circle(diameter: e.width, segments: 96)
        case .box:
            let r = min(max(e.cornerRadius, 0), min(e.width, e.length) / 2 - 0.01)
            if r < 0.05 {
                let w = e.width / 2, l = e.length / 2
                return Contour([Vec2(-w, -l), Vec2(w, -l), Vec2(w, l), Vec2(-w, l)])
            }
            return .roundedRectangle(width: e.width, height: e.length, cornerRadius: r)
        case .hexagon:
            let r = e.width / sqrt(3)
            return Contour((0..<6).map { k in
                let a = Double(k) * .pi / 3
                return Vec2(r * cos(a), r * sin(a))
            })
        case .profile:
            guard let p = e.profile, p.count >= 3 else { throw FreePartError.missingProfile }
            let b = p.bounds
            let size = b.max - b.min
            guard size.x > 0, size.y > 0 else { throw FreePartError.missingProfile }
            // Le contour relevé est mis aux cotes demandées (largeur × longueur) et centré.
            let c = (b.min + b.max) / 2
            return Contour(p.points.map { q in
                Vec2((q.x - c.x) * e.width / size.x, (q.y - c.y) * e.length / size.y)
            }).counterClockwise
        default:
            return .circle(diameter: e.width)
        }
    }

    /// Forme droite percée : découpée en tranches aux fonds des trous borgnes.
    static func prism(outer: Contour, holes: [FreeHole], height h: Double, label: String) throws -> Mesh {
        try checkHoles(outer: outer, holes: holes, label: label)
        let rings = holes.map { hole -> Ring in
            let bottom: Double = {
                guard let d = hole.depth, d < h - minSize else { return 0 }
                return max(0, h - d)
            }()
            return Ring(contour: Contour.circle(diameter: drilled(hole), segments: 48).translated(by: Vec2(hole.x, hole.y)),
                        z0: bottom, z1: h)
        }
        var mesh = slabs(outer: outer, rings: rings, height: h) ?? extrude(outer, from: 0, to: h)
        mesh.append(threads(holes: holes, height: h))
        return mesh
    }

    /// Trous : dans la forme, à 0,8 mm au moins du bord, sans se toucher.
    static func checkHoles(outer: Contour, holes: [FreeHole], label: String) throws {
        for (i, hole) in holes.enumerated() {
            if hole.diameter < 1 { throw FreePartError.tooSmall(label) }
            if let t = hole.threadPitch, t > 0, t < 0.35 || t > 6 || hole.diameter < 3 { throw FreePartError.badThread(label) }
            let r = drilled(hole) / 2 + wallMargin
            let center = Vec2(hole.x, hole.y)
            for k in 0..<24 {
                let a = Double(k) / 24 * 2 * .pi
                if !outer.contains(center + Vec2(cos(a), sin(a)) * r) { throw FreePartError.holeOutside(label) }
            }
            for other in holes[(i + 1)...] {
                let d = center.distance(to: Vec2(other.x, other.y))
                if d < drilled(hole) / 2 + drilled(other) / 2 + wallMargin { throw FreePartError.holesOverlap(label) }
            }
        }
    }

    /// Taraudages : un filet en hélice collé à la paroi de chaque trou fileté.
    static func threads(holes: [FreeHole], height h: Double) -> Mesh {
        var mesh = Mesh()
        let bottoms = holes.map { hole -> Double in
            guard let d = hole.depth, d < h - minSize else { return 0 }
            return max(0, h - d)
        }
        for (i, hole) in holes.enumerated() where hole.isThreaded {
            let p = hole.threadPitch!
            let length = h - bottoms[i]
            let turns = (length - p) / p
            guard turns > 0.5 else { continue }
            let rib = AddOns.helicalRib(radius: drilled(hole) / 2 + 0.2, depth: 0.54 * p, width: p * 0.45,
                                        pitch: p, turns: turns, startZ: bottoms[i] + p / 2)
            mesh.append(rib.translated(by: Vec3(hole.x, hole.y, 0)))
        }
        return mesh
    }

    /// Diamètre réellement percé : un trou taraudé est percé au diamètre de la vis plus le jeu.
    static func drilled(_ h: FreeHole) -> Double {
        h.isThreaded ? h.diameter + threadClearance : h.diameter
    }

    /// Dôme : demi-sphère (ou calotte aplatie) posée sur sa base.
    static func dome(diameter: Double, height: Double) -> Mesh {
        let steps = 16, segs = 96
        let layers = (0...steps).map { k -> Layer in
            let t = Double(k) / Double(steps) * .pi / 2
            let d = max(diameter * cos(t), 0.2)
            return Layer(.circle(diameter: d, segments: segs), z: height * sin(t))
        }
        return loft(layers)
    }

    /// Tige filetée : âme au diamètre du fond de filet et filet extérieur en hélice.
    static func threadedRod(diameter: Double, pitch: Double, length: Double) -> Mesh {
        let depth = 0.6 * pitch
        let core = diameter - 2 * depth
        var m = extrude(.circle(diameter: core, segments: 64), from: 0, to: length)
        let turns = (length - pitch) / pitch
        if turns > 0.5 {
            m.append(helix(base: core / 2 - 0.2, tip: diameter / 2 - 0.1, width: pitch * 0.5,
                           pitch: pitch, turns: turns, startZ: pitch / 2))
        }
        return m
    }

    /// Nervure en hélice de section triangulaire : base au rayon `base`, pointe au rayon `tip`.
    static func helix(base: Double, tip: Double, width: Double, pitch: Double, turns: Double, startZ: Double) -> Mesh {
        let steps = max(24, Int(turns * 72))
        var m = Mesh()
        for s in 0...steps {
            let t = Double(s) / Double(steps)
            let a = t * turns * 2 * .pi
            let z = startZ + t * turns * pitch
            let dir = Vec3(cos(a), sin(a), 0)
            m.vertices.append(dir * base + Vec3(0, 0, z - width / 2))
            m.vertices.append(dir * base + Vec3(0, 0, z + width / 2))
            m.vertices.append(dir * tip + Vec3(0, 0, z))
        }
        for s in 0..<steps {
            let i = s * 3, j = (s + 1) * 3
            for (u, v) in [(0, 1), (1, 2), (2, 0)] {
                m.triangles.append(Triangle(i + u, j + u, j + v))
                m.triangles.append(Triangle(i + u, j + v, i + v))
            }
        }
        m.triangles.append(Triangle(0, 1, 2))
        let e = steps * 3
        m.triangles.append(Triangle(e, e + 2, e + 1))
        if m.signedVolume < 0 { m = Mesh(vertices: m.vertices, triangles: m.triangles.map(\.flipped)) }
        return m
    }

    /// Pose l'élément dans la pièce : couché si demandé, tourné, puis déplacé.
    static func place(_ local: Mesh, _ e: FreeElement) -> Mesh {
        var m = local
        if e.lying {
            // L'axe de la forme devient horizontal (le long de X), centré sur la position.
            // Rotation d'un quart de tour autour de Y (pas une symétrie : les faces restent tournées vers l'extérieur).
            m = m.mapped { p in Vec3(p.z - e.height / 2, p.y, -p.x) }
            if let b = m.bounds { m = m.translated(by: Vec3(0, 0, -b.min.z)) }
        }
        if e.rotation != 0 {
            let a = e.rotation * .pi / 180
            let c = cos(a), s = sin(a)
            m = m.mapped { p in Vec3(c * p.x - s * p.y, s * p.x + c * p.y, p.z) }
        }
        return m.translated(by: Vec3(e.x, e.y, e.z))
    }
}

// MARK: - Extrusion d'un contour percé

/// Extrusion d'un contour avec des trous : un seul maillage fermé (parois extérieures, parois des trous,
/// dessus et dessous percés). Les trous doivent être à l'intérieur du contour et ne pas se toucher.
public func extrude(_ outer: Contour, holes: [Contour], from z0: Double, to z1: Double) -> Mesh {
    guard !holes.isEmpty else { return extrude(outer, from: z0, to: z1) }
    let lo = min(z0, z1), hi = max(z0, z1)
    // Contour extérieur dans le sens trigonométrique, trous dans l'autre sens.
    let rings: [[Vec2]] = [outer.counterClockwise.points] + holes.map { Array($0.counterClockwise.points.reversed()) }
    var mesh = Mesh()
    var bottomStart: [Int] = [], topStart: [Int] = []
    for ring in rings {
        bottomStart.append(mesh.vertices.count)
        mesh.vertices.append(contentsOf: ring.map { Vec3($0.x, $0.y, lo) })
        topStart.append(mesh.vertices.count)
        mesh.vertices.append(contentsOf: ring.map { Vec3($0.x, $0.y, hi) })
    }
    // Parois : la matière est à gauche de chaque contour, la normale part vers la droite.
    for (r, ring) in rings.enumerated() {
        let n = ring.count
        for k in 0..<n {
            let l = (k + 1) % n
            let bk = bottomStart[r] + k, bl = bottomStart[r] + l, tk = topStart[r] + k, tl = topStart[r] + l
            mesh.triangles.append(Triangle(bk, bl, tl))
            mesh.triangles.append(Triangle(bk, tl, tk))
        }
    }
    // Dessus et dessous : le contour et ses trous reliés par des ponts deviennent un seul polygone.
    let polygon = bridgedPolygon(rings)
    let points = polygon.map { rings[$0.ring][$0.index] }
    for (a, b, c) in triangulateWithDuplicates(points) {
        let pa = polygon[a], pb = polygon[b], pc = polygon[c]
        mesh.triangles.append(Triangle(topStart[pa.ring] + pa.index, topStart[pb.ring] + pb.index, topStart[pc.ring] + pc.index))
        mesh.triangles.append(Triangle(bottomStart[pa.ring] + pa.index, bottomStart[pc.ring] + pc.index, bottomStart[pb.ring] + pb.index))
    }
    return mesh
}

struct RingPoint: Equatable { var ring: Int; var index: Int }

/// Relie chaque trou au contour par un pont vers le sommet visible le plus proche.
/// Les trous sont traités du plus à droite au plus à gauche.
func bridgedPolygon(_ rings: [[Vec2]]) -> [RingPoint] {
    var polygon = rings[0].indices.map { RingPoint(ring: 0, index: $0) }
    func point(_ p: RingPoint) -> Vec2 { rings[p.ring][p.index] }
    let order = (1..<rings.count).sorted { a, b in
        (rings[a].map(\.x).max() ?? 0) > (rings[b].map(\.x).max() ?? 0)
    }
    var pending = Set(order)
    for h in order {
        pending.remove(h)
        let hole = rings[h]
        let mi = hole.indices.max { hole[$0].x < hole[$1].x }!
        let m = hole[mi]
        // Segments à ne pas traverser : le polygone actuel et les trous pas encore reliés.
        var edges: [(Vec2, Vec2)] = []
        for k in polygon.indices { edges.append((point(polygon[k]), point(polygon[(k + 1) % polygon.count]))) }
        for o in pending { let r = rings[o]; for k in r.indices { edges.append((r[k], r[(k + 1) % r.count])) } }
        let ring = hole
        for k in ring.indices { edges.append((ring[k], ring[(k + 1) % ring.count])) }
        var best: Int?
        var bestDistance = Double.infinity
        for k in polygon.indices {
            let v = point(polygon[k])
            let d = v.distance(to: m)
            guard d < bestDistance else { continue }
            if !edges.contains(where: { segmentsCross(m, v, $0.0, $0.1) }) {
                best = k
                bestDistance = d
            }
        }
        let k = best ?? polygon.indices.min { point(polygon[$0]).distance(to: m) < point(polygon[$1]).distance(to: m) }!
        var insert: [RingPoint] = []
        for s in 0...hole.count { insert.append(RingPoint(ring: h, index: (mi + s) % hole.count)) }
        insert.append(polygon[k])
        polygon.insert(contentsOf: insert, at: k + 1)
    }
    return polygon
}

/// Vrai si les segments [a b] et [c d] se coupent ailleurs qu'en un bout commun.
func segmentsCross(_ a: Vec2, _ b: Vec2, _ c: Vec2, _ d: Vec2) -> Bool {
    let eps = 1e-9
    if a.distance(to: c) < eps || a.distance(to: d) < eps || b.distance(to: c) < eps || b.distance(to: d) < eps { return false }
    let d1 = (b - a).cross(c - a), d2 = (b - a).cross(d - a)
    let d3 = (d - c).cross(a - c), d4 = (d - c).cross(b - c)
    return ((d1 > eps && d2 < -eps) || (d1 < -eps && d2 > eps)) && ((d3 > eps && d4 < -eps) || (d3 < -eps && d4 > eps))
}

/// Oreilles d'un polygone simple dont certains sommets sont doublés (les ponts vers les trous).
/// Le polygone est dans le sens trigonométrique ; renvoie des triplets dans le même sens.
func triangulateWithDuplicates(_ pts: [Vec2]) -> [(Int, Int, Int)] {
    var idx = Array(pts.indices)
    var result: [(Int, Int, Int)] = []
    let eps = 1e-12
    func same(_ p: Vec2, _ q: Vec2) -> Bool { p.distance(to: q) < 1e-9 }
    func strictlyInside(_ p: Vec2, _ a: Vec2, _ b: Vec2, _ c: Vec2) -> Bool {
        (b - a).cross(p - a) > eps && (c - b).cross(p - b) > eps && (a - c).cross(p - c) > eps
    }
    var guardCounter = 0
    let limit = pts.count * pts.count
    while idx.count > 3 && guardCounter < limit {
        guardCounter += 1
        let m = idx.count
        var clipped = false
        for i in 0..<m {
            let ia = idx[(i + m - 1) % m], ib = idx[i], ic = idx[(i + 1) % m]
            let a = pts[ia], b = pts[ib], c = pts[ic]
            guard (b - a).cross(c - b) > eps else { continue }
            var ear = true
            for j in idx where j != ia && j != ib && j != ic {
                let p = pts[j]
                if same(p, a) || same(p, b) || same(p, c) { continue }
                if strictlyInside(p, a, b, c) { ear = false; break }
            }
            if ear {
                result.append((ia, ib, ic))
                idx.remove(at: i)
                clipped = true
                break
            }
        }
        if !clipped {
            // Sommets alignés (pont de largeur nulle) : on retire le sommet sans aire.
            if let flat = (0..<m).first(where: { i in
                let a = pts[idx[(i + m - 1) % m]], b = pts[idx[i]], c = pts[idx[(i + 1) % m]]
                return abs((b - a).cross(c - b)) <= eps
            }) {
                idx.remove(at: flat)
            } else {
                result.append((idx[m - 1], idx[0], idx[1]))
                idx.remove(at: 0)
            }
        }
    }
    if idx.count == 3 {
        let a = pts[idx[0]], b = pts[idx[1]], c = pts[idx[2]]
        if abs((b - a).cross(c - b)) > eps { result.append((idx[0], idx[1], idx[2])) }
    }
    return result
}

// MARK: - Points de départ modifiables

extension FreePart {
    /// Bouchon (disque) avec un trou taraudé au milieu : « bouchon de 30 mm avec un pas de vis M8 ».
    public static func threadedCap(diameter: Double = 30, height: Double = 8, thread: Double = 8) -> FreePart {
        FreePart(name: "Bouchon taraudé", elements: [
            FreeElement(shape: .cylinder, width: diameter, height: height,
                        holes: [FreeHole(diameter: thread, threadPitch: isoPitch(for: thread) ?? 1.25)]),
        ])
    }

    /// Écrou hexagonal.
    public static func nut(thread: Double = 8) -> FreePart {
        let af = (thread * 1.6).rounded()
        return FreePart(name: "Écrou M\(fmt(thread))", elements: [
            FreeElement(shape: .hexagon, width: af, height: (thread * 0.8).rounded(),
                        holes: [FreeHole(diameter: thread, threadPitch: isoPitch(for: thread) ?? 1.25)]),
        ])
    }

    /// Vis : tête hexagonale et tige filetée.
    public static func bolt(thread: Double = 8, length: Double = 25) -> FreePart {
        let af = (thread * 1.6).rounded(), head = (thread * 0.65).rounded()
        return FreePart(name: "Vis M\(fmt(thread))", elements: [
            FreeElement(shape: .hexagon, width: af, height: head),
            FreeElement(shape: .threadedRod, width: thread, height: length, pitch: isoPitch(for: thread) ?? 1.25, z: head - 0.05),
        ])
    }

    /// Patte de fixation : une plaque percée de deux trous.
    public static func mountingTab(length: Double = 60, width: Double = 20, thickness: Double = 4, hole: Double = 4.5) -> FreePart {
        let dx = length / 2 - width / 2
        return FreePart(name: "Patte de fixation", elements: [
            FreeElement(shape: .box, width: length, length: width, height: thickness, cornerRadius: width / 2 - 0.5,
                        holes: [FreeHole(diameter: hole, x: -dx), FreeHole(diameter: hole, x: dx)]),
        ])
    }

    /// Équerre : deux plaques à angle droit, chacune percée.
    public static func bracket(size: Double = 40, width: Double = 20, thickness: Double = 4, hole: Double = 4.5) -> FreePart {
        FreePart(name: "Équerre", elements: [
            // Plaque du bas, le long de X.
            FreeElement(shape: .box, width: size, length: width, height: thickness, cornerRadius: 1, x: size / 2 - thickness / 2,
                        holes: [FreeHole(diameter: hole, x: size / 2 - width / 2)]),
            // Plaque debout : couchée, sa largeur devient la hauteur.
            FreeElement(shape: .box, width: size, length: width, height: thickness, cornerRadius: 1,
                        lying: true, holes: [FreeHole(diameter: hole, x: -(size / 2 - width / 2))]),
        ])
    }

    /// Bouton de réglage : un cylindre avec un trou borgne au milieu et un dôme dessus.
    public static func knob(diameter: Double = 30, height: Double = 15, shaft: Double = 6) -> FreePart {
        FreePart(name: "Bouton", elements: [
            FreeElement(shape: .cylinder, width: diameter, height: height, holes: [FreeHole(diameter: shaft + 0.2, depth: height - 3)]),
            FreeElement(shape: .dome, width: diameter, height: diameter / 6, z: height - 0.05),
        ])
    }

    /// Bouchon qui se visse sur un goulot normalisé (F-58) : un cylindre plein, creusé par un cylindre
    /// fileté à l'intérieur. Il s'imprime dessus contre le plateau.
    public static func bottleCap(_ neck: BottleNeck = BottleNeck.all[0], clearance: Double = 0.3, wall: Double = 1.6, top: Double = 2) -> FreePart {
        let inner = neck.threadDiameter + 2 * clearance
        let height = neck.threadHeight + top + 1
        return FreePart(name: "Bouchon de bouteille", elements: [
            FreeElement(shape: .cylinder, width: inner + 2 * wall, height: height),
            FreeElement(shape: .cylinder, width: inner, height: height - top + 1, pitch: neck.pitch, z: top,
                        cut: true, threadDepth: (neck.threadDiameter - neck.rootDiameter) / 2, locked: true),
        ])
    }

    /// Boîte évidée, ouverte en haut (F-57).
    public static func hollowBox(width: Double = 60, length: Double = 40, height: Double = 30, wall: Double = 2) -> FreePart {
        FreePart(name: "Boîte", elements: [
            FreeElement(shape: .box, width: width, length: length, height: height, cornerRadius: 3, wall: wall),
        ])
    }

    /// Points de départ proposés dans Créer : tous modifiables.
    public static let starters: [(String, FreePart)] = [
        ("Bouchon de bouteille qui se visse", bottleCap()),
        ("Boîte évidée", hollowBox()),
        ("Bouchon avec pas de vis au milieu", threadedCap()),
        ("Patte de fixation à 2 trous", mountingTab()),
        ("Équerre percée", bracket()),
        ("Écrou M8", nut()),
        ("Vis M8 × 25", bolt()),
        ("Bouton de réglage", knob()),
    ]
}
