import Foundation

// MARK: - Texte en relief ou gravé (F-63)
//
// Police « bâton » en traits droits, dessinée sur une grille de 4 × 6 : chaque trait devient une
// petite boîte aux cotes. Lisible à l'impression dès 5 mm de haut, sans police système (GeometryKit
// reste pur Swift). Les lettres accentuées perdent leur accent ; les signes inconnus deviennent un espace.

extension FreePart {
    /// Traits de chaque signe : (x1, y1, x2, y2) sur une grille de 4 de large et 6 de haut.
    static let strokeFont: [Character: [(Double, Double, Double, Double)]] = [
        "A": [(0, 0, 0, 4), (0, 4, 2, 6), (2, 6, 4, 4), (4, 4, 4, 0), (0, 3, 4, 3)],
        "B": [(0, 0, 0, 6), (0, 6, 3, 6), (3, 6, 4, 5), (4, 5, 3, 3), (0, 3, 3, 3), (3, 3, 4, 2), (4, 2, 4, 1), (4, 1, 3, 0), (3, 0, 0, 0)],
        "C": [(4, 6, 0, 6), (0, 6, 0, 0), (0, 0, 4, 0)],
        "D": [(0, 0, 0, 6), (0, 6, 3, 6), (3, 6, 4, 5), (4, 5, 4, 1), (4, 1, 3, 0), (3, 0, 0, 0)],
        "E": [(4, 6, 0, 6), (0, 6, 0, 0), (0, 0, 4, 0), (0, 3, 3, 3)],
        "F": [(4, 6, 0, 6), (0, 6, 0, 0), (0, 3, 3, 3)],
        "G": [(4, 6, 0, 6), (0, 6, 0, 0), (0, 0, 4, 0), (4, 0, 4, 3), (4, 3, 2, 3)],
        "H": [(0, 0, 0, 6), (4, 0, 4, 6), (0, 3, 4, 3)],
        "I": [(2, 0, 2, 6), (1, 6, 3, 6), (1, 0, 3, 0)],
        "J": [(4, 6, 4, 0), (4, 0, 0, 0), (0, 0, 0, 2)],
        "K": [(0, 0, 0, 6), (4, 6, 0, 3), (0, 3, 4, 0)],
        "L": [(0, 6, 0, 0), (0, 0, 4, 0)],
        "M": [(0, 0, 0, 6), (0, 6, 2, 3), (2, 3, 4, 6), (4, 6, 4, 0)],
        "N": [(0, 0, 0, 6), (0, 6, 4, 0), (4, 0, 4, 6)],
        "O": [(0, 0, 0, 6), (0, 6, 4, 6), (4, 6, 4, 0), (4, 0, 0, 0)],
        "P": [(0, 0, 0, 6), (0, 6, 4, 6), (4, 6, 4, 3), (4, 3, 0, 3)],
        "Q": [(0, 0, 0, 6), (0, 6, 4, 6), (4, 6, 4, 0), (4, 0, 0, 0), (2, 2, 4, -1)],
        "R": [(0, 0, 0, 6), (0, 6, 4, 6), (4, 6, 4, 3), (4, 3, 0, 3), (1, 3, 4, 0)],
        "S": [(4, 6, 0, 6), (0, 6, 0, 3), (0, 3, 4, 3), (4, 3, 4, 0), (4, 0, 0, 0)],
        "T": [(0, 6, 4, 6), (2, 6, 2, 0)],
        "U": [(0, 6, 0, 0), (0, 0, 4, 0), (4, 0, 4, 6)],
        "V": [(0, 6, 2, 0), (2, 0, 4, 6)],
        "W": [(0, 6, 1, 0), (1, 0, 2, 3), (2, 3, 3, 0), (3, 0, 4, 6)],
        "X": [(0, 0, 4, 6), (0, 6, 4, 0)],
        "Y": [(0, 6, 2, 3), (4, 6, 2, 3), (2, 3, 2, 0)],
        "Z": [(0, 6, 4, 6), (4, 6, 0, 0), (0, 0, 4, 0)],
        "0": [(0, 0, 0, 6), (0, 6, 4, 6), (4, 6, 4, 0), (4, 0, 0, 0), (0, 0, 4, 6)],
        "1": [(1, 5, 2, 6), (2, 6, 2, 0), (1, 0, 3, 0)],
        "2": [(0, 6, 4, 6), (4, 6, 4, 3), (4, 3, 0, 3), (0, 3, 0, 0), (0, 0, 4, 0)],
        "3": [(0, 6, 4, 6), (4, 6, 4, 0), (4, 0, 0, 0), (1, 3, 4, 3)],
        "4": [(0, 6, 0, 3), (0, 3, 4, 3), (4, 6, 4, 0)],
        "5": [(4, 6, 0, 6), (0, 6, 0, 3), (0, 3, 4, 3), (4, 3, 4, 0), (4, 0, 0, 0)],
        "6": [(4, 6, 0, 6), (0, 6, 0, 0), (0, 0, 4, 0), (4, 0, 4, 3), (4, 3, 0, 3)],
        "7": [(0, 6, 4, 6), (4, 6, 1, 0)],
        "8": [(0, 0, 0, 6), (0, 6, 4, 6), (4, 6, 4, 0), (4, 0, 0, 0), (0, 3, 4, 3)],
        "9": [(4, 3, 0, 3), (0, 3, 0, 6), (0, 6, 4, 6), (4, 6, 4, 0), (4, 0, 0, 0)],
        "-": [(1, 3, 3, 3)],
        "+": [(0, 3, 4, 3), (2, 1, 2, 5)],
        ".": [(2, 0, 2, 0.6)],
        "/": [(0, 0, 4, 6)],
    ]

    /// Un texte en traits, centré sur (x, y), posé à la hauteur z : relief (ajouté) ou gravure (creusée).
    /// `size` est la hauteur des lettres en mm ; `depth` la hauteur du relief ou la profondeur de gravure.
    public static func strokeText(_ text: String, size: Double, depth: Double, x: Double = 0, y: Double = 0, z: Double,
                                  engraved: Bool = false) -> [FreeElement] {
        let letters = Array(text.uppercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr")))
        guard !letters.isEmpty, size > 0 else { return [] }
        let unit = size / 6
        let stroke = max(0.8, unit * 0.9)
        let advance = 5.5 * unit
        let total = Double(letters.count - 1) * advance + 4 * unit
        var out: [FreeElement] = []
        for (k, ch) in letters.enumerated() {
            guard let strokes = strokeFont[ch] else { continue }
            let ox = x - total / 2 + Double(k) * advance, oy = y - size / 2
            for (x1, y1, x2, y2) in strokes {
                let a = Vec2(ox + x1 * unit, oy + y1 * unit), b = Vec2(ox + x2 * unit, oy + y2 * unit)
                let mid = (a + b) / 2
                let length = a.distance(to: b) + stroke
                let angle = atan2(b.y - a.y, b.x - a.x) * 180 / .pi
                var e = FreeElement(shape: .box, width: length, length: stroke, height: engraved ? depth + 1 : depth,
                                    cornerRadius: stroke / 2 - 0.01, x: mid.x, y: mid.y,
                                    z: engraved ? z - depth : z - 0.05, rotation: angle)
                if engraved { e.cut = true }
                out.append(e)
            }
        }
        return out
    }
}
