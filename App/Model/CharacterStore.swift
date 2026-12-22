import Foundation
import GeometryKit

/// Personnage scanné, gardé dans l'app pour le poser ensuite dans un décor.
struct SavedCharacter: Codable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var bodyRaw: String
    var mesh: Mesh
    var colors: [RGB]
    var createdAt = Date()

    var body: AutoRig.Body { AutoRig.Body(rawValue: bodyRaw) ?? .human }
    var painted: PaintedMesh { PaintedMesh(mesh: mesh, triangleColors: colors) }

    init(name: String, body: AutoRig.Body, painted: PaintedMesh) {
        self.name = name
        self.bodyRaw = body.rawValue
        self.mesh = painted.mesh
        self.colors = painted.triangleColors
    }
}

/// Fichiers `.forgechar` rangés dans Documents/Personnages (visibles dans l'app Fichiers).
enum CharacterStore {
    static let fileExtension = "forgechar"

    static var directory: URL {
        URL.documentsDirectory.appending(path: "Personnages", directoryHint: .isDirectory)
    }

    @discardableResult
    static func save(_ character: SavedCharacter) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "\(character.id.uuidString).\(fileExtension)")
        try write(character, to: url)
        return url
    }

    static func write(_ character: SavedCharacter, to url: URL) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(character).write(to: url, options: .atomic)
    }

    static func load(_ url: URL) throws -> SavedCharacter {
        try PropertyListDecoder().decode(SavedCharacter.self, from: Data(contentsOf: url))
    }

    static func all() -> [SavedCharacter] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == fileExtension }
            .compactMap { try? load($0) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    static func delete(_ character: SavedCharacter) {
        try? FileManager.default.removeItem(at: directory.appending(path: "\(character.id.uuidString).\(fileExtension)"))
    }

    /// Fichier temporaire pour ouvrir un modèle (par exemple issu d'une photo) dans l'écran Personne ou animal.
    static func temporary(_ painted: PaintedMesh, name: String, body: AutoRig.Body) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).\(fileExtension)")
        try write(SavedCharacter(name: name, body: body, painted: painted), to: url)
        return url
    }
}
