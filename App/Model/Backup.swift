import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Sauvegarde de tous les projets (F-39) : une archive JSON rangée hors de l'app, dans Fichiers.
/// Avec le compte Apple gratuit, l'app expire tous les 7 jours : l'archive survit à une suppression.
struct ProjectArchive: Codable {
    struct Entry: Codable {
        var name: String
        var modeRaw: String
        var createdAt: Date
        var summary: String
        var meshData: Data
        var contourData: Data?
        var smoothing: Int?
        var versionsData: Data?
        var material: String?
        var vehicle: String?
        var buildingData: Data?
    }

    var format = 1
    var date = Date()
    var projects: [Entry]

    /// Personnes et décors (salles, maisons) : gardés seulement si l'utilisateur l'accepte.
    static func isPrivate(_ modeRaw: String) -> Bool {
        modeRaw == WorkMode.body.rawValue || modeRaw == WorkMode.scene.rawValue || modeRaw == WorkMode.house.rawValue
    }

    @MainActor init(projects: [Project], includePrivate: Bool) {
        self.projects = projects
            .filter { includePrivate || !Self.isPrivate($0.modeRaw) }
            .map { Entry(name: $0.name, modeRaw: $0.modeRaw, createdAt: $0.createdAt, summary: $0.summary,
                         meshData: $0.meshData, contourData: $0.contourData, smoothing: $0.smoothing,
                         versionsData: $0.versionsData, material: $0.material, vehicle: $0.vehicle,
                         buildingData: $0.buildingData) }
    }

    /// Remet les projets dans l'app ; un projet déjà présent (même nom, même date) n'est pas doublé.
    /// Renvoie le nombre de projets ajoutés.
    @MainActor func restore(into context: ModelContext, existing: [Project]) -> Int {
        var added = 0
        for e in projects where !existing.contains(where: { $0.name == e.name && abs($0.createdAt.timeIntervalSince(e.createdAt)) < 1 }) {
            let p = Project(name: e.name, mode: WorkMode(rawValue: e.modeRaw) ?? .fill, summary: e.summary, mesh: .init())
            p.createdAt = e.createdAt
            p.meshData = e.meshData
            p.contourData = e.contourData
            p.smoothing = e.smoothing
            p.versionsData = e.versionsData
            p.material = e.material
            p.vehicle = e.vehicle
            p.buildingData = e.buildingData
            context.insert(p)
            added += 1
        }
        return added
    }
}

/// L'archive comme document, pour l'exporter ou l'importer avec Fichiers.
struct ArchiveDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let d = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = d
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
