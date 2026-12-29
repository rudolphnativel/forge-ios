import Foundation

// Toit relevé (F-109), lucarnes gerbières (F-104), règles du PLU saisies (F-105), vues sur le voisin (F-107).
// Repère d'un pan : x le long de la façade depuis le bord gauche (mm), hauteurs depuis le sol.
// Jamais « conforme » : « respecte la règle saisie » ou « ne respecte pas ».

/// Fenêtre de toit relevée par deux cotes au mètre (F-109).
public struct RoofWindow: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    /// Du bord gauche de la façade (ou du mur mitoyen) à l'axe de la fenêtre.
    public var axisX: Double
    /// De l'égout à l'appui, le long du rampant.
    public var alongSlope: Double
    public var width: Double
    public var height: Double
    public init(id: UUID = UUID(), axisX: Double, alongSlope: Double, width: Double = 780, height: Double = 980) {
        self.id = id; self.axisX = axisX; self.alongSlope = alongSlope; self.width = width; self.height = height
    }
}

/// Lucarne gerbière : face avant dans le plan du mur, axée sur une baie du dessous (F-104).
public struct Dormer: Codable, Sendable, Equatable, Identifiable {
    public enum RoofShape: String, Codable, Sendable, CaseIterable {
        case gable, hip
        public var label: String { self == .gable ? "Deux pans" : "Croupe" }
    }
    public var id: UUID
    /// Fenêtre de toit remplacée, s'il y en a une.
    public var replaces: UUID?
    public var axisX: Double
    /// Baie (largeur de la fenêtre de la lucarne).
    public var width: Double
    public var height: Double
    /// Hauteur de l'appui au-dessus du plancher des combles.
    public var sill: Double
    public var shape: RoofShape
    /// Axe de la baie du dessous (mm depuis le bord gauche), si elle existe.
    public var bayBelowAxis: Double?

    public init(id: UUID = UUID(), replaces: UUID? = nil, axisX: Double, width: Double = 900, height: Double = 1200,
                sill: Double = 900, shape: RoofShape = .gable, bayBelowAxis: Double? = nil) {
        self.id = id; self.replaces = replaces; self.axisX = axisX; self.width = width; self.height = height
        self.sill = sill; self.shape = shape; self.bayBelowAxis = bayBelowAxis
    }

    /// Bords gauche et droit de la baie.
    public var left: Double { axisX - width / 2 }
    public var right: Double { axisX + width / 2 }
}

/// Un article de PLU saisi et les contrôles choisis (F-105).
public struct PLURule: Codable, Sendable, Equatable {
    public enum Check: String, Codable, Sendable, CaseIterable {
        case alignedOnBayBelow, tallerThanWide, maxWidth, minSpacing, maxCount, halfRoof
        public var label: String {
            switch self {
            case .alignedOnBayBelow: "Alignée sur la baie du dessous"
            case .tallerThanWide: "Plus haute que large"
            case .maxWidth: "Largeur maximale"
            case .minSpacing: "Espacement minimal"
            case .maxCount: "Nombre maximal"
            case .halfRoof: "Pas plus de la moitié de la toiture"
            }
        }
    }
    public var commune: String
    public var zone: String
    public var article: String
    /// Texte de l'article, tel que tapé ou collé : toujours affiché.
    public var text: String
    public var date: Date?
    public var checks: [Check]
    public var alignTolerance: Double
    public var maxWidth: Double?
    public var minSpacing: Double?
    public var maxCount: Int?

    public init(commune: String = "", zone: String = "", article: String = "11", text: String = "", date: Date? = nil,
                checks: [Check] = [.alignedOnBayBelow, .tallerThanWide], alignTolerance: Double = 50,
                maxWidth: Double? = nil, minSpacing: Double? = nil, maxCount: Int? = nil) {
        self.commune = commune; self.zone = zone; self.article = article; self.text = text; self.date = date
        self.checks = checks; self.alignTolerance = alignTolerance; self.maxWidth = maxWidth
        self.minSpacing = minSpacing; self.maxCount = maxCount
    }
}

