import Foundation
import GeometryKit

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Type de pièce que l'assistant sait fabriquer avec le moteur géométrique.
public enum PartKind: String, Sendable, CaseIterable, Codable {
    case roundPlug, rectangularPlug, spacer, washer, plate

    public var displayName: String {
        switch self {
        case .roundPlug: "Bouchon rond"
        case .rectangularPlug: "Bouchon rectangulaire"
        case .spacer: "Entretoise"
        case .washer: "Rondelle"
        case .plate: "Cale plate"
        }
    }
}

/// Fiche technique d'une pièce, tirée d'une description en français. Cotes en mm.
public struct PartSpec: Sendable, Equatable, Codable {
    public var kind: PartKind
    public var width: Double          // diamètre du trou, diamètre extérieur ou largeur
    public var height: Double         // hauteur du trou rectangulaire ou longueur de la cale
    public var innerDiameter: Double  // perçage d'une entretoise ou d'une rondelle
    public var thickness: Double      // profondeur du bouchon, hauteur de l'entretoise, épaisseur
    public var plug: PlugSettings
    public var summary: String

    public init(kind: PartKind, width: Double, height: Double = 0, innerDiameter: Double = 0,
                thickness: Double, plug: PlugSettings = PlugSettings(), summary: String = "") {
        self.kind = kind
        self.width = width
        self.height = height
        self.innerDiameter = innerDiameter
        self.thickness = thickness
        self.plug = plug
        self.summary = summary
    }

    /// Construit la pièce avec le moteur géométrique (cotes exactes, pas d'invention).
    public func build() throws -> Mesh {
        switch kind {
        case .roundPlug:
            var s = plug; s.depth = thickness
            return try ParametricParts.roundPlug(holeDiameter: width, settings: s)
        case .rectangularPlug:
            var s = plug; s.depth = thickness
            return try ParametricParts.rectangularPlug(width: width, height: max(height, 1), cornerRadius: min(2, min(width, height) / 4), settings: s)
        case .spacer, .washer:
            return try ParametricParts.spacer(outerDiameter: width, innerDiameter: innerDiameter, height: thickness)
        case .plate:
            return try ParametricParts.plate(width: width, length: max(height, 1), thickness: thickness)
        }
    }
}

/// Réglages demandés pour une pièce de comblement (modes Combler et Réparer) :
/// « bouchon affleurant, bien serré, 5 mm de profondeur ».
public struct FitInstruction: Sendable, Equatable {
    public var settings: PlugSettings
    public var summary: String
}

public enum AssistantError: Error, LocalizedError {
    case notUnderstood
    public var errorDescription: String? {
        "Je n'ai pas compris la pièce demandée. Précise le type (bouchon, entretoise, rondelle, cale) et au moins une cote en mm."
    }
}

/// Assistant embarqué : transforme une demande en français en fiche technique,
/// avec le modèle d'Apple sur l'iPhone (gratuit, hors ligne) et, à défaut, une lecture par règles.
public struct PartAssistant: Sendable {
    public init() {}

    /// Vrai si le modèle Apple Intelligence est prêt sur l'appareil.
    public static var isOnDeviceModelAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }

    public func spec(for request: String) async throws -> PartSpec {
        #if canImport(FoundationModels)
        if Self.isOnDeviceModelAvailable {
            if let s = try? await OnDeviceModel.spec(for: request) { return s }
        }
        #endif
        guard let s = RuleBasedParser.spec(for: request) else { throw AssistantError.notUnderstood }
        return s
    }

    public func fit(for instruction: String, base: PlugSettings = PlugSettings()) async -> FitInstruction {
        #if canImport(FoundationModels)
        if Self.isOnDeviceModelAvailable, let f = try? await OnDeviceModel.fit(for: instruction, base: base) {
            return f
        }
        #endif
        return RuleBasedParser.fit(for: instruction, base: base)
    }
}

// MARK: - Modèle embarqué (Foundation Models)

#if canImport(FoundationModels)
@Generable
struct GeneratedSpec {
    @Guide(description: "Type de pièce : bouchonRond, bouchonRectangulaire, entretoise, rondelle ou cale")
    var type: String
    @Guide(description: "Diamètre du trou à boucher, diamètre extérieur, ou largeur, en millimètres")
    var largeur: Double
    @Guide(description: "Longueur ou hauteur du trou rectangulaire ou de la cale, en millimètres, 0 si sans objet")
    var longueur: Double
    @Guide(description: "Diamètre du perçage central d'une entretoise ou rondelle, en millimètres, 0 si sans objet")
    var diametreInterieur: Double
    @Guide(description: "Profondeur du bouchon, hauteur de l'entretoise ou épaisseur, en millimètres")
    var epaisseur: Double
    @Guide(description: "Largeur de la lèvre du bouchon en millimètres, 0 pour un bouchon affleurant ; 1.5 par défaut")
    var levre: Double
    @Guide(description: "Résumé de la pièce en une phrase courte, en français")
    var resume: String
}

