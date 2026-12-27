import Foundation

/// Ce que l'utilisateur dit de la pièce imprimée (F-17).
public enum FitFeedback: String, Sendable, Codable, CaseIterable {
    case tooTight      // « Forcé »
    case perfect       // « Pile »
    case tooLoose      // « Flotte »
    case clipLoose     // « Clip lâche »
    case brokeLayers   // « Cassée entre les couches »
    case brokeElsewhere // « Cassée ailleurs »

    public var label: String {
        switch self {
        case .tooTight: "Forcé"
        case .perfect: "Pile"
        case .tooLoose: "Flotte"
        case .clipLoose: "Clip lâche"
        case .brokeLayers: "Cassée entre les couches"
        case .brokeElsewhere: "Cassée ailleurs"
        }
    }

    /// Sens de la correction de jeu : +1 élargir, −1 resserrer, 0 aucune.
    var clearanceDirection: Int {
        switch self {
        case .tooTight: 1
        case .tooLoose: -1
        default: 0
        }
    }
}

/// Correction proposée après un retour « Ça rentre ? ».
public struct FitAdjustment: Sendable, Equatable {
    public var settings: PlugSettings
    /// Phrase courte à afficher : ce que Forge a changé.
    public var message: String
    /// Vrai si Forge ne peut plus corriger seule : il faut une mesure au pied à coulisse.
    public var needsMeasurement: Bool
    /// Conseil d'impression (orientation, matière) sans changement de forme.
    public var printAdvice: String?

    public init(settings: PlugSettings, message: String, needsMeasurement: Bool, printAdvice: String? = nil) {
        self.settings = settings
        self.message = message
        self.needsMeasurement = needsMeasurement
        self.printAdvice = printAdvice
    }
}

/// Règles de correction (spécification, partie 7). Toutes les cotes en millimètres.
public enum FitAdjuster {
    public static let step = 0.1
    public static let fineStep = 0.05
    public static let minClearance = 0.0
    public static let maxClearance = 0.6
    public static let maxBead = 0.8
    public static let maxWall = 2.0
    /// Après ce nombre de retouches sans « Pile », Forge demande une mesure.
    public static let maxRetouches = 3

    /// - Parameters:
    ///   - history: retours précédents sur ce projet, du plus ancien au plus récent.
    public static func adjust(_ s: PlugSettings, feedback: FitFeedback, history: [FitFeedback] = []) -> FitAdjustment {
        var out = s
        let retouches = (history.lastIndex(of: .perfect).map { history.count - $0 - 1 } ?? history.count)
        switch feedback {
        case .perfect:
            return FitAdjustment(settings: s, message: "Parfait : on garde ces réglages, et Mon atelier retient la correction.", needsMeasurement: false)

        case .tooTight, .tooLoose:
            if retouches >= maxRetouches {
                return FitAdjustment(settings: s, message: "Trois retouches sans succès : mesure le trou au pied à coulisse pour repartir d'une cote sûre.", needsMeasurement: true)
            }
            // Si le sens s'inverse (Forcé puis Flotte, ou l'inverse), on avance par demi-pas.
            let previous = history.last(where: { $0.clearanceDirection != 0 })
            let reversed = previous.map { $0.clearanceDirection == -feedback.clearanceDirection } ?? false
            let delta = (reversed ? fineStep : step) * Double(feedback.clearanceDirection)
            let target = s.clearance + delta
            let bounded = min(max(target, minClearance), maxClearance)
            if abs(bounded - s.clearance) < 1e-9 {
                return FitAdjustment(settings: s, message: "Le jeu est déjà à sa limite : mesure au pied à coulisse pour corriger la forme elle-même.", needsMeasurement: true)
            }
            out.clearance = (bounded * 100).rounded() / 100
            let verb = feedback == .tooTight ? "élargi" : "resserré"
            return FitAdjustment(settings: out,
                                 message: "Jeu \(verb) de \(format(abs(out.clearance - s.clearance))) : il passe à \(format(out.clearance)) de chaque côté.",
                                 needsMeasurement: false)

        case .clipLoose:
            guard out.snapFit else {
                out.snapFit = true
                if out.wallThickness == 0 { out.wallThickness = 1.2 }
                out.depth = max(out.depth, out.panelThickness + 4)
                return FitAdjustment(settings: out, message: "Bourrelet de clipsage ajouté (\(format(out.beadHeight))) pour que la pièce tienne derrière la tôle.", needsMeasurement: false)
            }
            if out.beadHeight + step > maxBead + 1e-9 {
                return FitAdjustment(settings: s, message: "Le bourrelet est au maximum : remesure l'épaisseur de la tôle.", needsMeasurement: true)
            }
            out.beadHeight = ((out.beadHeight + step) * 100).rounded() / 100
            return FitAdjustment(settings: out, message: "Bourrelet relevé à \(format(out.beadHeight)) : le clip accroche plus fort.", needsMeasurement: false)

        case .brokeLayers:
            return FitAdjustment(settings: s, message: "La forme ne change pas : c'est le sens d'impression qui compte.", needsMeasurement: false,
                                 printAdvice: "Imprime la pièce couchée à plat pour que l'effort ne sépare pas les couches. Remplissage d'au moins 40 %.")

        case .brokeElsewhere:
            if out.wallThickness > 0 {
                guard out.wallThickness + 0.4 <= maxWall + 1e-9 else {
                    out.wallThickness = 0
                    return FitAdjustment(settings: out, message: "La pièce devient pleine pour être plus solide.", needsMeasurement: false,
                                         printAdvice: "Passe en PETG ou en ASA plutôt qu'en PLA.")
                }
                out.wallThickness = ((out.wallThickness + 0.4) * 100).rounded() / 100
                return FitAdjustment(settings: out, message: "Paroi épaissie à \(format(out.wallThickness)).", needsMeasurement: false,
                                     printAdvice: "Remplissage d'au moins 40 %, et PETG ou ASA plutôt que PLA.")
            }
            if out.lipWidth > 0 {
                out.lipThickness = min(out.lipThickness + 0.4, 5)
                return FitAdjustment(settings: out, message: "Lèvre épaissie à \(format(out.lipThickness)).", needsMeasurement: false,
                                     printAdvice: "Remplissage d'au moins 40 %, et PETG ou ASA plutôt que PLA.")
            }
            return FitAdjustment(settings: s, message: "La pièce est déjà pleine.", needsMeasurement: false,
                                 printAdvice: "Remplissage d'au moins 40 %, et PETG ou ASA plutôt que PLA.")
        }
    }

