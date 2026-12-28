import Foundation
import GeometryKit

/// Une retouche de la pièce scannée elle-même (F-62), lue dans une phrase.
public enum ScanEdit: Equatable, Sendable {
    /// Coupe horizontale : hauteur depuis le bas (ou depuis le haut), côté gardé.
    case cut(height: Double, fromTop: Bool, keepBelow: Bool)
    /// Coupe à mi-hauteur.
    case cutMiddle(keepBelow: Bool)
    /// Épaissir (positif) ou amincir (négatif), en mm.
    case thicken(Double)
    /// Bloc de calage à la forme de la pièce, avec ce jeu.
    case cradle(clearance: Double)
    /// Perçage à l'endroit touché.
    case drill(diameter: Double, depth: Double?)
}

/// Lecture par règles des retouches d'un scan : couper, épaissir, percer, faire son négatif.
public enum ScanEditRules {
    public static func read(_ text: String) -> ScanEdit? {
        let t = text.lowercased().replacingOccurrences(of: "’", with: "'")
        let has = { (words: [String]) in words.contains { t.contains($0) } }

        if has(["négatif", "negatif", "calage", "berceau", "logement dans un bloc", "moule", "support à sa forme", "support a sa forme"]) {
            let jeu = RuleBasedParser.value(after: ["jeu de", "jeu"], in: t) ?? 0.3
            return .cradle(clearance: min(max(jeu, 0), 3))
        }
        if has(["coupe", "couper", "tranche", "rabote", "raccourci", "scie"]) {
            let keepTop = has(["garde le haut", "garder le haut", "enlève le bas", "enleve le bas", "retire le bas", "supprime le bas"])
            if has(["mi-hauteur", "mi hauteur", "en deux", "au milieu", "moitié", "moitie"]) {
                return .cutMiddle(keepBelow: !keepTop)
            }
            guard let v = RuleBasedParser.numbers(in: t).first, v > 0 else { return nil }
            let fromTop = has(["du haut", "depuis le haut", "en haut", "sous le haut"])
            return .cut(height: v, fromTop: fromTop, keepBelow: !keepTop)
        }
        if has(["épaissi", "epaissi", "grossi", "gonfle", "renforce partout"]) {
            return .thicken(min(RuleBasedParser.numbers(in: t).first ?? 0.5, 3))
        }
        if has(["amincis", "amincir", "affine", "affiner"]) {
            return .thicken(-min(RuleBasedParser.numbers(in: t).first ?? 0.5, 3))
        }
        if has(["perce", "percer", "perçage", "percage", "un trou", "fais un trou"]) {
            let depth = RuleBasedParser.value(after: ["profondeur de", "profondeur", "profond de"], in: t)
            let d = FreeRules.threadDiameter(in: t)
                ?? RuleBasedParser.value(after: ["trou de", "en ", "diamètre de", "diamètre", "de "], in: t)
            guard let d, d >= 0.8, d <= 100 else { return nil }
            return .drill(diameter: d, depth: depth)
        }
        return nil
    }

    /// Ce qui a été fait, à dire à l'utilisateur.
    public static func describe(_ edit: ScanEdit) -> String {
        let f = { (v: Double) in FreePart.fmt(v) }
        switch edit {
        case let .cut(h, fromTop, keepBelow):
            return "Coupée à \(f(h)) mm du \(fromTop ? "haut" : "bas"), \(keepBelow ? "le bas" : "le haut") est gardé et refermé."
        case let .cutMiddle(keepBelow):
            return "Coupée à mi-hauteur, \(keepBelow ? "le bas" : "le haut") est gardé et refermé."
        case let .thicken(d):
            return d >= 0 ? "Épaissie de \(f(d)) mm partout." : "Amincie de \(f(-d)) mm partout."
        case let .cradle(c):
            return "Bloc de calage à sa forme, jeu \(f(c)) mm : la pièce s'y pose jusqu'à mi-hauteur."
        case let .drill(d, depth):
            return "Percée en \(f(d)) mm" + (depth.map { ", profondeur \(f($0)) mm." } ?? ", de part en part.")
        }
    }
}
