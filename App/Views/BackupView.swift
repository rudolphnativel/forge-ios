import DesignSystem
import SwiftData
import SwiftUI

/// Sauvegarder et restaurer (F-39).
struct BackupView: View {
    @Query(sort: \Project.createdAt) private var projects: [Project]
    @Environment(\.modelContext) private var context
    @AppStorage("derniereSauvegarde") private var lastBackup: Double = 0
    @State private var includePrivate = false
    @State private var exporting = false
    @State private var importing = false
    @State private var document: ArchiveDocument?
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                Label("Réinstalle Forge par-dessus, ne la supprime jamais : supprimer l'app efface tes projets.", systemImage: "exclamationmark.triangle")
                Label("L'app d'essai s'arrête au bout de 7 jours : branche l'iPhone au Mac avant pour la réinstaller.", systemImage: "calendar.badge.clock")
            }
            Section {
                Toggle("Inclure les scans de personnes et de salles", isOn: $includePrivate).tint(Theme.accent)
                Button("Sauvegarder mes \(projects.count) projets", systemImage: "square.and.arrow.down") { backup() }
                    .disabled(projects.isEmpty)
                if lastBackup > 0 {
                    LabeledContent("Dernière sauvegarde",
                                   value: Date(timeIntervalSince1970: lastBackup).formatted(date: .abbreviated, time: .shortened))
                }
            } footer: {
                Text("Choisis un dossier hors de Forge, par exemple « Sur mon iPhone › Téléchargements ».")
            }
            Section {
                Button("Restaurer une sauvegarde", systemImage: "arrow.counterclockwise") { importing = true }
            } footer: {
                Text("Les projets déjà présents ne sont pas doublés.")
            }
            if let message {
                Section { Text(message).foregroundStyle(Theme.accent) }
            }
        }
        .navigationTitle("Sauvegarde")
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "Forge-sauvegarde-\(Date().formatted(.iso8601.year().month().day()))") { result in
            switch result {
            case .success:
                lastBackup = Date().timeIntervalSince1970
                message = "Sauvegarde faite."
            case .failure(let error):
                message = "La sauvegarde n'a pas pu être écrite : \(error.localizedDescription)"
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            restore(result)
        }
    }

    private func backup() {
        let archive = ProjectArchive(projects: projects, includePrivate: includePrivate)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(archive) else { message = "La sauvegarde a échoué."; return }
        document = ArchiveDocument(data: data)
        exporting = true
    }

    private func restore(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { message = "Fichier non ouvert."; return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url),
              let archive = try? decoder.decode(ProjectArchive.self, from: data) else {
            message = "Ce fichier n'est pas une sauvegarde Forge."
            return
        }
        let added = archive.restore(into: context, existing: projects)
        try? context.save()
        message = added == 0 ? "Tous ces projets sont déjà là." : "\(added) projet\(added > 1 ? "s" : "") restauré\(added > 1 ? "s" : "")."
    }
}
