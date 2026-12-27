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

/// Fichiers `.forgechar` rangés dans le dossier privé de l'app (Application Support/Personnages).
enum CharacterStore {
    static let fileExtension = "forgechar"

    /// Les scans de personnes restent hors de l'app Fichiers (F-48) : dossier privé de l'app.
    /// Un ancien dossier Documents/Personnages est déplacé ici au premier accès.
    static var directory: URL {
        let hidden = URL.applicationSupportDirectory.appending(path: "Personnages", directoryHint: .isDirectory)
        let old = URL.documentsDirectory.appending(path: "Personnages", directoryHint: .isDirectory)
        let fm = FileManager.default
        if fm.fileExists(atPath: old.path), !fm.fileExists(atPath: hidden.path) {
            try? fm.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
            try? fm.moveItem(at: old, to: hidden)
        }
        return hidden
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
