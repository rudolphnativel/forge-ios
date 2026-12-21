import DesignSystem
import GeometryKit
import SwiftData
import SwiftUI

/// Export : choix du format, contrôle d'imprimabilité, partage vers Fichiers, AirDrop ou le trancheur.
struct ExportPanel: View {
    let mesh: Mesh
    let name: String
    /// Version multicolore de la pièce (un filament par couleur), si elle existe.
    var multiColor: MultiColorPart? = nil

    enum Choice: Hashable, Identifiable {
        case plain(ExportFormat)
        case colored3MF
        case coloredOBJ

        var id: String { label }
        var label: String {
            switch self {
            case .plain(let f): f.displayName
            case .colored3MF: "3MF couleurs"
            case .coloredOBJ: "OBJ couleurs"
            }
        }
    }

    @State private var choice: Choice = .plain(.threeMF)
    @State private var fileURL: URL?
    @State private var error: String?

    private var choices: [Choice] {
        (multiColor != nil ? [.colored3MF, .coloredOBJ] : []) + ExportFormat.allCases.map { .plain($0) }
    }

    var body: some View {
        let report = PrintReport(mesh)
        NavigationStack {
            Form {
                Section {
                    Picker("Format", selection: $choice) {
                        ForEach(choices) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(footer)
                }

                if let part = multiColor, choice == .colored3MF || choice == .coloredOBJ {
                    Section("Filaments") {
                        let shares = part.surfaceShare
                        ForEach(part.palette.indices, id: \.self) { i in
                            HStack {
                                Circle().fill(Color(red: part.palette[i].r, green: part.palette[i].g, blue: part.palette[i].b))
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(.black.opacity(0.1)))
                                Text("Filament \(i + 1)")
                                Spacer()
                                Text(shares[i].formatted(.percent.precision(.fractionLength(0))))
                                    .foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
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
        .onAppear { if multiColor != nil { choice = .colored3MF } }
        .task(id: choice) { write() }
    }

    private var footer: String {
        switch choice {
        case .colored3MF: "Une couleur par filament. Bambu Studio, OrcaSlicer et PrusaSlicer proposent d'associer chaque couleur à un filament de l'AMS ou du MMU."
        case .coloredOBJ: "Archive ZIP (OBJ + MTL) : à décompresser puis glisser dans Bambu Studio, qui associe les couleurs aux filaments."
        default: "3MF garde l'unité (mm) : idéal pour Bambu Studio, PrusaSlicer, Cura. STL marche partout."
        }
    }

    private func write() {
        let safe = name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        let base = safe.isEmpty ? "Forge" : safe
        let data: Data
        let ext: String
        switch choice {
        case .plain(let f):
            data = MeshExporter.data(for: mesh, format: f, name: base); ext = f.fileExtension
        case .colored3MF:
            guard let part = multiColor else { return }
            data = MeshExporter.threeMF(part, name: base); ext = "3mf"
        case .coloredOBJ:
            guard let part = multiColor else { return }
            data = MeshExporter.coloredOBJArchive(part, name: base); ext = "zip"
        }
        let url = FileManager.default.temporaryDirectory.appending(path: "\(base).\(ext)")
        do {
            try data.write(to: url, options: .atomic)
            fileURL = url
            error = nil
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
