import Foundation
import GeometryKit

#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Création libre (F-55) : l'IA remplit la liste des formes, GeometryKit construit aux cotes.

/// Pièce de départ affichée à côté de la pièce libre (scan, projet, fichier) : son nom et ses dimensions.
public struct StartingPiece: Sendable, Equatable {
    public var name: String
    /// Largeur (X), profondeur (Y), hauteur (Z) en mm.
    public var size: Vec3

    public init(name: String, size: Vec3) {
        self.name = name
        self.size = size
    }

    public var description: String {
        "« \(name) » : \(FreePart.fmt(size.x)) × \(FreePart.fmt(size.y)) × \(FreePart.fmt(size.z)) mm, posée sur le plateau, centrée en x = 0, y = 0"
    }
}

public enum FreeAssistantError: Error, LocalizedError, Equatable {
    case notUnderstood
    case nothingChanged
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .notUnderstood:
            "Je n'ai pas compris la pièce. Donne au moins une forme et une cote, par exemple « disque de 30 mm, 8 mm d'épaisseur, pas de vis M8 au milieu », ou demande à l'IA en ligne."
        case .nothingChanged:
            "Je n'ai pas compris ce qu'il faut changer. Essaie « plus haut de 5 mm », « ajoute 2 trous de 4 mm », « pas de vis M10 au milieu », ou demande à l'IA en ligne."
        case .unreadable:
            "La réponse de l'IA est illisible. Rien n'est changé."
        }
    }
}

/// Assistant de la création libre : comprend une demande (« bouchon de 30 avec un pas de vis M8 au milieu »)
/// et une retouche (« plus haut de 5 mm »). IA de l'iPhone d'abord, lecture par règles en secours.
public struct FreeAssistant: Sendable {
    public init() {}

    /// Nouvelle pièce à partir d'une phrase.
    public func create(_ request: String, start: StartingPiece? = nil) async throws -> FreePart {
        #if canImport(FoundationModels)
        if PartAssistant.isOnDeviceModelAvailable,
           let p = try? await OnDeviceFree.generate(prompt: FreeAssistant.prompt(request: request, part: nil, start: start), original: nil),
           (try? p.build()) != nil {
            return p
        }
        #endif
        guard let p = FreeRules.create(request) else { throw FreeAssistantError.notUnderstood }
        return p
    }

    /// Retouche d'une pièce existante : la pièce n'est pas refaite de zéro.
    public func modify(_ part: FreePart, with instruction: String, start: StartingPiece? = nil) async throws -> FreePart {
        // Les retouches simples (cotes, trous, pas de vis) sont lues par règles : exactes et immédiates.
        if let p = FreeRules.modify(part, with: instruction), p != part { return p }
        #if canImport(FoundationModels)
        if PartAssistant.isOnDeviceModelAvailable,
           let p = try? await OnDeviceFree.generate(prompt: FreeAssistant.prompt(request: instruction, part: part, start: start), original: part),
           p != part, (try? p.build()) != nil {
            return p
        }
        #endif
        throw FreeAssistantError.nothingChanged
    }

    // MARK: Texte envoyé à l'IA (de l'iPhone ou en ligne)

    /// Consigne de l'IA : décrire la pièce comme une liste de formes, en JSON.
    public static let instructions = """
    Tu décris une pièce imprimable en 3D comme une liste de formes simples aux cotes, en millimètres. \
    Tu ne dessines pas : un moteur géométrique construit la pièce d'après ta liste.
    Réponds uniquement en JSON : {"nom": "...", "resume": "une phrase en français", "formes": [ ... ]}.
    Chaque forme : "forme" (cylindre, boite, hexagone, cone, dome, tige_filetee ou contour_scanne), \
    "largeur" (diamètre, largeur, ou cote sur plats de l'hexagone, ou diamètre du bas du cône), \
    "longueur" (longueur de la boîte, diamètre du haut du cône, sinon 0), "hauteur", \
    "rayon_angles" (boîte), "pas" (tige filetée, 0 sinon), "x", "y", "z" (centre de la base ; z = hauteur où elle commence), \
    "rotation" (degrés autour de la verticale), "couchee" (vrai si son axe est horizontal), \
    "trous": [{"diametre", "x", "y" (par rapport au centre de la forme), "profondeur" (0 = débouchant), "pas" (0 = lisse ; pour un taraudage M8, diametre 8 et pas 1.25)}].
    "creux" (vrai si la forme retire de la matière : poche, fente, logement d'écrou ou d'aimant, intérieur d'un bouchon), \
    "paroi" (épaisseur gardée si la forme est évidée et ouverte en haut, 0 sinon), \
    "pas" d'un cylindre creux = filet intérieur (bouchon qui se visse sur un goulot), "profondeur_filet", \
    "arrondi_aretes" (rayon des arêtes du haut, en mm), "tenue" (vrai si ses cotes s'emboîtent sur l'objet : ne les change jamais, garde-la telle quelle). \
    Règles : une forme posée sur une autre commence à la hauteur du dessus de l'autre (z). Un trou débouchant traverse toute la pièce ; \
    un trou borgne ne perce que la forme où il est écrit. Garde 1 mm de matière autour de chaque trou. \
    Une forme creuse doit toucher une forme pleine ; il faut au moins une forme pleine. \
    Les pas ISO : M3 0.5, M4 0.7, M5 0.8, M6 1, M8 1.25, M10 1.5, M12 1.75. \
    Une forme « contour_scanne » vient d'un relevé : garde-la telle quelle (tu peux changer ses cotes, sa hauteur, ses trous). \
    Quand on te donne la pièce actuelle, rends la pièce complète modifiée, sans repartir de zéro. \
    Refuse toute pièce de sécurité (freins, direction, ceinture, airbag, levage) avec {"refus": "raison"}.
    """