    /// Correction apprise pour une matière : moyenne des écarts de jeu qui ont mené à « Pile ».
    public static func learnedCorrection(_ successes: [Double]) -> Double {
        guard !successes.isEmpty else { return 0 }
        let mean = successes.reduce(0, +) / Double(successes.count)
        return (mean * 100).rounded() / 100
    }

    static func format(_ mm: Double) -> String {
        let v = (mm * 100).rounded() / 100
        var s = String(format: "%.2f", v)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s.replacingOccurrences(of: ".", with: ",") + " mm"
    }
}

/// Plaque test d'ajustement (F-16) : quatre bagues et quatre pions, du plus serré au plus libre.
/// On imprime une fois par imprimante et par matière, on essaie chaque pion dans sa bague,
/// et on note la première qui « tient sans forcer ».
public enum TestPlate {
    public static let clearances: [Double] = [0.1, 0.2, 0.3, 0.4]
    public static let boreDiameter = 10.0
    public static let ringOuterDiameter = 16.0
    public static let ringHeight = 4.0
    public static let pegHeight = 8.0
    public static let spacing = 22.0

    public static func build() -> Mesh {
        var plate = Mesh()
        for (i, c) in clearances.enumerated() {
            let x = Double(i) * spacing
            // Bague : alésage nominal de 10 mm.
            plate.append(tube(outer: .circle(diameter: ringOuterDiameter, segments: 96),
                              inner: .circle(diameter: boreDiameter, segments: 96),
                              from: 0, to: ringHeight).translated(by: Vec3(x, 0, 0)))
            // Repère : autant de plots que le rang (1 à 4), pour retrouver le jeu.
            for k in 0...i {
                plate.append(extrude(.circle(diameter: 2, segments: 16), from: 0, to: 1)
                    .translated(by: Vec3(x - 4.5 + Double(k) * 3, -ringOuterDiameter / 2 - 3, 0)))
            }
            // Pion : diamètre réduit du jeu de chaque côté.
            plate.append(extrude(.circle(diameter: boreDiameter - 2 * c, segments: 96), from: 0, to: pegHeight)
                .translated(by: Vec3(x, ringOuterDiameter + 6, 0)))
        }
        return plate
    }

    /// Texte d'aide qui accompagne la plaque.
    public static var instructions: String {
        "Imprime la plaque avec ta matière habituelle. Glisse chaque pion dans la bague en face. Les plots indiquent le jeu : 1 plot = 0,1 mm, 2 = 0,2 mm, 3 = 0,3 mm, 4 = 0,4 mm. Note la première bague où le pion tient sans forcer."
    }
}