/// Résultat d'un contrôle.
public struct RuleResult: Equatable, Sendable {
    public enum State: Sendable, Equatable { case respected, notRespected, notCheckable }
    public var check: PLURule.Check
    public var state: State
    public var message: String
}

/// Alerte « vue sur le voisin » (F-107).
public struct ViewWarning: Equatable, Sendable {
    public var dormerID: UUID
    public var distance: Double
    public var message: String
}

/// Un pan de toit sur rue, ses fenêtres de toit et ses lucarnes.
public struct RoofSide: Codable, Sendable, Equatable {
    /// Pente en degrés, et d'où elle vient (iPhone posé sur un chevron = mesurée).
    public var pitch: Double
    public var pitchOrigin: ValueOrigin
    /// Longueur du pan le long de la façade.
    public var length: Double
    /// Hauteur de l'égout au-dessus du sol (de la façade).
    public var eavesHeight: Double
    /// Hauteur du plancher des combles au-dessus du sol.
    public var atticFloor: Double
    /// Profondeur du bâtiment (mur sur rue à mur arrière), pour le faîtage d'un toit à deux pans.
    public var depth: Double
    /// Bords mitoyens : côté gauche, côté droit.
    public var partyLeft: Bool
    public var partyRight: Bool
    public var windows: [RoofWindow]
    public var dormers: [Dormer]
    public var rule: PLURule?

    public init(pitch: Double = 45, pitchOrigin: ValueOrigin = .estimated, length: Double = 8000, eavesHeight: Double = 3000,
                atticFloor: Double = 2700, depth: Double = 7000, partyLeft: Bool = false, partyRight: Bool = false,
                windows: [RoofWindow] = [], dormers: [Dormer] = [], rule: PLURule? = nil) {
        self.pitch = pitch; self.pitchOrigin = pitchOrigin; self.length = length; self.eavesHeight = eavesHeight
        self.atticFloor = atticFloor; self.depth = depth; self.partyLeft = partyLeft; self.partyRight = partyRight
        self.windows = windows; self.dormers = dormers; self.rule = rule
    }

    /// Pente hors de 15 à 60° : à vérifier.
    public var pitchWarning: String? {
        (15...60).contains(pitch) ? nil : "Pente de \(Int(pitch.rounded()))° : inhabituelle, vérifie-la sur un chevron."
    }

    /// Hauteur du faîtage au-dessus du sol (toit à deux pans symétriques).
    public var ridgeHeight: Double { eavesHeight + depth / 2 * tan(pitch * .pi / 180) }

    /// Hauteur sous le toit, dans les combles, à l'aplomb du mur sur rue (jambette).
    public var kneeHeight: Double { max(0, eavesHeight - atticFloor) }

    /// Surface de plancher créée par une lucarne : la bande où le toit passe sous 1,80 m et que la lucarne dégage.
    public func createdFloorArea(_ d: Dormer) -> Double {
        let top = d.sill + d.height
        guard top >= 1800, kneeHeight < 1800 else { return 0 }
        let t = tan(pitch * .pi / 180)
        guard t > 0 else { return 0 }
        let band = (1800 - kneeHeight) / t
        return d.width * band
    }

    public var createdFloorArea: Double { dormers.reduce(0) { $0 + createdFloorArea($1) } }

