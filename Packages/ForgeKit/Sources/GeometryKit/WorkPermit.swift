import Foundation

// Formalité et pièces par projet (F-106), porte ou fenêtre changée (F-103).
// Toujours « probable » : jamais « conforme ». Sources lues le 29/12/2026 (service-public.fr).

/// Ce que le projet change.
public enum WorkKind: String, Codable, Sendable, CaseIterable {
    case doorOrWindow, roof, extensionOrPorch
    public var label: String {
        switch self {
        case .doorOrWindow: "Une porte ou une fenêtre"
        case .roof: "Le toit (lucarnes, fenêtres de toit)"
        case .extensionOrPorch: "Une extension, un porche ou un garage"
        }
    }
}

/// Réponses du questionnaire « Quelle formalité ? » (E-33).
public struct WorkQuestions: Codable, Sendable, Equatable {
    public var kind: WorkKind
    /// Même modèle, même matière, même couleur, mêmes dimensions.
    public var identical: Bool
    /// Visible depuis la rue ou un espace public.
    public var visibleFromStreet: Bool
    /// Secteur protégé (abords d'un monument historique, site patrimonial) : `nil` = ne sait pas.
    public var protectedSector: Bool?
    /// Surface créée (m²), pour une extension.
    public var createdArea: Double
    /// Surface de plancher totale après travaux (m²).
    public var totalAfter: Double
    /// Terrain en zone urbaine d'un PLU.
    public var urbanZone: Bool?

    public init(kind: WorkKind, identical: Bool = false, visibleFromStreet: Bool = true, protectedSector: Bool? = nil,
                createdArea: Double = 0, totalAfter: Double = 0, urbanZone: Bool? = nil) {
        self.kind = kind; self.identical = identical; self.visibleFromStreet = visibleFromStreet
        self.protectedSector = protectedSector; self.createdArea = createdArea; self.totalAfter = totalAfter; self.urbanZone = urbanZone
    }
}

/// Formalité probable d'un projet et pièces à joindre.
public struct WorkAdvice: Equatable, Sendable {
    public var kind: PermitKind
    public var architectRequired: Bool
    public var reason: String
    /// Formulaire (« cerfa 16702*03 » pour une déclaration préalable de maison individuelle).
    public var form: String?
    public var documents: [String]
    /// Avis de l'architecte des Bâtiments de France : délai porté à 2 mois.
    public var needsArchitectOfFrance: Bool
    public var delay: String?
    public var notes: [String]
    public var source: String
}

extension PermitRules {
    /// Nom complet d'une pièce du dossier.
    public static func documentTitle(_ code: String) -> String {
        switch code {
        case "DPC1": "Plan de situation"
        case "DPC2": "Plan de masse"
        case "DPC3": "Plan en coupe"
        case "DPC4": "Plan des façades et des toitures, avant et après"
        case "DPC5": "Aspect extérieur (produit, matière, couleur)"
        case "DPC6": "Insertion dans l'environnement"
        case "DPC7": "Photo de près"
        case "DPC8": "Photo de loin"
        case "DPC11": "Notice des matériaux"
        default: code
        }
    }