    /// Texte exact envoyé : la demande, la pièce actuelle et la pièce de départ.
    public static func prompt(request: String, part: FreePart?, start: StartingPiece?) -> String {
        var lines: [String] = []
        if let start { lines.append("Pièce de départ : \(start.description).") }
        if let part { lines.append("Pièce actuelle : \(FreePartCodec.json(part))") }
        lines.append((part == nil ? "Demande : " : "Modification demandée : ") + request)
        return lines.joined(separator: "\n")
    }
}

// MARK: - Dire ce qu'on a compris, demander au lieu de deviner (F-61)

/// Question posée quand une cote importante manque : un choix touche, sa réponse s'ajoute à la phrase.
public struct FreeQuestion: Sendable, Equatable {
    public struct Choice: Sendable, Equatable, Hashable {
        public var label: String
        /// Ce qui est ajouté à la demande quand on touche ce choix.
        public var answer: String
    }
    public var text: String
    public var choices: [Choice]
}

extension FreeAssistant {
    /// La question à poser avant de construire, ou nil si la demande est assez précise.
    public static func question(for request: String) -> FreeQuestion? {
        let t = FreeRules.lower(request)
        let hasNumber = !RuleBasedParser.numbers(in: t).isEmpty
        let bottle = t.contains("bouteille") || t.contains("goulot")
        // Une vis ou un taraudage sans taille.
        let screw = t.contains("vis") || t.contains("taraud") || t.contains("filet")
        if screw, !bottle, !FreeRules.threadDiameterIsM(t),
           FreeRules.threadDiameter(in: t) == nil,
           RuleBasedParser.value(after: ["vis de", "boulon de"], in: t) == nil {
            return FreeQuestion(text: "Quelle taille de vis ?",
                                choices: [3, 4, 5, 6, 8, 10].map { FreeQuestion.Choice(label: "M\(Int($0))", answer: "M\(Int($0))") })
        }
        // Un trou sans diamètre.
        if t.contains("trou"), !screw,
           RuleBasedParser.value(after: ["trous de", "trou de", "trou d'", "trous d'", "trou", "trous"], in: t) == nil,
           !(t.contains("bouchon") && hasNumber) {
            return FreeQuestion(text: "Quel diamètre pour le trou ?",
                                choices: [3, 4, 5, 6, 8].map { FreeQuestion.Choice(label: "\(Int($0)) mm", answer: "trou de \(Int($0)) mm") })
        }
        // Un aimant sans taille.
        if t.contains("aimant"), RuleBasedParser.value(after: ["aimant"], in: t) == nil {
            return FreeQuestion(text: "Quelle taille d'aimant (diamètre × épaisseur) ?",
                                choices: [("6 × 3", 6.0, 3.0), ("8 × 3", 8, 3), ("10 × 3", 10, 3), ("12 × 5", 12, 5)].map {
                                    FreeQuestion.Choice(label: "\($0.0) mm", answer: "aimant \(Int($0.1)) × \(Int($0.2))")
                                })
        }
        return nil
    }

    /// Phrase qui dit ce que la pièce est devenue : « J'ai compris : … ».
    public static func understanding(of part: FreePart) -> String {
        let parts = part.elements.map { e -> String in
            let s = e.summary
            return s.prefix(1).lowercased() + s.dropFirst()
        }
        return "J'ai compris : " + parts.joined(separator: " ; ") + "."
    }
}

// MARK: - JSON de la pièce libre (clés en français)

