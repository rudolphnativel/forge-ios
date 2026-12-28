import Foundation
import GeometryKit

/// Mes morceaux (F-65) : les pièces et formes gardées pour les reprendre ailleurs.
/// Rangées dans l'iPhone (réglages de l'app), en JSON : pas de compte, pas de nuage.
struct SavedPiece: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var part: FreePart
    var savedAt = Date()
}

@MainActor
enum PieceLibrary {
    private static let key = "forge.mesMorceaux"

    static var all: [SavedPiece] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let pieces = try? JSONDecoder().decode([SavedPiece].self, from: data) else { return [] }
        return pieces
    }

    static func save(_ name: String, _ part: FreePart) {
        var pieces = all
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        pieces.removeAll { $0.name == clean }
        pieces.insert(SavedPiece(name: clean.isEmpty ? part.name : clean, part: part), at: 0)
        store(Array(pieces.prefix(60)))
    }

    static func remove(_ piece: SavedPiece) {
        store(all.filter { $0.id != piece.id })
    }

    private static func store(_ pieces: [SavedPiece]) {
        if let data = try? JSONEncoder().encode(pieces) { UserDefaults.standard.set(data, forKey: key) }
    }
}
