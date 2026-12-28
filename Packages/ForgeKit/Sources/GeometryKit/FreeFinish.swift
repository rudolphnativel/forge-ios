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

    /// Les morceaux proposés : nom affiché, mots qui les appellent, éléments (posés à l'origine, base à z = 0).
    public static let readyPieces: [(name: String, words: [String], elements: [FreeElement])] = [
        ("Charnière", ["charnière", "charniere"], hingeLeaf()),
        ("Clip", ["clip", "clips", "agrafe"], clip()),
        ("Ergot de centrage", ["ergot", "pion de centrage", "plot de centrage"], [
            FreeElement(shape: .cylinder, width: 4, height: 4),
            FreeElement(shape: .cone, width: 4, length: 2.4, height: 1.5, z: 3.95),
        ]),
        ("Nervure", ["nervure", "renfort"], [FreeElement(shape: .box, width: 30, length: 2, height: 8, x: 0)]),
        ("Passe-câble", ["passe-câble", "passe câble", "passe-cable", "passe cable", "œillet", "oeillet"], [
            FreeElement(shape: .cylinder, width: 14, height: 6, holes: [FreeHole(diameter: 7)]),
            FreeElement(shape: .box, width: 8, length: 1.5, height: 7, x: 5.5, z: -0.5, cut: true),
        ]),
        ("Crochet", ["crochet", "patère", "patere"], [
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
