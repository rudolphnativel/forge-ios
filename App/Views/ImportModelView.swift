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
    /// Modèle à ouvrir directement (sortie du scan complet).
    var preloaded: URL?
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
    @State private var showCorrection = false
    @State private var measuredLength: Double?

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
                    Text("Scanne la pièce sur toutes ses faces avec l'iPhone, ou importe un modèle existant (USDZ, OBJ, STL, PLY).")
                } actions: {
                    if FullCapture.isSupported {
                        Button("Scanner la pièce", systemImage: "camera.viewfinder") { path.append(Route.capture(mode)) }
                            .buttonStyle(.glassProminent)
                            .tint(Theme.accent)
                        Button("Importer un fichier", systemImage: "folder") { showImporter = true }
                            .buttonStyle(.glass)
                    } else {
                        Button("Choisir un fichier", systemImage: "folder") { showImporter = true }
                            .buttonStyle(.glassProminent)
                            .tint(Theme.accent)
                    }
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
                        Slider(value: $scale, in: min(0.5, scale)...max(2, scale), step: 0.01).tint(Theme.accent)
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
                ToolbarItem(placement: .topBarLeading) {
                    Button("Corriger une cote", systemImage: "ruler") { showCorrection = true }
                }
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
            load(res, secured: true)
        }
        .sheet(isPresented: $showExport) {
            ExportPanel(mesh: result, name: "\(mode.title) \(fileName)")
                .presentationDetents([.medium, .large])
        }
        .alert("Corriger la plus grande longueur", isPresented: $showCorrection) {
            TextField("Longueur mesurée (mm)", value: $measuredLength, format: .number)
                .keyboardType(.decimalPad)
            Button("Appliquer") { applyCorrection() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Mesurée sur le scan : \(Measure.mm(longestSide)). Entre la cote relevée au pied à coulisse : toute la pièce est mise à l'échelle.")
        }
        .task {
            if let url = preloaded, original == nil { load(.success(url), secured: false) }
        }
        .alert("Import impossible", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    static let types: [UTType] = ModelImport.supportedExtensions.compactMap { UTType(filenameExtension: $0) }

    /// Plus grande dimension de la pièce telle qu'affichée (échelle comprise).
    private var longestSide: Double {
        let s = result.size
        return max(s.x, s.y, s.z)
    }

    private func applyCorrection() {
        guard let target = measuredLength, target > 0, longestSide > 0 else { return }
        withAnimation(Theme.spring) { scale *= target / longestSide }
        saved = false
    }

    private func load(_ res: Result<URL, Error>, secured: Bool) {
        do {
            let url = try res.get()
            let access = secured && url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            original = try ModelImport.load(url)
            fileName = url.deletingPathExtension().lastPathComponent
            saved = false
        } catch {
            self.error = error.localizedDescription
        }
    }
}
