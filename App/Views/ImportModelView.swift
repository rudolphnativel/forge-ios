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
    /// Couleurs du scan (une par triangle), si le fichier est texturé.
    @State private var originalColors: [RGB]?
    @State private var multicolor = false
    @State private var filaments = 4
    @State private var fileName = ""
    @State private var axis: MirrorAxis = .x
    @State private var scale = 1.0
    @State private var showImporter = false
    @State private var showExport = false
    @State private var error: String?
    @State private var saved = false
    @State private var pegs: [Peg] = []
    @State private var placingPegs = false
    @State private var pegDiameter = 5.0
    @State private var pegLength = 8.0
    @State private var showOpeningScan = false
    @State private var openingFit: ContourFit?
    @State private var isFitting = false
    @State private var showCorrection = false
    @State private var measuredLength: Double?

    /// Pion de fixation posé sur la surface (repère de la pièce finale, mm).
    struct Peg: Equatable {
        var point: Vec3
        var normal: Vec3
    }

    /// Pièce finale : modèle transformé + pions (légèrement enfoncés pour se souder à la surface).
    private var finalMesh: Mesh {
        var m = result
        for p in pegs {
            m.append(cylinder(base: p.point - p.normal * 0.6, axis: p.normal, diameter: pegDiameter, length: pegLength + 0.6))
        }
        return m
    }

    /// Couleurs de la pièce finale (scan + pions gris), si le scan est en couleurs.
    private var finalColors: [RGB]? {
        guard let c = originalColors else { return nil }
        let pegTriangles = finalMesh.triangles.count - c.count
        return c + Array(repeating: RGB.gray, count: max(pegTriangles, 0))
    }

    /// Version multicolore réduite au nombre de filaments choisi.
    private var multiColorPart: MultiColorPart? {
        guard multicolor, let colors = finalColors else { return nil }
        return PaintedMesh(mesh: finalMesh, triangleColors: colors).quantized(to: filaments)
    }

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
                let r = finalMesh
                let mc = multiColorPart
                ZStack(alignment: .top) {
                    MeshPreview(mesh: r, triangleColors: mc.map { p in p.materialIndex.map { p.palette[$0] } }, onTap: placingPegs ? { point, normal in
                        withAnimation(Theme.spring) { pegs.append(Peg(point: point, normal: normal)) }
                    } : nil)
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
                    if originalColors != nil {
                        Toggle("Imprimer en couleurs", isOn: $multicolor.animation(Theme.spring)).tint(Theme.accent)
                        if multicolor {
                            Stepper("Filaments : \(filaments)", value: $filaments, in: 2...8)
                        }
                    }
                    if LiDAR.isAvailable {
                        openingSection
                    }
                    Toggle("Ajouter des pions de fixation", isOn: $placingPegs.animation(Theme.spring))
                        .tint(Theme.accent)
                    if placingPegs {
                        Text("Touche la face où le pion doit sortir. \(pegs.count) pion\(pegs.count > 1 ? "s" : "").")
                            .font(.footnote).foregroundStyle(.secondary)
                        MillimeterSlider("Diamètre du pion", value: $pegDiameter, in: 2...15, step: 0.5)
                        MillimeterSlider("Longueur du pion", value: $pegLength, in: 2...30, step: 0.5)
                        if !pegs.isEmpty {
                            Button("Retirer le dernier pion", systemImage: "arrow.uturn.backward") { _ = pegs.popLast() }
                                .buttonStyle(.glass)
                        }
                    }
                    if !result.isWatertight {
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
                        context.insert(Project(name: "\(mode.title) – \(fileName)", mode: mode, summary: fileName, mesh: finalMesh))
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
            ExportPanel(mesh: finalMesh, name: "\(mode.title) \(fileName)", multiColor: multiColorPart)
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
        .fullScreenCover(isPresented: $showOpeningScan) {
            OpeningScanView { outline in fitOnOpening(outline) }
        }
        .onChange(of: scale) { pegs.removeAll() }
        .onChange(of: axis) { pegs.removeAll() }
        .task {
            if let url = preloaded, original == nil { load(.success(url), secured: false) }
        }
        .alert("Import impossible", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    static let types: [UTType] = ModelImport.supportedExtensions.compactMap { UTType(filenameExtension: $0) }

    /// Calage sur l'emplacement vide : bouton, puis écart mesuré et proposition d'échelle.
    @ViewBuilder private var openingSection: some View {
        if isFitting {
            Label("Calage sur l'emplacement…", systemImage: "scope").foregroundStyle(Theme.accent)
        } else if let fit = openingFit {
            VStack(alignment: .leading, spacing: 8) {
                Label(fit.rmsError < 1.5 ? "La pièce correspond à l'emplacement" : "La forme diffère de l'emplacement",
                      systemImage: fit.rmsError < 1.5 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(fit.rmsError < 1.5 ? Theme.success : Theme.warning)
                Text("Écart moyen \(Measure.mm(fit.rmsError)), au pire \(Measure.mm(fit.maxError)). L'emplacement est \(sizeDifference(fit.scale)).")
                    .font(.footnote).foregroundStyle(.secondary)
                HStack {
                    if abs(fit.scale - 1) > 0.005 {
                        Button("Ajuster la taille", systemImage: "arrow.up.left.and.arrow.down.right") {
                            withAnimation(Theme.spring) { scale *= fit.scale }
                            openingFit = nil
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.accent)
                    }
                    Button("Refaire", systemImage: "arrow.clockwise") { showOpeningScan = true }
                        .buttonStyle(.glass)
                }
            }
        } else {
            Button("Caler sur l'emplacement vide", systemImage: "scope") { showOpeningScan = true }
                .buttonStyle(.glass)
        }
    }

    private func sizeDifference(_ s: Double) -> String {
        let pct = abs(s - 1) * 100
        if pct < 0.5 { return "à la même taille" }
        return (s > 1 ? "plus grand" : "plus petit") + " de " + pct.formatted(.number.precision(.fractionLength(1))) + " %"
    }

    private func fitOnOpening(_ outline: HoleOutline) {
        let mesh = result
        isFitting = true
        Task {
            let fit = await Task.detached(priority: .userInitiated) { () -> ContourFit? in
                guard let s = Fit2D.silhouette(of: mesh) else { return nil }
                return Fit2D.fit(s.outline, onto: outline.contour, allowScale: true)
            }.value
            withAnimation(Theme.spring) {
                openingFit = fit
                isFitting = false
            }
        }
    }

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
            if let painted = ModelImport.loadPainted(url) {
                original = painted.mesh
                originalColors = painted.triangleColors
            } else {
                original = try ModelImport.load(url)
                originalColors = nil
            }
            multicolor = false
            fileName = url.deletingPathExtension().lastPathComponent
            saved = false
        } catch {
            self.error = error.localizedDescription
        }
    }
}