@Generable
struct GeneratedFit {
    @Guide(description: "Jeu de chaque côté en millimètres : 0.05 très serré, 0.2 normal, 0.4 libre")
    var jeu: Double
    @Guide(description: "Profondeur de la partie qui entre dans le trou, en millimètres")
    var profondeur: Double
    @Guide(description: "Débord de la lèvre en millimètres, 0 si la pièce doit affleurer")
    var levre: Double
    @Guide(description: "Épaisseur de la lèvre en millimètres")
    var epaisseurLevre: Double
    @Guide(description: "Épaisseur de paroi si la pièce doit être creuse, 0 si pleine")
    var paroi: Double
    @Guide(description: "Vrai si la pièce doit se clipser derrière une tôle ou une paroi")
    var clipser: Bool
    @Guide(description: "Épaisseur de la tôle ou de la paroi percée en millimètres, 1 si inconnue")
    var epaisseurTole: Double
    @Guide(description: "Résumé de la demande en une phrase courte, en français")
    var resume: String
}

enum OnDeviceModel {
    static let instructions = """
    Tu es l'assistant d'une app qui fabrique des pièces imprimables en 3D pour bricoleurs et garagistes.
    Tu transformes la demande de l'utilisateur en fiche technique. Toutes les cotes sont en millimètres.
    N'invente pas de cote absente : garde les valeurs par défaut raisonnables (profondeur 8, lèvre 1.5, jeu 0.2).
    """

    static func spec(for request: String) async throws -> PartSpec {
        let session = LanguageModelSession(instructions: instructions)
        let g = try await session.respond(to: request, generating: GeneratedSpec.self).content
        let kind: PartKind = switch g.type.lowercased() {
        case let t where t.contains("rect"): .rectangularPlug
        case let t where t.contains("entretoise"): .spacer
        case let t where t.contains("rondelle"): .washer
        case let t where t.contains("cale"): .plate
        default: .roundPlug
        }
        var plug = PlugSettings()
        plug.lipWidth = max(0, min(g.levre, 10))
        return PartSpec(kind: kind, width: g.largeur, height: g.longueur, innerDiameter: g.diametreInterieur,
                        thickness: g.epaisseur > 0 ? g.epaisseur : 8, plug: plug, summary: g.resume)
    }

    static func fit(for instruction: String, base: PlugSettings) async throws -> FitInstruction {
        let session = LanguageModelSession(instructions: instructions)
        let prompt = """
        Réglages actuels : jeu \(base.clearance), profondeur \(base.depth), lèvre \(base.lipWidth), \
        épaisseur de lèvre \(base.lipThickness), paroi \(base.wallThickness).
        Demande : \(instruction)
        """
        let g = try await session.respond(to: prompt, generating: GeneratedFit.self).content
        var s = base
        s.clearance = min(max(g.jeu, 0), 1)
        s.depth = min(max(g.profondeur, 1), 80)
        s.lipWidth = min(max(g.levre, 0), 15)
        s.lipThickness = min(max(g.epaisseurLevre, 0.6), 10)
        s.wallThickness = min(max(g.paroi, 0), 5)
        if g.clipser {
            s.snapFit = true
            s.panelThickness = min(max(g.epaisseurTole, 0.3), 6)
            if s.wallThickness == 0 { s.wallThickness = 1.2 }
            s.depth = max(s.depth, s.panelThickness + 4)
        }
        return FitInstruction(settings: s, summary: g.resume)
    }
}
#endif

// MARK: - Lecture par règles (sans Apple Intelligence)

