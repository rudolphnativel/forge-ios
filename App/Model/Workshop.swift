import Foundation
import GeometryKit

/// Matières proposées dans Mon atelier.
enum PrintMaterial: String, Codable, CaseIterable, Identifiable {
    case pla = "PLA"
    case petg = "PETG"
    case asa = "ASA"
    case abs = "ABS"
    case tpu = "TPU"
    case nylon = "Nylon"

    var id: String { rawValue }

    /// Usage conseillé, en mots simples (spécification, partie 7).
    var advice: String {
        switch self {
        case .pla: "Maison et intérieur. Ramollit vers 58 °C : jamais dans une voiture au soleil."
        case .petg: "Voiture à l'ombre, pièces qui fléchissent un peu. Ramollit vers 72 °C."
        case .asa: "Voiture au soleil et dehors : tient la chaleur et les UV."
        case .abs: "Tient la chaleur, mais se rétracte : agrandir légèrement la pièce."
        case .tpu: "Pièces souples (joints, butées) : presque sans jeu."
        case .nylon: "Pièces solides qui frottent. À sécher avant d'imprimer."
        }
    }
}

/// Mon atelier (F-16) : l'imprimante, la matière, et la correction de jeu apprise par matière.
/// Gardé sur l'iPhone ; rien ne part.
struct Workshop: Codable, Equatable {
    var printer: String = ""
    var material: PrintMaterial = .pla
    /// Corrections de jeu qui ont mené à « Pile », par matière (mm).
    var successes: [String: [Double]] = [:]
    /// Jeu relevé sur la plaque test, par matière (mm).
    var testPlateClearance: [String: Double] = [:]

    private static let key = "atelier"

    static var current: Workshop {
        get {
            guard let data = UserDefaults.standard.data(forKey: key),
                  let w = try? JSONDecoder().decode(Workshop.self, from: data) else { return Workshop() }
            return w
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key)
        }
    }

    /// Correction apprise pour une matière (moyenne des corrections réussies).
    func learnedCorrection(for m: PrintMaterial) -> Double {
        FitAdjuster.learnedCorrection(successes[m.rawValue] ?? [])
    }

    /// Jeu de départ conseillé pour un bouchon « tient sans forcer » dans cette matière.
    func startingClearance(for m: PrintMaterial) -> Double {
        if let plate = testPlateClearance[m.rawValue] { return plate }
        let base: Double = switch m {
        case .petg: 0.25
        case .tpu: 0.05
        default: 0.2
        }
        return max(0, base + learnedCorrection(for: m))
    }

    mutating func recordSuccess(correction: Double, material m: PrintMaterial) {
        successes[m.rawValue, default: []].append(correction)
    }
}
