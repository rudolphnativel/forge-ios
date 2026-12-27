import Foundation
import GeometryKit

/// IA en ligne (F-28) : la demande part, avec l'accord de l'utilisateur, vers le service de Forge qui la relaie
/// à DeepSeek. L'IA rend une fiche en JSON ; GeometryKit construit la pièce aux cotes. Aucun fichier 3D n'est envoyé.
public enum OnlineAssistant {
    /// Consigne envoyée avec une demande de pièce (mode Créer).
    public static let specInstructions = """
    Tu remplis la fiche technique d'une pièce imprimable en 3D pour un bricoleur ou un garagiste. Cotes en millimètres.
    Réponds uniquement en JSON avec ces clés : \
    "type" (bouchonRond, bouchonRectangulaire, entretoise, rondelle ou cale), "largeur", "longueur", \
    "diametreInterieur", "epaisseur", "levre", "resume" (une phrase en français), \
    "compris" (false si aucune de ces familles ne convient).
    N'invente pas de cote absente : profondeur 8, lèvre 1.5 par défaut. Refuse toute pièce de sécurité (freins, direction, ceinture, airbag, levage).
    """

    /// Consigne envoyée avec une consigne de réglage (mode Réparer).
    public static let fitInstructions = """
    Tu règles une pièce de comblement imprimée en 3D d'après la consigne de l'utilisateur. Cotes en millimètres.
    Réponds uniquement en JSON avec ces clés : "jeu" (0.05 très serré, 0.2 normal, 0.4 libre), "profondeur", \
    "levre" (0 si affleurante), "epaisseurLevre", "paroi" (0 si pleine), "clipser" (vrai ou faux), \
    "epaisseurTole" (1 si inconnue), "resume" (une phrase en français).
    """

    /// Texte exact de la demande de réglage, montré à l'écran d'accord puis envoyé tel quel.
    public static func fitPrompt(instruction: String, base: PlugSettings) -> String {
        """
        Réglages actuels : jeu \(base.clearance), profondeur \(base.depth), lèvre \(base.lipWidth), \
        épaisseur de lèvre \(base.lipThickness), paroi \(base.wallThickness).
        Consigne : \(instruction)
        """
    }

    public enum OnlineError: Error, LocalizedError {
        case unreadable, notAPart
        public var errorDescription: String? {
            switch self {
            case .unreadable: "La réponse de l'IA en ligne est illisible. Rien n'est changé."
            case .notAPart: "L'IA en ligne ne sait pas faire cette pièce avec les familles de Forge (bouchon, entretoise, rondelle, cale)."
            }
        }
    }

    /// Lit la fiche rendue par l'IA. Les cotes hors limites sont ramenées dans des valeurs imprimables.
    public static func spec(fromJSON text: String) throws -> PartSpec {
        guard let o = object(in: text) else { throw OnlineError.unreadable }
        if o["compris"] as? Bool == false { throw OnlineError.notAPart }
        let type = (o["type"] as? String ?? "").lowercased()
        let kind: PartKind = switch type {
        case let t where t.contains("rect"): .rectangularPlug
        case let t where t.contains("entretoise"): .spacer
        case let t where t.contains("rondelle"): .washer
        case let t where t.contains("cale"): .plate
        case let t where t.contains("rond") || t.contains("bouchon"): .roundPlug
        default: throw OnlineError.notAPart
        }
        let width = clamp(number(o["largeur"]), 0.5, 500)
        guard width > 0.5 else { throw OnlineError.notAPart }
        var plug = PlugSettings()
        plug.lipWidth = clamp(number(o["levre"]) ?? 1.5, 0, 10)
        let thickness = number(o["epaisseur"]).map { clamp($0, 0.4, 300) } ?? 8
        // Entretoise et rondelle : perçage d'au moins 0,8 mm de paroi de chaque côté ; à défaut, la moitié du diamètre.
        var inner = clamp(number(o["diametreInterieur"]) ?? 0, 0, 500)
        if kind == .spacer || kind == .washer {
            if inner <= 0 { inner = width / 2 }
            inner = min(inner, width - 1.6)
            guard inner > 0 else { throw OnlineError.notAPart }
        }
        return PartSpec(kind: kind, width: width,
                        height: clamp(number(o["longueur"]) ?? 0, 0, 500),
                        innerDiameter: inner,
                        thickness: thickness, plug: plug, summary: o["resume"] as? String ?? "")
    }

    /// Lit les réglages rendus par l'IA, à partir des réglages actuels.
    public static func fit(fromJSON text: String, base: PlugSettings) throws -> FitInstruction {
        guard let o = object(in: text) else { throw OnlineError.unreadable }
        var s = base
        if let v = number(o["jeu"]) { s.clearance = clamp(v, 0, 1) }
        if let v = number(o["profondeur"]) { s.depth = clamp(v, 1, 80) }
        if let v = number(o["levre"]) { s.lipWidth = clamp(v, 0, 15) }
        if let v = number(o["epaisseurLevre"]) { s.lipThickness = clamp(v, 0.6, 10) }
        if let v = number(o["paroi"]) { s.wallThickness = clamp(v, 0, 5) }
        if o["clipser"] as? Bool == true {
            s.snapFit = true
            s.panelThickness = clamp(number(o["epaisseurTole"]) ?? 1, 0.3, 6)
            if s.wallThickness == 0 { s.wallThickness = 1.2 }
            s.depth = max(s.depth, s.panelThickness + 4)
        }
        return FitInstruction(settings: s, summary: o["resume"] as? String ?? "")
    }

    // MARK: Outils

    /// Le premier objet JSON du texte (l'IA entoure parfois sa réponse de ```json).
    static func object(in text: String) -> [String: Any]? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              let data = String(text[start...end]).data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Nombre, même écrit en texte français (« 6,2 »).
    static func number(_ v: Any?) -> Double? {
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s.replacingOccurrences(of: ",", with: ".").filter { "0123456789.-".contains($0) }) }
        return nil
    }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(max(v, lo), hi) }
    static func clamp(_ v: Double?, _ lo: Double, _ hi: Double) -> Double { v.map { clamp($0, lo, hi) } ?? 0 }
}
