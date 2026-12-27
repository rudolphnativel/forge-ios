import Foundation

/// Ce que vaut une mesure (F-05) : Forge dit franchement à quoi sert le scan.
public enum ScanConfidence: Int, Sendable, Codable, Comparable {
    /// La forme générale est juste, pas les cotes : il faut mesurer avant d'emboîter.
    case formOnly = 0
    /// Assez juste pour une pièce posée ou collée, pas pour un emboîtement serré.
    case goodToPlace = 1
    /// Au moins une cote vient du pied à coulisse : la pièce peut s'emboîter.
    case goodToFit = 2

    public static func < (a: ScanConfidence, b: ScanConfidence) -> Bool { a.rawValue < b.rawValue }

    public var title: String {
        switch self {
        case .formOnly: "Forme seulement"
        case .goodToPlace: "Bon pour poser"
        case .goodToFit: "Bon pour emboîter"
        }
    }

    public var explanation: String {
        switch self {
        case .formOnly: "Le scan donne la forme, pas la taille exacte. Mesure une cote au pied à coulisse avant d'imprimer."
        case .goodToPlace: "Assez juste pour une pièce posée ou collée. Pour qu'elle s'emboîte, corrige une cote au pied à coulisse."
        case .goodToFit: "Une cote vient du pied à coulisse : la pièce est faite pour s'emboîter."
        }
    }
}

/// Règles de confiance (spécification, partie 7 et hypothèse 14). Cotes en millimètres.
public enum ScanAssessment {
    /// En dessous de ce diamètre, le scan ne suffit jamais : on passe au plan de mesure.
    public static let minScannedSize = 15.0
    /// Au-delà de cet écart au plan, le bord relevé est trop irrégulier pour un emboîtement.
    public static let maxPlanarityForPlacing = 2.0

    /// - Parameters:
    ///   - size: plus petite dimension du trou ou de l'objet (mm).
    ///   - planarityError: écart moyen du bord au plan (mm), `nil` pour une saisie manuelle.
    ///   - measured: vrai si au moins une cote a été saisie au pied à coulisse.
    public static func confidence(size: Double, planarityError: Double?, measured: Bool) -> ScanConfidence {
        if measured || planarityError == nil { return .goodToFit }
        if size < minScannedSize { return .formOnly }
        if let e = planarityError, e > maxPlanarityForPlacing { return .formOnly }
        return .goodToPlace
    }

    /// Vrai si Forge doit proposer d'office le plan de mesure (F-06).
    public static func needsMeasurementPlan(size: Double, planarityError: Double?) -> Bool {
        confidence(size: size, planarityError: planarityError, measured: false) == .formOnly
    }
}

/// Où sera la pièce : sert à choisir la matière (F-20).
public enum PartUse: String, Sendable, Codable, CaseIterable {
    case carSun      // voiture au soleil (tableau de bord, plage arrière, extérieur)
    case carShade    // voiture à l'ombre (habitacle bas, coffre)
    case outdoor     // dehors (jardin, vélo)
    case home        // maison, intérieur
    case flexible    // pièce souple (joint, butée)

    public var label: String {
        switch self {
        case .carSun: "Voiture, au soleil"
        case .carShade: "Voiture, à l'ombre"
        case .outdoor: "Dehors"
        case .home: "Maison"
        case .flexible: "Pièce souple"
        }
    }

    /// Matière conseillée (nom court) : jamais PLA ni PETG au soleil d'une voiture.
    public var recommendedMaterial: String {
        switch self {
        case .carSun, .outdoor: "ASA"
        case .carShade: "PETG"
        case .home: "PLA"
        case .flexible: "TPU"
        }
    }

    /// Matières à déconseiller pour cet usage.
    public var discouraged: [String] {
        switch self {
        case .carSun: ["PLA", "PETG"]
        case .outdoor: ["PLA"]
        case .carShade: ["PLA"]
        case .home, .flexible: []
        }
    }
}

/// Fiche de réglages jointe au fichier (F-20) : ce que le logiciel d'impression doit savoir.
public struct PrintSheet: Sendable, Equatable {
    public var material: String
    public var orientation: String
    public var walls: Int
    public var infillPercent: Int
    public var notes: [String]

    public init(material: String, orientation: String, walls: Int, infillPercent: Int, notes: [String]) {
        self.material = material
        self.orientation = orientation
        self.walls = walls
        self.infillPercent = infillPercent
        self.notes = notes
    }

    /// Fiche d'un bouchon : lèvre à plat sur le plateau, compensation des trous à zéro (Forge l'a déjà faite).
    public static func plug(use: PartUse, snapFit: Bool) -> PrintSheet {
        var notes = ["Compensation des trous à 0 dans le logiciel d'impression : Forge a déjà compté le jeu."]
        let material = use.recommendedMaterial
        if material == "ASA" || material == "ABS" { notes.append("Bordure (brim) de 5 mm et enceinte fermée si possible : l'ASA se rétracte.") }
        if snapFit { notes.append("Clip : au moins 3 parois, la pièce reste couchée pour que le clip ne casse pas entre les couches.") }
        return PrintSheet(material: material,
                          orientation: "Lèvre à plat sur le plateau (déjà orientée par Forge)",
                          walls: snapFit ? 4 : 3,
                          infillPercent: snapFit ? 40 : 25,
                          notes: notes)
    }

    /// Texte lisible, joint à l'export.
    public var text: String {
        var lines = [
            "Fiche de réglages Forge",
            "Matière : \(material)",
            "Orientation : \(orientation)",
            "Parois : \(walls)",
            "Remplissage : \(infillPercent) %",
        ]
        lines += notes.map { "• " + $0 }
        return lines.joined(separator: "\n")
    }
}
