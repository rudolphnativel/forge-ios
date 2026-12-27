import Foundation

/// Pièces de sécurité (F-49) : Forge ne les fabrique jamais, quelle que soit l'IA qui a lu la demande.
public enum SafetyRules {
    /// Mots qui désignent une pièce dont la casse peut blesser.
    public static let blockedTerms: [String] = [
        "frein", "freinage", "étrier", "direction", "rotule de direction", "ceinture", "siège enfant", "siege enfant",
        "airbag", "coussin gonflable", "carburant", "essence", "réservoir", "durite de frein", "cric", "levage",
        "chandelle", "harnais", "mousqueton", "escalade", "casque",
    ]

    /// Renvoie le mot trouvé si la demande vise une pièce de sécurité, sinon `nil`.
    public static func blockedTerm(in request: String) -> String? {
        let text = request.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
        for term in blockedTerms {
            let t = term.folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
            if text.range(of: "\\b\(NSRegularExpression.escapedPattern(for: t))s?\\b", options: .regularExpression) != nil {
                return term
            }
        }
        return nil
    }

    public static func refusal(for term: String) -> String {
        "Forge ne fabrique pas de pièce de sécurité (\(term)). Une pièce imprimée peut casser sans prévenir : achète la pièce d'origine."
    }

    /// Rappel affiché à chaque export.
    public static let exportReminder = "Pièce non structurelle uniquement : jamais pour le freinage, la direction, une ceinture, un siège enfant ou le levage."
}

/// Variantes d'une pièce (F-21, F-22).
public enum PartVariant: String, Sendable, Codable, CaseIterable {
    /// La pièce normale.
    case standard
    /// Dépannage : imprimée vite, pour repartir, avant la bonne pièce.
    case provisional
    /// Fusible : elle casse avant l'objet qu'elle protège.
    case fuse

    public var label: String {
        switch self {
        case .standard: "Normale"
        case .provisional: "Dépannage rapide"
        case .fuse: "Pièce fusible"
        }
    }

    public var explanation: String {
        switch self {
        case .standard: "La pièce solide, pour durer."
        case .provisional: "Imprimée vite (couches épaisses, peu de remplissage) pour repartir aujourd'hui. Refais la normale ensuite."
        case .fuse: "Plus fine exprès : si ça force, c'est elle qui casse, pas l'objet. Garde-en une d'avance."
        }
    }

    /// Fiche de réglages adaptée à la variante.
    public func adapt(_ sheet: PrintSheet) -> PrintSheet {
        var s = sheet
        switch self {
        case .standard:
            break
        case .provisional:
            s.walls = 2
            s.infillPercent = 10
            s.notes.append("Dépannage : hauteur de couche 0,28 mm, vitesse rapide. Pièce provisoire, à remplacer.")
        case .fuse:
            s.walls = 2
            s.infillPercent = 15
            s.material = "PLA"
            s.notes.append("Fusible : PLA cassant exprès, paroi fine. Imprime-en deux.")
        }
        return s
    }

    /// Réglages du bouchon adaptés : le fusible a une paroi plus fine pour céder le premier.
    public func adapt(_ settings: PlugSettings) -> PlugSettings {
        var s = settings
        if self == .fuse {
            s.wallThickness = 0.8
            s.lipThickness = min(s.lipThickness, 0.8)
        }
        return s
    }
}

extension Contour {
    /// Le feutre (F-18) : on élargit le trou seulement là où la pièce frotte. Les points du contour
    /// proches de `spot` reculent vers l'extérieur de `amount` (au centre), avec un raccord doux
    /// sur `radius` ; le reste ne bouge pas. Le bouchon, construit dans ce trou, perd donc de la matière
    /// à cet endroit seulement.
    public func relieved(near spot: Vec2, radius: Double, amount: Double) -> Contour {
        let c = counterClockwise
        let n = c.count
        guard n >= 3, radius > 0, amount != 0 else { return c }
        let pts = c.points
        var out = pts
        for i in 0..<n {
            let d = pts[i].distance(to: spot)
            guard d < radius else { continue }
            let prev = pts[(i + n - 1) % n], next = pts[(i + 1) % n]
            let tangent = (next - prev).normalized
            let outward = Vec2(tangent.y, -tangent.x)
            let weight = 0.5 * (1 + cos(Double.pi * d / radius))
            out[i] = pts[i] + outward * (amount * weight)
        }
        return Contour(out)
    }
}
