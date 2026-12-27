import Foundation

/// La pièce porte sa recette (F-24) : un court code en relief, lisible à l'œil, qui permet de la refaire
/// même si l'app a été effacée. Exemple : « V2 J25 » = version 2, jeu de 0,25 mm.
public enum Recipe {
    /// Code d'un bouchon : version et jeu en centièmes de millimètre.
    public static func code(version: Int, clearance: Double) -> String {
        "V\(version) J\(Int((clearance * 100).rounded()))"
    }

    /// Relit un code ; `nil` s'il ne suit pas le format.
    public static func parse(_ code: String) -> (version: Int, clearance: Double)? {
        let parts = code.uppercased().split(separator: " ")
        guard parts.count == 2, parts[0].first == "V", parts[1].first == "J",
              let v = Int(parts[0].dropFirst()), let j = Int(parts[1].dropFirst()) else { return nil }
        return (v, Double(j) / 100)
    }

    /// Police de 3 × 5 points pour les caractères du code.
    static let font: [Character: [String]] = [
        "0": ["###", "#.#", "#.#", "#.#", "###"],
        "1": [".#.", "##.", ".#.", ".#.", "###"],
        "2": ["###", "..#", "###", "#..", "###"],
        "3": ["###", "..#", "###", "..#", "###"],
        "4": ["#.#", "#.#", "###", "..#", "..#"],
        "5": ["###", "#..", "###", "..#", "###"],
        "6": ["###", "#..", "###", "#.#", "###"],
        "7": ["###", "..#", "..#", "..#", "..#"],
        "8": ["###", "#.#", "###", "#.#", "###"],
        "9": ["###", "#.#", "###", "..#", "###"],
        "V": ["#.#", "#.#", "#.#", "#.#", ".#."],
        "J": ["..#", "..#", "..#", "#.#", "###"],
        " ": ["...", "...", "...", "...", "..."],
    ]

    /// Largeur du texte en relief (mm) pour un pas de point donné.
    public static func width(of text: String, dot: Double = 0.9) -> Double {
        Double(max(text.count * 4 - 1, 0)) * dot
    }

    /// Le code en relief : un plot carré par point allumé, posé sur z = `base`, centré en (0, 0).
    public static func emboss(_ text: String, dot: Double = 0.9, height: Double = 0.4, base: Double = 0) -> Mesh {
        var m = Mesh()
        let total = width(of: text, dot: dot)
        for (i, ch) in text.uppercased().enumerated() {
            guard let rows = font[ch] else { continue }
            for (r, row) in rows.enumerated() {
                for (c, cell) in row.enumerated() where cell == "#" {
                    let x = (Double(i * 4 + c) + 0.5) * dot - total / 2
                    let y = (2 - Double(r)) * dot
                    // Plot légèrement plus petit que le pas : les plots voisins ne se touchent pas.
                    m.append(extrude(.roundedRectangle(width: dot * 0.9, height: dot * 0.9, cornerRadius: 0.1, segmentsPerCorner: 2),
                                     from: base - 0.05, to: base + height)
                        .translated(by: Vec3(x, y, 0)))
                }
            }
        }
        return m
    }
}
