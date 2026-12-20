import DesignSystem
import GeometryKit
import SwiftData
import SwiftUI

/// Export : choix du format, contrôle d'imprimabilité, partage vers Fichiers, AirDrop ou le trancheur.
struct ExportPanel: View {
    let mesh: Mesh
    let name: String

    @State private var format: ExportFormat = .threeMF
    @State private var fileURL: URL?
    @State private var error: String?

    var body: some View {
        let report = PrintReport(mesh)
        NavigationStack {
            Form {
                Section {
                    Picker("Format", selection: $format) {
                        ForEach(ExportFormat.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("3MF garde l'unité (mm) : idéal pour Bambu Studio, PrusaSlicer, Cura. STL marche partout.")
                }

                Section("Contrôle") {
                    LabeledContent("Dimensions", value: "\(Measure.mm(report.size.x)) × \(Measure.mm(report.size.y)) × \(Measure.mm(report.size.z))")
                    LabeledContent("Poids estimé (PLA plein)", value: Measure.grams(report.mass()))
                    LabeledContent("Maillage fermé") {
                        Image(systemName: report.isWatertight ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(report.isWatertight ? Theme.success : Theme.warning)
                    }
                }

                Section {
                    if let url = fileURL {
                        ShareLink(item: url) {
                            Label("Partager \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.accent)
                    } else if let e = error {
                        Text(e).foregroundStyle(Theme.warning)
                    } else {
                        ProgressView()
                    }
                }
                .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Exporter")
            .navigationBarTitleDisplayMode(.inline)
        }
        .task(id: format) { write() }
    }

    private func write() {
        let safe = name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        let url = FileManager.default.temporaryDirectory.appending(path: "\(safe.isEmpty ? "Forge" : safe).\(format.fileExtension)")
        do {
            try MeshExporter.data(for: mesh, format: format, name: safe).write(to: url, options: .atomic)
            fileURL = url
        } catch {
            self.error = "Écriture du fichier impossible : \(error.localizedDescription)"
        }
    }
}

/// Détail d'un projet enregistré.
struct ProjectDetailView: View {
    let id: PersistentIdentifier
    @Environment(\.modelContext) private var context
    @State private var showExport = false

    var body: some View {
        if let project = context.model(for: id) as? Project {
            let mesh = project.mesh
            VStack(spacing: 0) {
                MeshPreview(mesh: mesh, autoRotate: true)
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(project.mode.title, systemImage: project.mode.systemImage).foregroundStyle(Theme.accent)
                        Text(project.summary).foregroundStyle(.secondary)
                        Text(project.createdAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(project.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Exporter", systemImage: "square.and.arrow.up") { showExport = true }
                }
            }
            .sheet(isPresented: $showExport) {
                ExportPanel(mesh: mesh, name: project.name).presentationDetents([.medium, .large])
            }
        } else {
            ContentUnavailableView("Projet introuvable", systemImage: "questionmark.folder")
        }
    }
}

/// Réglages : apparence et informations.
struct SettingsView: View {
    @AppStorage("apparence") private var appearance: Appearance = .light
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Picker("Apparence", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.label).tag($0) }
                }
                Section("À savoir") {
                    Label("Toutes les cotes sont en millimètres.", systemImage: "ruler")
                    Label("Surfaces noires, brillantes ou chromées : un spray matifiant améliore beaucoup le scan.", systemImage: "sparkles")
                    Label("Pièces non structurelles uniquement : pas de pièce de sécurité.", systemImage: "exclamationmark.shield")
                }
                Section {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")
                }
            }
            .navigationTitle("Réglages")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
        }
    }
}
