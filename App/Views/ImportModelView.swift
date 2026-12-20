import DesignSystem
import GeometryKit
import ScanKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Miroir et Copier : on part d'un modèle 3D (scan d'une autre app, Object Capture, STL…),
/// on le retourne en symétrie si besoin, on l'exporte prêt à imprimer.
struct ImportModelView: View {
    let mode: WorkMode
    @Binding var path: NavigationPath
    @Environment(\.modelContext) private var context

    enum MirrorAxis: String, CaseIterable, Identifiable {
        case x = "Gauche ↔ droite", y = "Avant ↔ arrière", z = "Haut ↔ bas"
        var id: String { rawValue }
        var normal: Vec3 {
            switch self {
            case .x: Vec3(1, 0, 0)
            case .y: Vec3(0, 1, 0)
            case .z: Vec3(0, 0, 1)
            }
        }
    }

    @State private var original: Mesh?
    @State private var fileName = ""
    @State private var axis: MirrorAxis = .x
    @State private var scale = 1.0
    @State private var showImporter = false
    @State private var showExport = false
    @State private var error: String?
    @State private var saved = false

    private var result: Mesh {
        guard let m = original else { return Mesh() }
        var out = m.scaled(by: scale)
        if mode == .mirror, let b = out.bounds {
            out = out.mirrored(across: Plane(origin: (b.min + b.max) / 2, normal: axis.normal))
        }
        return out.placedOnBed()
    }

    var body: some View {
        VStack(spacing: 0) {
            if original == nil {
                ContentUnavailableView {
                    Label(mode == .mirror ? "Pièce à retourner" : "Pièce à copier", systemImage: mode.systemImage)
                } description: {
                    Text("Importe le scan de la pièce (USDZ, OBJ, STL, PLY), par exemple depuis l'app Fichiers ou une app de scan. Le scan complet dans Forge arrive à la prochaine étape.")
                } actions: {
                    Button("Choisir un fichier", systemImage: "folder") { showImporter = true }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.accent)
                }
            } else {
                let r = result
                ZStack(alignment: .top) {
                    MeshPreview(mesh: r)
                    HStack {
                        MeasureBadge("L", value: r.size.x)
                        MeasureBadge("l", value: r.size.y)
                        MeasureBadge("h", value: r.size.z)
                    }
                    .padding(.top, 8)
                }
                VStack(alignment: .leading, spacing: 14) {
                    if mode == .mirror {
                        Picker("Symétrie", selection: $axis) {
                            ForEach(MirrorAxis.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    HStack {
                        Text("Échelle")
                        Slider(value: $scale, in: 0.5...2, step: 0.01).tint(Theme.accent)
                        Text(scale.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit().frame(width: 56)
                    }
                    if !r.isWatertight {
                        Label("Ce maillage n'est pas fermé : la plupart des trancheurs le réparent, mais vérifie l'aperçu.", systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(Theme.warning)
                    }
                }
                .padding(20)
                .background(Theme.surface)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(mode.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if original != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(saved ? "Enregistré" : "Enregistrer", systemImage: saved ? "checkmark" : "tray.and.arrow.down") {
                        context.insert(Project(name: "\(mode.title) – \(fileName)", mode: mode, summary: fileName, mesh: result))
                        saved = true
                    }
                    .disabled(saved)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Exporter", systemImage: "square.and.arrow.up") { showExport = true }
                }
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: Self.types) { res in
            load(res)
        }
        .sheet(isPresented: $showExport) {
            ExportPanel(mesh: result, name: "\(mode.title) \(fileName)")
                .presentationDetents([.medium, .large])
        }
        .alert("Import impossible", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    static let types: [UTType] = ModelImport.supportedExtensions.compactMap { UTType(filenameExtension: $0) }

    private func load(_ res: Result<URL, Error>) {
        do {
            let url = try res.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            original = try ModelImport.load(url)
            fileName = url.deletingPathExtension().lastPathComponent
            saved = false
        } catch {
            self.error = error.localizedDescription
        }
    }
}
