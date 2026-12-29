import Foundation

// Les portes de la rue (F-111) : précédents qui appuient la demande, phrases de la notice (R-24),
// et différences d'une porte changée (R-26).

/// Réponse à trois choix.
public enum Answer: String, Codable, Sendable, CaseIterable {
    case yes, no, unknown
    public var label: String {
        switch self { case .yes: "Oui"; case .no: "Non"; case .unknown: "Je ne sais pas" }
    }
}

/// Une porte semblable dans la rue.
public struct Precedent: Codable, Sendable, Equatable, Identifiable {
    public enum Place: String, Codable, Sendable, CaseIterable {
        case opposite, nextDoor, endOfStreet, elsewhere
        public var label: String {
            switch self {
            case .opposite: "en face"
            case .nextDoor: "chez la voisine"
            case .endOfStreet: "au bout de la rue"
            case .elsewhere: "dans la rue"
            }
        }
        var order: Int { Place.allCases.firstIndex(of: self) ?? 0 }
    }

    public var id: UUID
    /// Photo prise depuis la rue (dossier de la maison), sans position.
    public var photo: String?
    public var place: Place
    public var streetNumber: String?
    public var authorized: Answer
    public var authorizedYear: Int?
    public var authorizedDate: Date?
    public var likeness: String
    private var retainedValue: Bool
    public var createdAt: Date

    public init(id: UUID = UUID(), photo: String? = nil, place: Place = .opposite, streetNumber: String? = nil,
                authorized: Answer = .unknown, authorizedYear: Int? = nil, authorizedDate: Date? = nil,
                likeness: String = "", retained: Bool? = nil, createdAt: Date = Date()) {
        self.id = id; self.photo = photo; self.place = place; self.streetNumber = streetNumber
        self.authorized = authorized; self.authorizedYear = authorizedYear; self.authorizedDate = authorizedDate
        self.likeness = likeness; self.retainedValue = retained ?? (authorized != .no); self.createdAt = createdAt
    }

    /// Retenue pour la notice : jamais si la mairie l'a refusée.
    public var retained: Bool {
        get { authorized != .no && retainedValue }
        set { retainedValue = newValue }
    }

    /// Numéro valide : 1 à 10 caractères, chiffres, espaces, « bis », « ter ».
    public static func isValidNumber(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard (1...10).contains(t.count) else { return false }
        let rest = t.lowercased().replacingOccurrences(of: "bis", with: "").replacingOccurrences(of: "ter", with: "")
        return rest.allSatisfy { $0.isNumber || $0 == " " } && t.first?.isNumber == true
    }

    var numberValue: Int { Int(streetNumber?.prefix { $0.isNumber } ?? "") ?? Int.max }
}

/// Phrases de la notice (R-24).
public enum PrecedentText {
    public static let warning = "Un précédent aide mais ne donne pas droit : l'architecte des Bâtiments de France juge chaque façade."
    public static let noneRetained = "Aucune porte retenue : la notice n'en parle pas."

    /// Précédents retenus, dans l'ordre de la notice.
    public static func retained(_ list: [Precedent]) -> [Precedent] {
        list.filter(\.retained).sorted {
            ($0.place.order, $0.numberValue) < ($1.place.order, $1.numberValue)
        }
    }

    /// Une phrase par précédent retenu, puis l'avertissement. Vide si aucun n'est retenu.
    public static func sentences(_ list: [Precedent], calendar: Calendar = Calendar(identifier: .gregorian)) -> [String] {
        let kept = retained(list)
        guard !kept.isEmpty else { return [] }
        var out = kept.map { p -> String in
            let aspect = p.likeness.isEmpty ? "Menuiserie de même aspect" : "Menuiserie de même aspect (\(p.likeness))"
            let state: String
            switch p.authorized {
            case .unknown: state = "autorisation non vérifiée"
            default:
                if let d = p.authorizedDate {
                    let c = calendar.dateComponents([.day, .month, .year], from: d)
                    state = String(format: "autorisée le %02d/%02d/%04d", c.day ?? 0, c.month ?? 0, c.year ?? 0)
                } else if let y = p.authorizedYear {
                    state = "autorisée en \(y)"
                } else {
                    state = "autorisée"
                }
            }
            if let n = p.streetNumber?.trimmingCharacters(in: .whitespaces), !n.isEmpty {
                return p.place == .elsewhere
                    ? "\(aspect) au n° \(n) de la rue (\(state))."
                    : "\(aspect) au n° \(n) de la rue (\(p.place.label), \(state))."
            }
            return "\(aspect) \(p.place.label) (\(state))."
        }
        out.append(warning)
        return out
    }
}

extension OpeningReplacement {
    /// Différences avec la porte d'avant (R-26). Vide : à l'identique.
    public func differences(colorBefore: String, shapeChanged: Bool = false) -> [String] {
        func norm(_ s: String) -> String {
            s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        var list: [String] = []
        if materialBefore != materialAfter { list.append("la matière change : \(materialBefore) → \(materialAfter)") }
        if norm(colorBefore) != norm(colorAfter) { list.append("la couleur change : \(colorBefore) → \(colorAfter)") }
        if shapeChanged { list.append("la forme change") }
        return list
    }
}

extension Building {
    /// Portes semblables de la rue (F-111).
    public var precedents: [Precedent] {
        get { precedentList ?? [] }
        set { precedentList = newValue.isEmpty ? nil : newValue }
    }

    /// Photos du dossier par code de pièce (« DPC7 », « DPC8 ») : fichier dans le dossier de la maison.
    public var dossierPhotos: [String: String] {
        get { dossierPhotoFiles ?? [:] }
        set { dossierPhotoFiles = newValue.isEmpty ? nil : newValue }
    }
}
