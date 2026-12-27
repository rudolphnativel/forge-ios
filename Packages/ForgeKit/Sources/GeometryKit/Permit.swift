import Foundation

/// Dossier de mairie (F-34) : type de dossier probable et pièces à fournir.
/// Aide seulement : la mairie fait foi, et les plans sont à relire et valider par l'utilisateur ou un professionnel.
public enum PermitKind: String, Codable, Sendable {
    case none, declaration, buildingPermit

    public var label: String {
        switch self {
        case .none: "Pas de formalité probable"
        case .declaration: "Déclaration préalable de travaux"
        case .buildingPermit: "Permis de construire"
        }
    }
}

public struct PermitAdvice: Equatable, Sendable {
    public var kind: PermitKind
    public var architectRequired: Bool
    public var reason: String
}

public enum PermitRules {
    /// Seuil au-delà duquel un architecte est obligatoire (surface de plancher totale après travaux, m²).
    public static let architectThreshold = 150.0

    /// Type de dossier probable.
    /// - Parameters:
    ///   - newHouse: maison neuve (sinon extension d'une maison existante)
    ///   - created: surface créée (m²)
    ///   - totalAfter: surface de plancher totale après travaux (m²)
    ///   - urbanZone: terrain en zone urbaine d'un plan local d'urbanisme (`nil` : ne sait pas, on suppose non)
    public static func advice(newHouse: Bool, created: Double, totalAfter: Double, urbanZone: Bool?) -> PermitAdvice {
        let over = totalAfter > architectThreshold
        if newHouse {
            return PermitAdvice(kind: .buildingPermit, architectRequired: over,
                                reason: "Une maison neuve demande un permis de construire.")
        }
        if created <= 5 {
            return PermitAdvice(kind: .none, architectRequired: false,
                                reason: "Moins de 5 m² créés : en général aucune formalité, sauf secteur protégé.")
        }
        let limit = urbanZone == true ? 40.0 : 20.0
        if created <= limit {
            // Entre 20 et 40 m² en zone urbaine, le permis revient si le total dépasse 150 m².
            if urbanZone == true, created > 20, over {
                return PermitAdvice(kind: .buildingPermit, architectRequired: true,
                                    reason: "Plus de 20 m² créés et plus de 150 m² au total : permis de construire et architecte.")
            }
            return PermitAdvice(kind: .declaration, architectRequired: false,
                                reason: "Jusqu'à \(Int(limit)) m² créés : déclaration préalable.")
        }
        return PermitAdvice(kind: .buildingPermit, architectRequired: over,
                            reason: "Plus de \(Int(limit)) m² créés : permis de construire.")
    }

    /// Pièces habituelles du dossier, avec leur code.
    public static func documents(for kind: PermitKind) -> [(code: String, title: String)] {
        switch kind {
        case .none: []
        case .declaration:
            [("DPC1", "Plan de situation"), ("DPC2", "Plan de masse"), ("DPC3", "Plan en coupe"),
             ("DPC4", "Plan des façades et des toitures"), ("DPC6", "Insertion dans l'environnement"),
             ("DPC7", "Photo de près"), ("DPC8", "Photo de loin")]
        case .buildingPermit:
            [("PCMI1", "Plan de situation"), ("PCMI2", "Plan de masse"), ("PCMI3", "Plan en coupe"),
             ("PCMI4", "Notice du projet"), ("PCMI5", "Plan des façades et des toitures"),
             ("PCMI6", "Insertion dans l'environnement"), ("PCMI7", "Photo de près"), ("PCMI8", "Photo de loin")]
        }
    }

    /// Relecture de forme d'un plan : ce qui manque (nord, parcelle…).
    public static func formIssues(_ b: Building) -> [String] {
        var issues: [String] = []
        if b.north == nil { issues.append("Le nord n'est pas indiqué : relève-le à la boussole.") }
        if b.parcel == nil { issues.append("La parcelle n'est pas renseignée : cherche l'adresse du terrain.") }
        if b.rooms.isEmpty { issues.append("Aucune salle dessinée.") }
        return issues
    }
}

extension Building {
    /// Plan de masse en SVG : la parcelle et l'emprise de la maison (centrée sur la parcelle), au 1/`scale`.
    public func siteSVG(scale: Double = 200) -> String? {
        guard let parcel else { return nil }
        let t = wallThickness
        let ground = rooms(on: levels.first ?? 0)
        guard !ground.isEmpty else { return nil }
        var lo = ground[0].outline.bounds.min, hi = ground[0].outline.bounds.max
        for r in ground { let bb = r.outline.offset(by: t).bounds; lo = Vec2(min(lo.x, bb.min.x), min(lo.y, bb.min.y)); hi = Vec2(max(hi.x, bb.max.x), max(hi.y, bb.max.y)) }
        let shift = parcel.outline.centroid - (lo + hi) * 0.5
        let pb = parcel.outline.bounds
        let margin = 20.0
        let w = (pb.max.x - pb.min.x) / scale + 2 * margin, h = (pb.max.y - pb.min.y) / scale + 2 * margin + 10
        func p(_ v: Vec2) -> String { String(format: "%.2f %.2f", (v.x - pb.min.x) / scale + margin, (pb.max.y - v.y) / scale + margin) }
        func path(_ c: Contour) -> String { c.points.enumerated().map { "\($0.offset == 0 ? "M" : "L")\(p($0.element))" }.joined(separator: " ") + " Z" }
        var svg = String(format: "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%.2fmm\" height=\"%.2fmm\" viewBox=\"0 0 %.2f %.2f\" font-family=\"Helvetica\">\n", w, h, w, h)
        svg += "<rect width=\"100%\" height=\"100%\" fill=\"white\"/>\n"
        svg += "<path d=\"\(path(parcel.outline))\" fill=\"none\" stroke=\"black\" stroke-width=\"0.4\" stroke-dasharray=\"2 1\"/>\n"
        for r in ground {
            svg += "<path d=\"\(path(r.outline.offset(by: t).translated(by: shift)))\" fill=\"\(r.isProject ? "#e8772e" : "#888")\"/>\n"
        }
        // Le plan de masse est orienté nord en haut : les coordonnées de la parcelle le sont déjà.
        svg += String(format: "<g transform=\"translate(%.2f %.2f)\"><path d=\"M0 -6 L3 4 L0 2 L-3 4 Z\" fill=\"black\"/><text y=\"-7.5\" font-size=\"3\" text-anchor=\"middle\">N</text></g>\n", w - margin + 8, margin)
        let sides = parcel.sides.map { String(format: "%.2f", $0 / 1000).replacingOccurrences(of: ".", with: ",") }.joined(separator: " · ")
        svg += String(format: "<text x=\"%.2f\" y=\"%.2f\" font-size=\"3\">", margin, h - 4) + "Parcelle \(parcel.section) \(parcel.number) · \(Int(parcel.declaredArea)) m² · 1/\(Int(scale)) · limites (m) : \(sides)</text>\n"
        svg += "</svg>\n"
        return svg
    }
}