    /// Formalité probable et pièces d'un projet (F-106).
    public static func advice(for q: WorkQuestions) -> WorkAdvice {
        let protected = q.protectedSector ?? false
        let photos = q.visibleFromStreet || protected
        var notes: [String] = []
        if q.protectedSector == nil {
            notes.append("Secteur protégé : je ne sais pas. Cherche-le à partir de l'adresse ou demande en mairie.")
        }
        switch q.kind {
        case .doorOrWindow:
            if q.identical && !protected {
                return WorkAdvice(kind: .none, architectRequired: false,
                                  reason: "Remplacement à l'identique (même modèle, matière, couleur et dimensions) : pas de dossier probable.",
                                  form: nil, documents: [], needsArchitectOfFrance: false, delay: nil, notes: notes,
                                  source: "service-public.fr F31473")
            }
            var docs = ["DPC1", "DPC4", "DPC5"]
            if photos { docs += ["DPC6", "DPC7", "DPC8"] }
            if protected { docs.append("DPC11"); notes.append("Demande l'avis avant de poser ta porte : l'architecte des Bâtiments de France peut refuser.") }
            return WorkAdvice(kind: .declaration, architectRequired: false,
                              reason: q.identical
                                ? "En secteur protégé, même un remplacement à l'identique se déclare en général."
                                : "Une porte ou une fenêtre d'un autre modèle change l'aspect extérieur : déclaration préalable.",
                              form: "cerfa 16702*03", documents: docs, needsArchitectOfFrance: protected,
                              delay: protected ? "2 mois (avis des Bâtiments de France)" : "1 mois",
                              notes: notes, source: "service-public.fr F36762")
        case .roof:
            var docs = ["DPC1", "DPC2", "DPC4", "DPC5"]
            if photos { docs += ["DPC6", "DPC7", "DPC8"] }
            if protected { docs.append("DPC11") }
            if q.createdArea > 0 { notes.append("Une lucarne peut créer de la surface de plancher sous le toit : elle compte dans les seuils.") }
            return WorkAdvice(kind: .declaration, architectRequired: q.totalAfter > architectThreshold,
                              reason: "Des lucarnes changent l'aspect du toit : déclaration préalable en général.",
                              form: "cerfa 16702*03", documents: docs, needsArchitectOfFrance: protected,
                              delay: protected ? "2 mois (avis des Bâtiments de France)" : "1 mois",
                              notes: notes, source: "service-public.fr F36762")
        case .extensionOrPorch:
            let base = advice(newHouse: false, created: q.createdArea, totalAfter: q.totalAfter, urbanZone: q.urbanZone)
            var docs: [String] = []
            switch base.kind {
            case .none: break
            case .declaration:
                docs = ["DPC1", "DPC2", "DPC3", "DPC4", "DPC5"] + (photos ? ["DPC6", "DPC7", "DPC8"] : []) + (protected ? ["DPC11"] : [])
            case .buildingPermit:
                docs = documents(for: .buildingPermit).map(\.code)
            }
            return WorkAdvice(kind: base.kind == .none && protected ? .declaration : base.kind,
                              architectRequired: base.architectRequired, reason: base.reason,
                              form: base.kind == .buildingPermit ? "cerfa 13406" : (base.kind == .declaration || protected ? "cerfa 16702*03" : nil),
                              documents: docs, needsArchitectOfFrance: protected,
                              delay: protected ? "2 mois (avis des Bâtiments de France)" : (base.kind == .buildingPermit ? "2 mois" : (base.kind == .declaration ? "1 mois" : nil)),
                              notes: notes, source: "service-public.fr F20568")
        }
    }
}

/// Porte ou fenêtre achetée, posée dans une baie (F-103) : photo du magasin, coins, cotes.
public struct OpeningReplacement: Codable, Sendable, Equatable {
    /// Photo du produit (fichier dans le dossier de la maison).
    public var productPhoto: String
    public var productPhotoSize: Vec2
    /// Coins du produit sur sa photo : haut gauche, haut droit, bas droit, bas gauche (pixels).
    public var productCorners: [Vec2]
    /// Cotes du produit (mm), lues sur la fiche du magasin.
    public var width: Double?
    public var height: Double?
    public var materialBefore: String
    public var materialAfter: String
    public var colorAfter: String
    /// Couleur de la porte d'avant (« marron »), pour la notice. Optionnel pour relire les anciennes fiches.
    public var colorBefore: String?

    public init(productPhoto: String, productPhotoSize: Vec2, materialBefore: String = "Bois", materialAfter: String = "Aluminium", colorAfter: String = "Gris anthracite") {
        self.productPhoto = productPhoto; self.productPhotoSize = productPhotoSize
        let w = productPhotoSize.x, h = productPhotoSize.y
        self.productCorners = [Vec2(w * 0.2, h * 0.08), Vec2(w * 0.8, h * 0.08), Vec2(w * 0.8, h * 0.92), Vec2(w * 0.2, h * 0.92)]
        self.materialBefore = materialBefore; self.materialAfter = materialAfter; self.colorAfter = colorAfter
    }

    /// Alerte si le produit et la baie diffèrent de plus de 2 cm (« ta porte fait 90 × 215, la baie 85 × 205 »).
    public func fitWarning(bayWidth: Double, bayHeight: Double) -> String? {
        guard let w = width, let h = height else { return nil }
        guard abs(w - bayWidth) > 20 || abs(h - bayHeight) > 20 else { return nil }
        func cm(_ v: Double) -> String { String(Int((v / 10).rounded())) }
        return "Ta porte fait \(cm(w)) × \(cm(h)), la baie \(cm(bayWidth)) × \(cm(bayHeight)) : vérifie avec le magasin avant de déposer."
    }

    /// Bois vers alu, ou une autre couleur : ce n'est pas à l'identique.
    public var isIdentical: Bool { differences(colorBefore: colorBefore ?? colorAfter).isEmpty }
}

extension Facade {
    /// Coins de la baie de référence (la porte) sur la photo d'origine, pour y poser le produit.
    public var bayCornersOnPhoto: [Vec2]? {
        guard let r = reference, let h = toPhoto else { return nil }
        let x0 = min(r.a.x, r.b.x), x1 = max(r.a.x, r.b.x), y0 = min(r.a.y, r.b.y), y1 = max(r.a.y, r.b.y)
        return [Vec2(x0, y0), Vec2(x1, y0), Vec2(x1, y1), Vec2(x0, y1)].map(h.apply)
    }
}