enum RuleBasedParser {
    /// Nombres suivis éventuellement de « mm » ou « cm », dans l'ordre du texte.
    static func numbers(in text: String) -> [Double] {
        let pattern = #"(\d+(?:[.,]\d+)?)\s*(mm|cm)?"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard let v = Double(ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: ".")) else { return nil }
            let unit = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : "mm"
            return unit == "cm" ? v * 10 : v
        }
    }

    /// Valeur qui suit un des mots-clés (« diamètre 20 », « épaisseur 3 mm »).
    static func value(after keywords: [String], in text: String) -> Double? {
        let t = text.lowercased()
        for k in keywords {
            guard let r = t.range(of: k) else { continue }
            if let v = numbers(in: String(t[r.upperBound...]).prefix(20).description).first { return v }
        }
        return nil
    }

    static func spec(for request: String) -> PartSpec? {
        let t = request.lowercased()
        let nums = numbers(in: t)
        guard let first = nums.first else { return nil }
        var plug = PlugSettings()
        if t.contains("affleur") || t.contains("sans lèvre") || t.contains("sans levre") { plug.lipWidth = 0 }
        let depth = value(after: ["profondeur", "épaisseur", "epaisseur", "hauteur", "long"], in: t)

        if t.contains("entretoise") || t.contains("rondelle") {
            let outer = value(after: ["extérieur", "exterieur", "ext"], in: t) ?? first
            let inner = value(after: ["intérieur", "interieur", "perçage", "percage", "trou", "int"], in: t) ?? (nums.count > 1 ? nums[1] : outer / 2)
            let h = depth ?? (nums.count > 2 ? nums[2] : (t.contains("rondelle") ? 1.5 : 10))
            return PartSpec(kind: t.contains("rondelle") ? .washer : .spacer, width: max(outer, inner), innerDiameter: min(outer, inner),
                            thickness: h, summary: "Entretoise Ø \(fmt(max(outer, inner))) / Ø \(fmt(min(outer, inner))), h \(fmt(h)) mm")
        }
        if t.contains("cale") || t.contains("plaque") {
            let w = first, l = nums.count > 1 ? nums[1] : first
            let e = depth ?? (nums.count > 2 ? nums[2] : 2)
            return PartSpec(kind: .plate, width: w, height: l, thickness: e, summary: "Cale \(fmt(w)) × \(fmt(l)) × \(fmt(e)) mm")
        }
        if t.contains("rect") || t.contains("carré") || t.contains("carre") || t.contains("oblong") || t.contains(" x ") || t.contains("×") {
            let w = first, h = nums.count > 1 ? nums[1] : first
            let d = depth ?? 8
            return PartSpec(kind: .rectangularPlug, width: w, height: h, thickness: d, plug: plug,
                            summary: "Bouchon \(fmt(w)) × \(fmt(h)) mm, profondeur \(fmt(d)) mm")
        }
        let dia = value(after: ["diamètre", "diametre", "ø", "trou de"], in: t) ?? first
        let d = depth ?? 8
        return PartSpec(kind: .roundPlug, width: dia, thickness: d, plug: plug,
                        summary: "Bouchon rond Ø \(fmt(dia)) mm, profondeur \(fmt(d)) mm")
    }

    static func fit(for instruction: String, base: PlugSettings) -> FitInstruction {
        let t = instruction.lowercased()
        var s = base
        var notes: [String] = []
        if t.contains("serré") || t.contains("serre") || t.contains("étanche") || t.contains("etanche") {
            s.clearance = 0.1; notes.append("ajustement serré")
        }
        if t.contains("libre") || t.contains("facile") || t.contains("lâche") { s.clearance = 0.35; notes.append("ajustement libre") }
        if t.contains("affleur") || t.contains("à ras") || t.contains("a ras") || t.contains("sans lèvre") {
            s.lipWidth = 0; notes.append("affleurant")
        }
        if t.contains("creux") { s.wallThickness = 1.2; notes.append("creux") }
        if t.contains("clip") {
            s.snapFit = true
            if s.wallThickness == 0 { s.wallThickness = 1.2 }
            if let tole = value(after: ["tôle", "tole", "paroi"], in: t) { s.panelThickness = tole }
            s.depth = max(s.depth, s.panelThickness + 4)
            notes.append("à clipser")
        }
        if let d = value(after: ["profondeur", "profond", "épaisseur", "epaisseur"], in: t) {
            s.depth = d; notes.append("profondeur \(fmt(d)) mm")
        }
        if let l = value(after: ["lèvre", "levre", "rebord", "collerette"], in: t) {
            s.lipWidth = l; notes.append("lèvre \(fmt(l)) mm")
        }
        return FitInstruction(settings: s, summary: notes.isEmpty ? "Réglages par défaut" : notes.joined(separator: ", ").capitalizedFirst)
    }

    static func fmt(_ v: Double) -> String {
        v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