public enum FreePartCodec {
    public static func json(_ part: FreePart) -> String {
        let r = { (v: Double) in (v * 100).rounded() / 100 }
        let formes: [[String: Any]] = part.elements.map { e in
            var o: [String: Any] = [
                "forme": name(of: e.shape), "largeur": r(e.width), "longueur": r(e.length), "hauteur": r(e.height),
                "x": r(e.x), "y": r(e.y), "z": r(e.z), "rotation": r(e.rotation), "couchee": e.lying,
            ]
            if e.shape == .box { o["rayon_angles"] = r(e.cornerRadius) }
            if e.shape == .threadedRod || (e.isCut && e.pitch > 0) { o["pas"] = r(e.pitch) }
            if e.isCut { o["creux"] = true }
            if let wall = e.wall { o["paroi"] = r(wall) }
            if let d = e.threadDepth { o["profondeur_filet"] = r(d) }
            if e.isLocked { o["tenue"] = true }
            if let f = e.fillet, f > 0 { o["arrondi_aretes"] = r(f) }
            if !e.holes.isEmpty {
                o["trous"] = e.holes.map { h -> [String: Any] in
                    ["diametre": r(h.diameter), "x": r(h.x), "y": r(h.y), "profondeur": r(h.depth ?? 0), "pas": r(h.threadPitch ?? 0)]
                }
            }
            return o
        }
        let o: [String: Any] = ["nom": part.name, "formes": formes]
        guard let data = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Lit la pièce rendue par l'IA. Les contours relevés de la pièce d'origine sont repris dans l'ordre.
    public static func part(fromJSON text: String, original: FreePart?) throws -> FreePart {
        guard let o = OnlineAssistant.object(in: text) else { throw FreeAssistantError.unreadable }
        if let refus = o["refus"] as? String, !refus.isEmpty { throw FreeRefusal(reason: refus) }
        return try part(from: o, original: original)
    }

    public struct FreeRefusal: Error, LocalizedError, Equatable {
        public var reason: String
        public var errorDescription: String? { reason }
    }

    static func part(from o: [String: Any], original: FreePart?) throws -> FreePart {
        guard let formes = o["formes"] as? [[String: Any]], !formes.isEmpty else { throw FreeAssistantError.unreadable }
        var profiles = (original?.elements ?? []).filter { $0.shape == .profile }.compactMap(\.profile)
        var elements: [FreeElement] = []
        for f in formes {
            guard let shape = shape(named: f["forme"] as? String ?? "") else { continue }
            let n = { (k: String) in OnlineAssistant.number(f[k]) }
            let dim = { (k: String, def: Double) in OnlineAssistant.clamp(n(k) ?? def, 0.4, 300) }
            var e = FreeElement(shape: shape, width: dim("largeur", 10), length: dim("longueur", 0.4), height: dim("hauteur", 5))
            e.cornerRadius = OnlineAssistant.clamp(n("rayon_angles") ?? 0, 0, 150)
            e.x = OnlineAssistant.clamp(n("x") ?? 0, -300, 300)
            e.y = OnlineAssistant.clamp(n("y") ?? 0, -300, 300)
            e.z = OnlineAssistant.clamp(n("z") ?? 0, -300, 300)
            e.rotation = n("rotation") ?? 0
            e.lying = f["couchee"] as? Bool ?? false
            if f["creux"] as? Bool == true { e.cut = true }
            if f["tenue"] as? Bool == true { e.locked = true }
            if let v = n("arrondi_aretes"), v > 0 { e.fillet = v }
            if let wall = n("paroi"), wall > 0 { e.wall = OnlineAssistant.clamp(wall, 0.8, 50) }
            if e.isCut, shape == .cylinder, let p = n("pas"), p > 0 {
                e.pitch = OnlineAssistant.clamp(p, 0.35, 6)
                if let d = n("profondeur_filet"), d > 0 { e.threadDepth = OnlineAssistant.clamp(d, 0.2, 3) }
            }
            if shape == .threadedRod {
                let p = n("pas") ?? 0
                e.pitch = p > 0 ? OnlineAssistant.clamp(p, 0.35, 6) : (FreePart.isoPitch(for: e.width) ?? 1.25)
            }
            if shape == .profile {
                guard !profiles.isEmpty else { continue }
                e.profile = profiles.removeFirst()
            }
            e.holes = (f["trous"] as? [[String: Any]] ?? []).compactMap { t in
                guard let d = OnlineAssistant.number(t["diametre"]), d >= 1 else { return nil }
                let depth = OnlineAssistant.number(t["profondeur"]) ?? 0
                let pitch = OnlineAssistant.number(t["pas"]) ?? 0
                return FreeHole(diameter: OnlineAssistant.clamp(d, 1, 280),
                                x: OnlineAssistant.number(t["x"]) ?? 0, y: OnlineAssistant.number(t["y"]) ?? 0,
                                depth: depth > 0 ? depth : nil,
                                threadPitch: pitch > 0 ? OnlineAssistant.clamp(pitch, 0.35, 6) : nil)
            }
            if !shape.acceptsHoles { e.holes = [] }
            elements.append(e)
        }
        guard !elements.isEmpty else { throw FreeAssistantError.unreadable }
        let name = (o["nom"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? original?.name ?? "Pièce"
        return FreePart(name: name, elements: elements)
    }

    static func name(of s: FreeShape) -> String {
        switch s {
        case .cylinder: "cylindre"
        case .box: "boite"
        case .hexagon: "hexagone"
        case .cone: "cone"
        case .dome: "dome"
        case .threadedRod: "tige_filetee"
        case .profile: "contour_scanne"
        }
    }

    static func shape(named raw: String) -> FreeShape? {
        let t = raw.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr"))
        if t.contains("contour") || t.contains("scan") { return .profile }
        if t.contains("tige") || t.contains("filet") || t.contains("vis") { return .threadedRod }
        if t.contains("hexa") || t.contains("ecrou") { return .hexagon }
        if t.contains("cone") { return .cone }
        if t.contains("dome") || t.contains("sphere") || t.contains("calotte") { return .dome }
        if t.contains("boite") || t.contains("box") || t.contains("plaque") || t.contains("cube") || t.contains("pave") || t.contains("rect") { return .box }
        if t.contains("cyl") || t.contains("disque") || t.contains("rond") || t.contains("tube") { return .cylinder }
        return FreeShape(rawValue: raw)
    }
}

// MARK: - IA de l'iPhone (Foundation Models)

#if canImport(FoundationModels)
@Generable
struct GeneratedHole {
    @Guide(description: "Diamètre du trou en mm ; pour un taraudage, diamètre de la vis (8 pour M8)")
    var diametre: Double
    @Guide(description: "Position du trou par rapport au centre de la forme, en mm")
    var x: Double
    @Guide(description: "Position du trou par rapport au centre de la forme, en mm")
    var y: Double
    @Guide(description: "Profondeur depuis le dessus en mm, 0 si le trou traverse")
    var profondeur: Double
    @Guide(description: "Pas du taraudage en mm (1.25 pour M8), 0 pour un trou lisse")
    var pas: Double
}

@Generable
struct GeneratedShape {
    @Guide(description: "cylindre, boite, hexagone, cone, dome, tige_filetee ou contour_scanne")
    var forme: String
    @Guide(description: "Diamètre, largeur, ou cote sur plats, en mm")
    var largeur: Double
    @Guide(description: "Longueur de la boîte ou diamètre du haut du cône en mm, 0 sinon")
    var longueur: Double
    @Guide(description: "Hauteur en mm")
    var hauteur: Double
    @Guide(description: "Pas du filet d'une tige filetée en mm, 0 sinon")
    var pas: Double
    @Guide(description: "Centre de la base en mm")
    var x: Double
    @Guide(description: "Centre de la base en mm")
    var y: Double
    @Guide(description: "Hauteur où commence la forme en mm (dessus de la forme du dessous si elle est empilée)")
    var z: Double
    @Guide(description: "Vrai si l'axe de la forme est horizontal")
    var couchee: Bool
    @Guide(description: "Vrai si la forme retire de la matière (poche, fente, logement, intérieur d'un bouchon)")
    var creux: Bool
    @Guide(description: "Épaisseur de paroi si la forme est évidée et ouverte en haut, 0 sinon")
    var paroi: Double
    var trous: [GeneratedHole]
}

@Generable
struct GeneratedFreePart {
    @Guide(description: "Nom court de la pièce en français")
    var nom: String
    var formes: [GeneratedShape]
}

enum OnDeviceFree {
    static func generate(prompt: String, original: FreePart?) async throws -> FreePart {
        let session = LanguageModelSession(instructions: FreeAssistant.instructions)
        let g = try await session.respond(to: prompt, generating: GeneratedFreePart.self).content
        let o: [String: Any] = [
            "nom": g.nom,
            "formes": g.formes.map { f -> [String: Any] in
                [
                    "forme": f.forme, "largeur": f.largeur, "longueur": f.longueur, "hauteur": f.hauteur, "pas": f.pas,
                    "x": f.x, "y": f.y, "z": f.z, "couchee": f.couchee, "creux": f.creux, "paroi": f.paroi,
                    "trous": f.trous.map { ["diametre": $0.diametre, "x": $0.x, "y": $0.y, "profondeur": $0.profondeur, "pas": $0.pas] },
                ]
            },
        ]
        return try FreePartCodec.part(from: o, original: original)
    }
}
#endif

// MARK: - Lecture par règles (sans Apple Intelligence)

enum FreeRules {
    static func lower(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "’", with: "'") }

    /// Diamètre d'un filetage écrit « M8 » ou « pas de vis de 8 ».
    static func threadDiameter(in t: String) -> Double? {
        if let re = try? NSRegularExpression(pattern: #"\bm\s?(\d+(?:[.,]\d+)?)"#),
           let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
           let r = Range(m.range(at: 1), in: t), let v = Double(t[r].replacingOccurrences(of: ",", with: ".")) {
            return v
        }
        return RuleBasedParser.value(after: ["pas de vis de", "pas de vis", "taraudage de", "taraudé de", "filetage de", "filet de"], in: t)
    }

    static func wantsThread(_ t: String) -> Bool {
        ["pas de vis", "taraud", "filet", "visser", "vissé"].contains { t.contains($0) } || threadDiameterIsM(t)
    }

    static func threadDiameterIsM(_ t: String) -> Bool {
        (try? NSRegularExpression(pattern: #"\bm\s?\d"#))?.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil
    }

    static func isoPitch(_ d: Double) -> Double { FreePart.isoPitch(for: d) ?? max(0.5, (d * 0.15 * 4).rounded() / 4) }

    // MARK: Nouvelle pièce

    static func create(_ request: String) -> FreePart? {
        let t = lower(request)
        let nums = RuleBasedParser.numbers(in: t)
        // Bouchon qui se visse sur un goulot (F-58) : le pas vient du goulot normalisé.
        if t.contains("bouteille") || t.contains("goulot") {
            let neck: BottleNeck
            if t.contains("38") || t.contains("jus") || t.contains("lait") { neck = BottleNeck.all[2] }
            else if t.contains("1810") || t.contains("ancien") { neck = BottleNeck.all[1] }
            else { neck = BottleNeck.all[0] }
            return FreePart.bottleCap(neck)
        }
        // Boîte, bac ou pot évidé (F-57).
        if ["évid", "evid", "creuse", "creux", "bac", "boîte", "boite", "pot ", "godet"].contains(where: { t.contains($0) }), nums.count >= 2,
           !t.contains("trou") {
            let wall = RuleBasedParser.value(after: ["paroi de", "paroi", "parois de", "parois", "épaisseur de", "épaisseur"], in: t) ?? 2
            let dims = nums.filter { $0 != wall }
            let round = t.contains("pot") || t.contains("godet") || t.contains("rond") || t.contains("cylindr")
            var p: FreePart
            if round {
                p = FreePart(name: "Pot", elements: [FreeElement(shape: .cylinder, width: dims[0], height: dims.count > 1 ? dims[1] : dims[0], wall: wall)])
            } else {
                let w = dims[0], l = dims.count > 1 ? dims[1] : w, h = dims.count > 2 ? dims[2] : min(w, l) / 2
                p = FreePart(name: "Boîte", elements: [FreeElement(shape: .box, width: w, length: l, height: h, cornerRadius: min(3, min(w, l) / 6), wall: wall)])
            }
            return (try? p.build()) != nil ? p : nil
        }
        if t.contains("écrou") || t.contains("ecrou") {
            return FreePart.nut(thread: threadDiameter(in: t) ?? nums.first ?? 8)
        }
        if (t.contains("vis ") || t.hasPrefix("vis") || t.contains("boulon")) && !t.contains("pas de vis") && !t.contains("trou") {
            let d = threadDiameter(in: t) ?? nums.first ?? 6
            let l = RuleBasedParser.value(after: ["longueur", "long", "×", " x ", "de long"], in: t) ?? nums.dropFirst().first ?? 20
            return FreePart.bolt(thread: d, length: l)
        }
        if t.contains("équerre") || t.contains("equerre") {
            return FreePart.bracket(size: nums.first ?? 40, width: nums.dropFirst().first ?? 20)
        }
        if t.contains("bouton") {
            return FreePart.knob(diameter: nums.first ?? 30, height: nums.dropFirst().first ?? 15)
        }
        if t.contains("patte") || t.contains("support") {
            var p = FreePart.mountingTab(length: nums.first ?? 60, width: nums.dropFirst().first ?? 20)
            if let hole = RuleBasedParser.value(after: ["trous de", "trou de", "vis de"], in: t) { for i in p.elements[0].holes.indices { p.elements[0].holes[i].diameter = hole } }
            return (try? p.build()) != nil ? p : nil
        }
        // Bouchon, disque ou plaque avec un pas de vis : une seule forme taraudée.
        if wantsThread(t), let first = nums.first(where: { $0 != threadDiameter(in: t) }) ?? nums.first {
            let thread = threadDiameter(in: t) ?? 8
            let h = RuleBasedParser.value(after: ["épaisseur", "epaisseur", "hauteur", "haut", "profondeur"], in: t) ?? max(6, thread)
            var p: FreePart
            if t.contains("plaque") || t.contains("carré") || t.contains("rect") {
                let w = first, l = nums.filter { $0 != thread && $0 != h }.dropFirst().first ?? first
                p = FreePart(name: "Plaque taraudée", elements: [FreeElement(shape: .box, width: w, length: l, height: h, cornerRadius: 1,
                                                                             holes: [FreeHole(diameter: thread, threadPitch: isoPitch(thread))])])
            } else {
                p = FreePart.threadedCap(diameter: first, height: h, thread: thread)
            }
            return (try? p.build()) != nil ? p : nil
        }
        // Familles connues (bouchon, entretoise, rondelle, cale), puis un trou demandé.
        if let spec = RuleBasedParser.spec(for: request) {
            var p = convert(spec)
            if spec.kind == .plate, let hole = RuleBasedParser.value(after: ["trou de", "percé de", "perce de"], in: t) {
                p.elements[0].holes = [FreeHole(diameter: hole)]
            }
            return (try? p.build()) != nil ? p : nil
        }
        return nil
    }

    /// Une fiche des familles connues devient une pièce libre (modifiable ensuite).
    static func convert(_ s: PartSpec) -> FreePart {
        switch s.kind {
        case .roundPlug, .rectangularPlug:
            let rect = s.kind == .rectangularPlug
            let c = s.plug.clearance
            let lip = s.plug.lipWidth, lipT = s.plug.lipThickness
            let bodyW = s.width - 2 * c, bodyL = max(s.height, 1) - 2 * c
            var elements: [FreeElement] = []
            if lip > 0 {
                elements.append(FreeElement(shape: rect ? .box : .cylinder, width: s.width + 2 * lip, length: rect ? max(s.height, 1) + 2 * lip : 0,
                                            height: lipT, cornerRadius: rect ? 2 : 0))
            }
            elements.append(FreeElement(shape: rect ? .box : .cylinder, width: bodyW, length: rect ? bodyL : 0, height: s.thickness,
                                        cornerRadius: rect ? min(2, min(bodyW, bodyL) / 4) : 0, z: lip > 0 ? lipT - 0.05 : 0))
            return FreePart(name: s.kind.displayName, elements: elements)
        case .spacer, .washer:
            return FreePart(name: s.kind.displayName, elements: [
                FreeElement(shape: .cylinder, width: s.width, height: s.thickness, holes: [FreeHole(diameter: s.innerDiameter)]),
            ])
        case .plate:
            return FreePart(name: s.kind.displayName, elements: [
                FreeElement(shape: .box, width: s.width, length: max(s.height, 1), height: s.thickness, cornerRadius: 2),
            ])
        }
    }

    // MARK: Retouches

    static func modify(_ part: FreePart, with instruction: String) -> FreePart? {
        let t = lower(instruction)
        var p = part
        guard !p.elements.isEmpty else { return nil }
        let i = target(in: t, part: p)
        // Poche, fente, logement : ce n'est pas un trou ni un taraudage de la forme.
        let cutWords = ["poche", "fente", "logement", "aimant", "encoche"].contains { t.contains($0) }
        let hollowWords = ["évide", "evide", "évidé", "évider", "vide l'intérieur", "creuse l'intérieur", "creuse-la", "creuse-le"].contains { t.contains($0) }

        // Texte en relief ou gravé (F-63) : la phrase ne sert qu'à ça.
        if let words = writtenText(in: instruction) {
            let e = p.elements[i]
            let engraved = ["grav", "en creux", "creus"].contains { t.contains($0) }
            let top = e.z + (e.lying ? e.width : e.height)
            let room = e.shape == .box || e.shape == .profile ? max(e.width, e.length) : e.width * 0.75
            let letters = Double(max(1, words.count))
            let size = RuleBasedParser.value(after: ["lettres de", "hauteur de lettres de", "taille de"], in: t)
                ?? max(4, min(12, room * 0.8 / (letters * 0.95), (e.shape == .box ? min(e.width, e.length) : e.width) * 0.5))
            let depth = max(0.6, RuleBasedParser.value(after: ["profondeur de", "relief de"], in: t) ?? 0.8)
            p.elements += FreePart.strokeText(words, size: size, depth: depth, x: e.x, y: e.y, z: top, engraved: engraved)
            return p
        }

        // Trous retirés.
        if ["sans trou", "enlève les trous", "enleve les trous", "supprime les trous", "retire les trous", "bouche les trous"].contains(where: { t.contains($0) }) {
            p.elements[i].holes = []
        }
        // Hauteur, avec les formes posées dessus qui suivent.
        if let d = RuleBasedParser.value(after: ["plus haut de", "plus haute de", "plus épais de", "plus épaisse de", "rehausse de", "monte de"], in: t) {
            setHeight(&p, i, p.elements[i].height + d)
        } else if let d = RuleBasedParser.value(after: ["moins haut de", "moins haute de", "plus bas de", "plus basse de", "moins épais de", "moins épaisse de"], in: t) {
            setHeight(&p, i, max(0.4, p.elements[i].height - d))
        } else if let v = RuleBasedParser.value(after: ["hauteur de", "hauteur", "épaisseur de", "épaisseur", "epaisseur"], in: t) {
            setHeight(&p, i, v)
        }
        // Largeur ou diamètre (pas celui d'un trou).
        if let d = RuleBasedParser.value(after: ["plus large de", "plus gros de", "plus grosse de"], in: t) {
            p.elements[i].width += d
            if p.elements[i].shape == .box { p.elements[i].length += d }
        } else if let d = RuleBasedParser.value(after: ["moins large de", "plus petit de", "plus petite de", "plus fin de", "plus fine de"], in: t) {
            p.elements[i].width = max(0.4, p.elements[i].width - d)
            if p.elements[i].shape == .box { p.elements[i].length = max(0.4, p.elements[i].length - d) }
        } else if !t.contains("trou"), !cutWords, let v = RuleBasedParser.value(after: ["diamètre de", "diamètre", "diametre", "largeur de", "largeur"], in: t) {
            p.elements[i].width = v
        }
        if let v = RuleBasedParser.value(after: ["longueur de", "longueur", "long de"], in: t) {
            if p.elements[i].shape == .threadedRod { setHeight(&p, i, v) } else { p.elements[i].length = v }
        }
        // Arêtes arrondies (F-63) ; « angles arrondis de 3 » reste le rayon des coins d'une boîte.
        if t.contains("arête") || t.contains("arete") || t.contains("adouci") || t.contains("bords arrondis") || t.contains("arrondis les bords") {
            if t.contains("vive") || t.contains("sans arrondi") {
                p.elements[i].fillet = nil
            } else {
                p.elements[i].fillet = RuleBasedParser.value(after: ["arêtes de", "aretes de", "arrondi de", "arrondis de", "rayon de", "arrondies de"], in: t) ?? 2
            }
        } else if let v = RuleBasedParser.value(after: ["arrondi de", "arrondis de", "rayon de", "angles de"], in: t) { p.elements[i].cornerRadius = v }
        if let v = RuleBasedParser.value(after: ["tourne de", "tourner de", "pivote de", "rotation de"], in: t) { p.elements[i].rotation += v }
        if t.contains("couch") { p.elements[i].lying = true }
        if t.contains("debout") { p.elements[i].lying = false }

        // Trous et taraudages.
        let threaded = wantsThread(t) && !cutWords
        let holeDiameter = threaded ? threadDiameter(in: t) : RuleBasedParser.value(after: ["trous de", "trou de", "perçage de", "percage de", "perce de", "percé de"], in: t)
        let adds = t.contains("ajoute") || t.contains("rajoute") || t.contains("perce") || t.contains("avec") || threaded
        if !cutWords, let d = holeDiameter, adds, p.elements[i].shape.acceptsHoles {
            let count = holeCount(in: t)
            let hole = FreeHole(diameter: d, threadPitch: threaded ? isoPitch(d) : nil)
            if t.contains("cercle"), let circle = RuleBasedParser.value(after: ["en cercle de", "cercle de", "sur un cercle de", "entraxe de"], in: t) {
                // « 6 trous en cercle de 40 » (F-63).
                p.elements[i].holes.append(contentsOf: FreePart.holesOnCircle(hole, count: count, diameter: circle))
            } else if count == 1 && (t.contains("milieu") || t.contains("centre") || p.elements[i].holes.isEmpty || threaded) {
                // Au milieu : remplace un trou déjà au centre.
                p.elements[i].holes.removeAll { abs($0.x) < 0.01 && abs($0.y) < 0.01 }
                p.elements[i].holes.append(hole)
            } else {
                p.elements[i].holes.append(contentsOf: spread(hole, count: count, on: p.elements[i]))
            }
        } else if threaded, let d = threadDiameter(in: t) {
            // « passe en M10 » : les taraudages existants changent de diamètre.
            for k in p.elements.indices {
                for h in p.elements[k].holes.indices where p.elements[k].holes[h].isThreaded {
                    p.elements[k].holes[h].diameter = d
                    p.elements[k].holes[h].threadPitch = isoPitch(d)
                }
                if p.elements[k].shape == .threadedRod { p.elements[k].width = d; p.elements[k].pitch = isoPitch(d) }
            }
        }
        if !cutWords, let v = RuleBasedParser.value(after: ["profondeur de", "profondeur", "profond de"], in: t), !p.elements[i].holes.isEmpty {
            for h in p.elements[i].holes.indices { p.elements[i].holes[h].depth = v }
        }
        if t.contains("débouchant") || t.contains("debouchant") || t.contains("traversant") {
            for h in p.elements[i].holes.indices { p.elements[i].holes[h].depth = nil }
        }

        // Évider (F-57).
        if hollowWords {
            let wall = RuleBasedParser.value(after: ["paroi de", "paroi", "parois de", "parois"], in: t) ?? 2
            if [.cylinder, .box, .hexagon, .profile].contains(p.elements[i].shape) { p.elements[i].wall = wall }
        } else if let wall = RuleBasedParser.value(after: ["paroi de", "paroi", "parois de", "parois"], in: t), p.elements[i].wall != nil {
            p.elements[i].wall = wall
        } else if t.contains("plein") || t.contains("bouche l'intérieur") {
            p.elements[i].wall = nil
        }
        // Poche, fente, logement d'écrou ou d'aimant : une forme qui creuse depuis le dessus (F-57).
        if !hollowWords, !t.contains("trou"), let cut = cutElement(in: t, on: p.elements[i]) {
            p.elements.append(cut)
        }

        // Répéter et symétrie (F-63) : toute forme, pas seulement les trous.
        if !t.contains("trou") {
            let e = p.elements[i]
            let n = repeatCount(in: t)
            if let n, t.contains("cercle") {
                let d = RuleBasedParser.value(after: ["en cercle de", "cercle de", "sur un cercle de"], in: t) ?? max(e.width * 3, 30)
                let ring = FreePart.circle(of: e, count: n, diameter: d, cx: e.x, cy: e.y)
                p.elements[i] = ring[0]
                p.elements += ring.dropFirst()
            } else if let n, t.contains("rangée") || t.contains("rangee") || t.contains("fois") || t.contains("tous les") || t.contains("en ligne") {
                let along = e.shape == .box ? e.width : e.width
                let spacing = RuleBasedParser.value(after: ["tous les", "espacés de", "espacées de", "écart de", "pas de"], in: t) ?? along + 5
                p.elements += FreePart.row(of: e, count: n, spacing: spacing, alongY: t.contains("profondeur") || t.contains("en y"))
            }
            if t.contains("autre côté") || t.contains("autre cote") || t.contains("symétri") || t.contains("symetri") || t.contains("miroir") {
                var twin = FreePart.mirrored(e)
                // Au centre, le jumeau se mettrait sur l'original : on le décale d'une largeur.
                if abs(e.x) < 0.01 { twin.x = e.width + 5 }
                p.elements.append(twin)
            }
        }
        // Morceaux prêts (F-64) : charnière, clip, ergot, nervure, passe-câble, crochet, posés sur le dessus.
        if t.contains("ajoute") || t.contains("rajoute") || t.contains("pose") || t.contains("mets") || t.contains("avec"),
           let piece = FreePart.readyPiece(in: t) {
            let e = p.elements[i]
            let top = e.z + (e.lying ? e.width : e.height)
            p.elements += piece.elements.map { var c = $0; c.x += e.x; c.y += e.y; c.z += top - 0.05; return c }
            return p
        }

        // Nouvelle forme posée sur le dessus.
        if (t.contains("ajoute") || t.contains("rajoute") || t.contains("pose")) && !t.contains("trou") {
            for (word, shape) in [("dôme", FreeShape.dome), ("dome", .dome), ("cylindre", .cylinder), ("disque", .cylinder),
                                  ("cône", .cone), ("cone", .cone), ("hexagone", .hexagon), ("tige", .threadedRod)] where t.contains(word) {
                let top = p.elements.map { $0.z + ($0.lying ? $0.width : $0.height) }.max() ?? 0
                let nums = RuleBasedParser.numbers(in: String(t[t.range(of: word)!.upperBound...]))
                let w = nums.first ?? p.elements[i].width
                let h = nums.dropFirst().first ?? (shape == .dome ? w / 4 : 5)
                var e = FreeElement(shape: shape, width: w, length: shape == .cone ? w / 2 : 0, height: h, z: top - 0.05)
                if shape == .threadedRod { e.pitch = isoPitch(w) }
                p.elements.append(e)
                break
            }
        }
        // Cotes tenues (F-66) : ce qui s'emboîte sur l'objet ne bouge pas, sauf si on le déverrouille.
        let unlock = t.contains("déverrouill") || t.contains("deverrouill")
        for k in part.elements.indices where k < p.elements.count && part.elements[k].isLocked {
            if unlock { p.elements[k].locked = nil; continue }
            let o = part.elements[k]
            p.elements[k].width = o.width
            p.elements[k].length = o.length
            p.elements[k].height = o.height
            p.elements[k].holes = o.holes
            p.elements[k].pitch = o.pitch
            p.elements[k].wall = o.wall
            p.elements[k].cornerRadius = o.cornerRadius
        }
        return p == part ? nil : p
    }

    /// La forme visée : celle dont le nom est cité, sinon la première.
    static func target(in t: String, part: FreePart) -> Int {
        let words: [(String, FreeShape)] = [("tige", .threadedRod), ("dôme", .dome), ("dome", .dome), ("cône", .cone), ("cone", .cone),
                                            ("hexagone", .hexagon), ("tête", .hexagon), ("contour", .profile), ("boîte", .box), ("plaque", .box), ("cylindre", .cylinder)]
        for (w, s) in words where t.contains(w) && !t.contains("ajoute") {
            if let i = part.elements.firstIndex(where: { $0.shape == s }) { return i }
        }
        if t.contains("dernière") || t.contains("derniere") || t.contains("dessus") { return part.elements.count - 1 }
        // Les trous vont dans la forme la plus large qui peut en recevoir.
        if t.contains("trou") || wantsThread(t) {
            return part.elements.indices.filter { part.elements[$0].shape.acceptsHoles }
                .max { part.elements[$0].width < part.elements[$1].width } ?? 0
        }
        return 0
    }

    /// Cote sur plats des écrous ISO, pour leur logement.
    static let nutFlats: [Double: Double] = [3: 5.5, 4: 7, 5: 8, 6: 10, 8: 13, 10: 16, 12: 18]

    /// « poche ronde de 20, profonde de 5 », « fente de 3 × 15 », « logement d'aimant 10 × 3 », « logement d'écrou M5 ».
    static func cutElement(in t: String, on e: FreeElement) -> FreeElement? {
        let top = e.z + (e.lying ? e.width : e.height)
        let depthWord = RuleBasedParser.value(after: ["profonde de", "profond de", "profondeur de", "profondeur"], in: t)
        func fromTop(_ shape: FreeShape, _ w: Double, _ l: Double, _ depth: Double) -> FreeElement {
            FreeElement(shape: shape, width: w, length: l, height: depth + 1, cornerRadius: shape == .box ? min(1, min(w, l) / 4) : 0,
                        x: e.x, y: e.y, z: top - depth, cut: true)
        }
        if t.contains("aimant") {
            let n = RuleBasedParser.numbers(in: String(t[t.range(of: "aimant")!.upperBound...]))
            guard let d = n.first else { return nil }
            let h = n.dropFirst().first ?? 3
            return fromTop(.cylinder, d + 0.2, 0, h + 0.2)
        }
        if t.contains("écrou") || t.contains("ecrou") {
            guard let m = threadDiameter(in: t) ?? RuleBasedParser.numbers(in: t).first else { return nil }
            let flats = (nutFlats[m] ?? (m * 1.6).rounded()) + 0.3
            return fromTop(.hexagon, flats, 0, depthWord ?? (m * 0.8).rounded() + 0.2)
        }
        if t.contains("fente") {
            let n = RuleBasedParser.numbers(in: String(t[t.range(of: "fente")!.upperBound...]))
            guard let w = n.first else { return nil }
            let l = n.dropFirst().first ?? w * 4
            // Fente débouchante : elle traverse la forme.
            var c = fromTop(.box, l, w, depthWord ?? (e.lying ? e.width : e.height) + 1)
            c.cornerRadius = min(w / 2 - 0.01, 3)
            return c
        }
        if t.contains("poche") || t.contains("creuse") || t.contains("encoche") || t.contains("logement") {
            let key = ["poche", "creuse", "encoche", "logement"].first { t.contains($0) }!
            let n = RuleBasedParser.numbers(in: String(t[t.range(of: key)!.upperBound...]))
            guard let w = n.first else { return nil }
            let square = t.contains("carr") || t.contains("rect")
            let l = square ? (n.dropFirst().first(where: { $0 != depthWord }) ?? w) : 0
            return fromTop(square ? .box : .cylinder, w, l, depthWord ?? max(1, (e.lying ? e.width : e.height) / 2))
        }
        return nil
    }

    /// Combien de copies : « 4 fois », « rangée de 5 », « 6 en cercle ».
    static func repeatCount(in t: String) -> Int? {
        let words = ["deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6, "huit": 8, "dix": 10]
        if let re = try? NSRegularExpression(pattern: #"(\d+)\s*(?:fois|exemplaires|copies|en cercle|en ligne|en rangée)|rangée de (\d+)|(\d+)\s*(?:pareils|pareilles)"#),
           let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) {
            for g in 1...3 {
                if let r = Range(m.range(at: g), in: t), let n = Int(t[r]) { return min(max(n, 2), 24) }
            }
        }
        for (w, n) in words where t.contains(w + " fois") || t.contains("rangée de " + w) || t.contains(w + " en cercle") { return n }
        return nil
    }

    /// Le texte à écrire sur la pièce (« écris EAU dessus », « grave « 12 V » »), ou nil.
    static func writtenText(in instruction: String) -> String? {
        let raw = instruction.replacingOccurrences(of: "’", with: "'")
        // Entre guillemets d'abord.
        if let re = try? NSRegularExpression(pattern: #"[«"“]\s*([^»"”]{1,24}?)\s*[»"”]"#),
           let m = re.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
           let r = Range(m.range(at: 1), in: raw) {
            let low = raw.lowercased()
            if ["écri", "ecri", "grav", "marque", "inscri", "texte"].contains(where: { low.contains($0) }) { return String(raw[r]) }
        }
        // Sinon le mot qui suit le verbe : « écris EAU dessus », « grave 12V ».
        if let re = try? NSRegularExpression(pattern: #"(?:[ÉéEe]cris|[ÉéEe]crire|[Gg]rave|[Gg]raver|[Ii]nscris|[Mm]arque)\s+(?:le mot\s+|le texte\s+)?([^\s,.;]{1,16}(?:\s+[A-Z0-9][^\s,.;]{0,15})?)"#),
           let m = re.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
           let r = Range(m.range(at: 1), in: raw) {
            let word = String(raw[r])
            let skip = ["dessus", "dessous", "sur", "le", "la", "un", "une", "les", "en", "dedans"]
            return skip.contains(word.lowercased()) ? nil : word
        }
        return nil
    }

    static func holeCount(in t: String) -> Int {
        if let re = try? NSRegularExpression(pattern: #"(\d+)\s*trous"#),
           let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
           let r = Range(m.range(at: 1), in: t), let n = Int(t[r]) { return min(max(n, 1), 36) }
        let words: [(String, Int)] = [("deux", 2), ("trois", 3), ("quatre", 4), ("cinq", 5), ("six", 6), ("huit", 8), ("dix", 10)]
        for (w, n) in words where t.contains(w + " trous") { return n }
        for (w, n) in words where t.contains(w) { return n }
        return 1
    }

    /// Trous répartis : en ligne sur une boîte, en cercle sur une forme ronde.
    static func spread(_ hole: FreeHole, count: Int, on e: FreeElement) -> [FreeHole] {
        guard count > 1 else {
            // Un trou de plus : à côté des autres, sur la longueur.
            var h = hole
            h.x = e.holes.isEmpty ? 0 : (e.holes.map(\.x).max() ?? 0) + hole.diameter + 3
            return [h]
        }
        let margin = hole.diameter / 2 + 3
        if e.shape == .box, count == 4 {
            let dx = e.width / 2 - margin, dy = e.length / 2 - margin
            return [(-dx, -dy), (dx, -dy), (dx, dy), (-dx, dy)].map { var h = hole; h.x = $0.0; h.y = $0.1; return h }
        }
        if e.shape == .box {
            let span = max(e.width, e.length) - 2 * margin
            return (0..<count).map { k in
                var h = hole
                let v = -span / 2 + span * Double(k) / Double(count - 1)
                if e.width >= e.length { h.x = v } else { h.y = v }
                return h
            }
        }
        let r = e.width / 2 - margin
        return (0..<count).map { k in
            var h = hole
            let a = Double(k) / Double(count) * 2 * .pi
            h.x = r * cos(a); h.y = r * sin(a)
            return h
        }
    }

    /// Change la hauteur d'une forme ; les formes posées sur elle montent ou descendent d'autant.
    static func setHeight(_ p: inout FreePart, _ i: Int, _ h: Double) {
        let e = p.elements[i]
        let oldTop = e.z + e.height
        let delta = h - e.height
        p.elements[i].height = h
        guard !e.lying else { return }
        for k in p.elements.indices where k != i && p.elements[k].z >= oldTop - 0.1 {
            p.elements[k].z += delta
        }
    }
}
