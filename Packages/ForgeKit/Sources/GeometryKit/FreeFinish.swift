import Foundation

// MARK: - Répéter, symétrie (F-63) et morceaux prêts (F-64)

extension FreePart {
    /// Copies d'une forme en rangée : `count` formes en tout, tous les `spacing` mm, le long de x (ou de y).
    /// La forme d'origine reste au début de la rangée.
    public static func row(of e: FreeElement, count: Int, spacing: Double, alongY: Bool = false) -> [FreeElement] {
        guard count > 1, spacing > 0 else { return [] }
        return (1..<count).map { k in
            var c = e
            c.id = UUID()
            c.holes = e.holes.map { var h = $0; h.id = UUID(); return h }
            if alongY { c.y += spacing * Double(k) } else { c.x += spacing * Double(k) }
            return c
        }
    }

    /// Copies d'une forme en cercle autour de (cx, cy), sur un cercle de diamètre `diameter`.
    /// Renvoie toutes les formes, la première remplaçant l'originale.
    public static func circle(of e: FreeElement, count: Int, diameter: Double, cx: Double = 0, cy: Double = 0) -> [FreeElement] {
        guard count > 0, diameter > 0 else { return [e] }
        return (0..<count).map { k in
            var c = e
            if k > 0 { c.id = UUID(); c.holes = e.holes.map { var h = $0; h.id = UUID(); return h } }
            let a = Double(k) / Double(count) * 2 * .pi
            c.x = cx + diameter / 2 * cos(a)
            c.y = cy + diameter / 2 * sin(a)
            c.rotation = e.rotation + a * 180 / .pi
            return c
        }
    }

    /// Jumeau d'une forme de l'autre côté du plan x = 0 (« pareil de l'autre côté »).
    public static func mirrored(_ e: FreeElement) -> FreeElement {
        var c = e
        c.id = UUID()
        c.x = -e.x
        c.rotation = 180 - e.rotation
        c.holes = e.holes.map { var h = $0; h.id = UUID(); h.x = -h.x; return h }
        if let p = e.profile { c.profile = Contour(p.points.map { Vec2(-$0.x, $0.y) }.reversed()) }
        return c
    }

    /// Trous répartis sur un cercle de diamètre donné (« 6 trous en cercle de 40 »).
    public static func holesOnCircle(_ hole: FreeHole, count: Int, diameter: Double) -> [FreeHole] {
        (0..<max(1, count)).map { k in
            var h = hole
            h.id = UUID()
            let a = Double(k) / Double(max(1, count)) * 2 * .pi
            h.x = diameter / 2 * cos(a)
            h.y = diameter / 2 * sin(a)
            return h
        }
    }

    // MARK: Morceaux prêts (F-64), jeux de la partie 7 compris

    /// Un morceau prêt : nom affiché, mots qui l'appellent, éléments (posés à l'origine, base à z = 0).
    public struct ReadyPiece: Sendable {
        public let name: String
        public let words: [String]
        public let elements: [FreeElement]
        init(_ name: String, _ words: [String], _ elements: [FreeElement]) {
            self.name = name
            self.words = words
            self.elements = elements
        }
    }

    /// Les morceaux proposés dans Créer.
    public static let readyPieces: [ReadyPiece] = [
        ReadyPiece("Charnière", ["charnière", "charniere"], hingeLeaf()),
        ReadyPiece("Clip", ["clip", "clips", "agrafe"], clip()),
        ReadyPiece("Ergot de centrage", ["ergot", "pion de centrage", "plot de centrage"], [
            FreeElement(shape: .cylinder, width: 4, height: 4),
            FreeElement(shape: .cone, width: 4, length: 2.4, height: 1.5, z: 3.95),
        ]),
        ReadyPiece("Nervure", ["nervure", "renfort"], [FreeElement(shape: .box, width: 30, length: 2, height: 8, x: 0)]),
        ReadyPiece("Passe-câble", ["passe-câble", "passe câble", "passe-cable", "passe cable", "œillet", "oeillet"], [
            FreeElement(shape: .cylinder, width: 14, height: 6, holes: [FreeHole(diameter: 7)]),
            FreeElement(shape: .box, width: 8, length: 1.5, height: 7, x: 5.5, z: -0.5, cut: true),
        ]),
        ReadyPiece("Crochet", ["crochet", "patère", "patere"], [
            FreeElement(shape: .box, width: 10, length: 6, height: 25),
            FreeElement(shape: .box, width: 10, length: 14, height: 6, y: 4, z: 19),
            FreeElement(shape: .box, width: 10, length: 4, height: 12, y: 9, z: 24.95, fillet: 1.5),
        ]),
    ]