    /// Contrôles des règles saisies pour une lucarne (R-27).
    public func results(for d: Dormer) -> [RuleResult] {
        guard let rule else { return [] }
        func cm(_ v: Double) -> String { String(Int((v / 10).rounded())) }
        var out: [RuleResult] = []
        for c in rule.checks {
            switch c {
            case .alignedOnBayBelow:
                if let bay = d.bayBelowAxis {
                    let e = abs(d.axisX - bay)
                    out.append(e <= rule.alignTolerance
                        ? RuleResult(check: c, state: .respected, message: "Respecte la règle saisie (\(cm(e)) cm d'écart)")
                        : RuleResult(check: c, state: .notRespected, message: "Ne respecte pas : \(cm(e)) cm d'écart avec l'axe de la baie du dessous"))
                } else {
                    out.append(RuleResult(check: c, state: .notCheckable, message: "Non contrôlable : pas de baie dessous choisie"))
                }
            case .tallerThanWide:
                let dims = "\(cm(d.width)) × \(cm(d.height)) cm"
                if d.height > d.width {
                    out.append(RuleResult(check: c, state: .respected, message: "Respecte la règle saisie (\(dims))"))
                } else if d.height == d.width {
                    out.append(RuleResult(check: c, state: .notRespected, message: "Ne respecte pas : aussi haute que large (\(dims))"))
                } else {
                    out.append(RuleResult(check: c, state: .notRespected, message: "Ne respecte pas : plus large que haute (\(dims))"))
                }
            case .maxWidth:
                guard let m = rule.maxWidth else { out.append(RuleResult(check: c, state: .notCheckable, message: "Non contrôlable : largeur maximale non saisie")); continue }
                out.append(d.width <= m
                    ? RuleResult(check: c, state: .respected, message: "Respecte la règle saisie (\(cm(d.width)) cm, au plus \(cm(m)) cm)")
                    : RuleResult(check: c, state: .notRespected, message: "Ne respecte pas : \(cm(d.width)) cm, au plus \(cm(m)) cm"))
            case .minSpacing:
                guard let m = rule.minSpacing else { out.append(RuleResult(check: c, state: .notCheckable, message: "Non contrôlable : espacement non saisi")); continue }
                let gaps = dormers.filter { $0.id != d.id }.map { o in max(o.left - d.right, d.left - o.right) }
                guard let g = gaps.min() else { out.append(RuleResult(check: c, state: .respected, message: "Respecte la règle saisie (une seule lucarne)")); continue }
                out.append(g >= m
                    ? RuleResult(check: c, state: .respected, message: "Respecte la règle saisie (\(cm(g)) cm entre lucarnes)")
                    : RuleResult(check: c, state: .notRespected, message: "Ne respecte pas : \(cm(max(g, 0))) cm entre lucarnes, au moins \(cm(m)) cm"))
            case .maxCount:
                guard let m = rule.maxCount else { out.append(RuleResult(check: c, state: .notCheckable, message: "Non contrôlable : nombre non saisi")); continue }
                out.append(dormers.count <= m
                    ? RuleResult(check: c, state: .respected, message: "Respecte la règle saisie (\(dormers.count) sur \(m) au plus)")
                    : RuleResult(check: c, state: .notRespected, message: "Ne respecte pas : \(dormers.count) lucarnes, \(m) au plus"))
            case .halfRoof:
                let total = dormers.reduce(0) { $0 + $1.width }
                out.append(total <= length / 2
                    ? RuleResult(check: c, state: .respected, message: "Respecte la règle saisie (\(cm(total)) cm sur \(cm(length)) cm de toit)")
                    : RuleResult(check: c, state: .notRespected, message: "Ne respecte pas : \(cm(total)) cm de lucarnes sur \(cm(length)) cm de toit"))
            }
        }
        return out
    }

    /// Vues sur le voisin (F-107) : la façade donne sur la rue, seules les vues obliques vers un côté
    /// mitoyen sont contrôlées (repère 0,60 m). Jamais « autorisé » ni « interdit ».
    public var viewWarnings: [ViewWarning] {
        var out: [ViewWarning] = []
        func m(_ v: Double) -> String { String(format: "%.2f", v / 1000).replacingOccurrences(of: ".", with: ",") }
        for d in dormers {
            var distances: [Double] = []
            if partyLeft { distances.append(d.left) }
            if partyRight { distances.append(length - d.right) }
            if let dist = distances.min(), dist < 600 {
                out.append(ViewWarning(dormerID: d.id, distance: dist,
                                       message: "À vérifier : vue sur le voisin. Vue oblique : \(m(max(dist, 0))) m, repère 0,60 m."))
            }
        }
        return out
    }
}

extension Building {
    /// Pan de toit sur rue (F-109), s'il a été relevé.
    public var roofSide: RoofSide? {
        get { roofSideValue }
        set { roofSideValue = newValue }
    }
}
