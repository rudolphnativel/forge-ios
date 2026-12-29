import DesignSystem
import Foundation
import GeometryKit
import LocalAuthentication
import SwiftUI

/// Fichiers d'une maison (relevés bruts, 3D) : rangés hors de l'app Fichiers, protégés
/// tant que l'iPhone est verrouillé (F-99).
enum HouseFiles {
    /// `Application Support/Maisons/<id>/`.
    static func folder(for buildingID: UUID) -> URL {
        let base = URL.applicationSupportDirectory.appending(path: "Maisons", directoryHint: .isDirectory)
        let url = base.appending(path: buildingID.uuidString, directoryHint: .isDirectory)
        create(url)
        return url
    }

    /// Dossier d'un relevé brut.
    static func folder(for record: RoomScanRecord, in buildingID: UUID) -> URL {
        let url = folder(for: buildingID).appending(path: record.folder, directoryHint: .isDirectory)
        create(url)
        return url
    }

    static func url(_ file: String, of record: RoomScanRecord, in buildingID: UUID) -> URL {
        folder(for: record, in: buildingID).appending(path: file)
    }

    /// Fichier rangé directement dans le dossier de la maison (`Facades/…`), dossiers créés au besoin.
    static func file(_ path: String, in buildingID: UUID) -> URL {
        let url = folder(for: buildingID).appending(path: path)
        create(url.deletingLastPathComponent())
        return url
    }

    /// Écrit un fichier protégé (illisible tant que l'iPhone est verrouillé).
    static func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    /// Supprime tous les fichiers d'une maison (« Supprimer la maison »).
    static func remove(buildingID: UUID) {
        let base = URL.applicationSupportDirectory.appending(path: "Maisons", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: base.appending(path: buildingID.uuidString, directoryHint: .isDirectory))
    }

    private static func create(_ url: URL) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            try? fm.createDirectory(at: url, withIntermediateDirectories: true,
                                    attributes: [.protectionKey: FileProtectionType.complete])
        }
    }
}

/// Face ID (ou le code de l'iPhone) avant d'exporter un plan, une maquette ou un dossier de maison (F-99).
enum HouseExportLock {
    static func unlock() async -> Bool {
        let context = LAContext()
        var error: NSError?
        // Sans code ni Face ID réglé sur l'iPhone, rien ne peut être demandé : on laisse passer.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                  localizedReason: "Exporter un document de ta maison")) ?? false
    }
}

/// Bouton de partage d'un fichier de maison : Face ID d'abord, puis la feuille de partage.
struct HouseShareButton: View {
    let title: String
    let files: [URL]

    init(title: String, file: URL) { self.title = title; self.files = [file] }
    init(title: String, files: [URL]) { self.title = title; self.files = files }

    @State private var showShare = false
    @State private var refused = false

    var body: some View {
        Button {
            Task {
                if await HouseExportLock.unlock() { showShare = true } else { refused = true }
            }
        } label: {
            Label(title, systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.glassProminent)
        .sheet(isPresented: $showShare) { ShareSheet(items: files) }
        .alert("Export annulé", isPresented: $refused) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Il faut Face ID ou le code de l'iPhone pour exporter un document de ta maison.")
        }
    }
}

/// Feuille de partage d'iOS.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