    /// Charnière en deux moitiés, imprimées à plat côte à côte : l'une porte les deux nœuds des bouts,
    /// l'autre celui du milieu (0,4 mm de jeu entre nœuds). On les assemble avec une vis ou un clou de 3 mm.
    public static func hingeLeaf(width: Double = 30, depth: Double = 20, thickness: Double = 3) -> [FreeElement] {
        let knuckle = thickness * 2 + 3
        let gap = 0.4
        let segment = (width - 2 * gap) / 3
        let axisY = depth / 2 + knuckle / 2 - 0.5
        let second = -(depth + knuckle + 6)
        func leaf(y: Double) -> FreeElement {
            FreeElement(shape: .box, width: width, length: depth, height: thickness, cornerRadius: 1, y: y,
                        holes: [FreeHole(diameter: 3.4, x: -width / 4), FreeHole(diameter: 3.4, x: width / 4)])
        }
        func knot(x: Double, y: Double) -> FreeElement {
            FreeElement(shape: .cylinder, width: knuckle, height: segment, x: x, y: y, z: 0, lying: true, holes: [FreeHole(diameter: 3.3)])
        }
        return [
            leaf(y: 0),
            knot(x: -width / 2 + segment / 2, y: axisY),
            knot(x: width / 2 - segment / 2, y: axisY),
            leaf(y: second),
            knot(x: 0, y: second + axisY),
        ]
    }

    /// Clip à ressort : une languette souple terminée par un bec, à pousser dans une fente de 2 mm.
    public static func clip(width: Double = 8, height: Double = 12) -> [FreeElement] {
        [
            FreeElement(shape: .box, width: width, length: 1.6, height: height),
            FreeElement(shape: .box, width: width, length: 1.2, height: 1.6, y: 1.35, z: height - 2.4, fillet: 0.4),
        ]
    }

    /// Un morceau prêt reconnu dans une phrase, ou nil.
    public static func readyPiece(in text: String) -> (name: String, elements: [FreeElement])? {
        let t = text.lowercased()
        for piece in readyPieces where piece.words.contains(where: { t.contains($0) }) {
            return (piece.name, piece.elements.map { var e = $0; e.id = UUID(); return e })
        }
        return nil
    }
}

// MARK: - « Ça rentre ? » sur une pièce créée (F-56, F-66)

extension FreePart {
    /// Ce qui s'emboîte : les formes à cotes tenues ; sinon les formes creuses et les trous.
    var fitElements: [Int] {
        let locked = elements.indices.filter { elements[$0].isLocked }
        if !locked.isEmpty { return locked }
        return elements.indices.filter { elements[$0].isCut || !elements[$0].holes.isEmpty }
    }

    /// Desserre (`looser`) ou resserre l'emboîtement de `step` mm sur le diamètre : les creux et trous
    /// s'agrandissent, les formes pleines qui entrent dans l'objet rétrécissent. Le reste ne bouge pas.
    /// Renvoie nil s'il n'y a rien qui s'emboîte.
    public func fitAdjusted(looser: Bool, step: Double = 0.2) -> FreePart? {
        let targets = fitElements
        guard !targets.isEmpty, step > 0 else { return nil }
        let d = looser ? step : -step
        var p = self
        for i in targets {
            var e = p.elements[i]
            if e.isCut {
                e.width = max(0.4, e.width + d)
                if e.shape == .box || e.shape == .profile { e.length = max(0.4, e.length + d) }
            } else if e.isLocked {
                // Une forme pleine tenue entre dans l'objet (ergot, tenon) : plus lâche = plus fine.
                e.width = max(0.4, e.width - d)
                if e.shape == .box || e.shape == .profile { e.length = max(0.4, e.length - d) }
            }
            e.holes = e.holes.map { var h = $0; h.diameter = max(0.4, h.diameter + d); return h }
            p.elements[i] = e
        }
        return p
    }
}
