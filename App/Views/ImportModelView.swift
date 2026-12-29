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
    // Fixations posées au doigt.
    @State private var manualFixtures: [PlacedFixture] = []
    @State private var placing = false
    @State private var manualKind: ManualKind = .peg
    @State private var size = 5.0
    @State private var size2 = 8.0
    // Calage sur l'emplacement vide et fixations proposées.
    @State private var showOpeningScan = false
    @State private var opening: HoleOutline?
    @State private var proposals: [FixtureProposal] = []
    @State private var accepted: Set<UUID> = []
    @State private var openingFit: ContourFit?
    @State private var fitMirrored = false
    @State private var silhouettePlane: Plane?
    @State private var otherSide = false
    @State private var panelThickness = 1.0
    @State private var isFitting = false
    @State private var showCorrection = false
    @State private var measuredLength: Double?
    // Nettoyage du scan : table retirée, pièce ronde refaite.
    @State private var beforeCleanup: (mesh: Mesh, colors: [RGB]?)?
    @State private var roundAnalysis: RoundPart.Analysis?
    @State private var roundHollow = true
    @State private var roundWall = 2.0
    @State private var cleanupNote: String?

    /// Fixation posée au doigt sur la surface (repère de la pièce finale, mm).
    struct PlacedFixture: Equatable {
        var kind: FixtureKind
        var point: Vec3
        var normal: Vec3
    }

    enum ManualKind: String, CaseIterable, Identifiable {
        case peg = "Pion", screw = "Vis", roundClip = "Clip rond", rectClip = "Clip rect."
        var id: String { rawValue }
    }

    private func manualFixtureKind() -> FixtureKind {
        switch manualKind {
        case .peg: .peg(diameter: size, length: size2)
        case .screw: .screwBoss(screwDiameter: size, length: size2)
        case .roundClip: .roundClip(holeDiameter: size, panelThickness: panelThickness)
        case .rectClip: .rectClip(width: size2, height: size, panelThickness: panelThickness)
        }
    }

    /// Pièce finale : modèle transformé + fixations (légèrement enfoncées pour se souder à la surface).
    private var finalMesh: Mesh {
        var m = result
        for f in manualFixtures {
            if let fx = try? FixtureBuilder.placed(f.kind, at: f.point, outward: f.normal) { m.append(fx) }
        }
        if let fit = openingFit, let plane = silhouettePlane {
            let chosen = proposals.filter { accepted.contains($0.id) }.map { p -> FixtureProposal in
                var q = p
                // L'épaisseur de tôle réglée s'applique aux clips proposés.
                switch q.kind {
                case .roundClip(let d, _): q.kind = .roundClip(holeDiameter: d, panelThickness: panelThickness)
                case .rectClip(let w, let h, _): q.kind = .rectClip(width: w, height: h, panelThickness: panelThickness)
                default: break
                }
                return q
            }
            m.append(FixturePlacement.mesh(for: chosen, on: result, silhouettePlane: plane, fit: fit,
                                           mirrored: fitMirrored, otherSide: otherSide))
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
                    Label(mode == .mirror ? "Objet à retourner" : "Objet à copier", systemImage: mode.systemImage)
                } description: {
                    Text("Scanne l'objet sur toutes ses faces avec l'iPhone, ou importe un modèle existant (USDZ, OBJ, STL, PLY).")
                } actions: {
                    if FullCapture.isSupported {
                        Button("Scanner l'objet", systemImage: "camera.viewfinder") { path.append(Route.capture(mode)) }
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
                    MeshPreview(mesh: r, triangleColors: mc.map { p in p.materialIndex.map { p.palette[$0] } }, onTap: placing ? { point, normal in
                        withAnimation(Theme.spring) {
                            manualFixtures.append(PlacedFixture(kind: manualFixtureKind(), point: point, normal: normal))
                        }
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
                    cleanupSection
                    if LiDAR.isAvailable {
                        openingSection
                    }
                    Toggle("Poser des fixations au doigt", isOn: $placing.animation(Theme.spring))
                        .tint(Theme.accent)
                    if placing {
                        Picker("Type", selection: $manualKind) {
                            ForEach(ManualKind.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        switch manualKind {
                        case .peg:
                            MillimeterSlider("Diamètre", value: $size, in: 2...15, step: 0.5)
                            MillimeterSlider("Longueur", value: $size2, in: 2...30, step: 0.5)
                        case .screw:
                            MillimeterSlider("Diamètre de vis", value: $size, in: 2...6, step: 0.5)
                            MillimeterSlider("Longueur du fût", value: $size2, in: 4...25, step: 0.5)
                        case .roundClip:
                            MillimeterSlider("Diamètre du trou", value: $size, in: 5...16, step: 0.5)
                        case .rectClip:
                            MillimeterSlider("Largeur du trou", value: $size, in: 3...20, step: 0.5)
                            MillimeterSlider("Longueur du trou", value: $size2, in: 5...40, step: 0.5)
                        }
                        Text("Touche la face d'où la fixation doit sortir. \(manualFixtures.count) posée\(manualFixtures.count > 1 ? "s" : "").")
                            .font(.footnote).foregroundStyle(.secondary)
                        if !manualFixtures.isEmpty {
                            Button("Retirer la dernière", systemImage: "arrow.uturn.backward") { _ = manualFixtures.popLast() }
                                .buttonStyle(.glass)
                        }
                    }
                    if !result.isWatertight {
                        Label("Cette pièce n'est pas fermée : ton logiciel d'impression la répare souvent, mais vérifie l'aperçu. On ne pourra pas la couper ni la percer.", systemImage: "exclamationmark.triangle")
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
                ToolbarItem(placement: .topBarLeading) {
                    // Création libre (F-55) : partir de cette pièce et lui ajouter ce qu'on veut.
                    Button("Créer à partir de cette pièce", systemImage: "wand.and.stars") {
                        FreeStart.pending = FreeStart(name: fileName, mesh: finalMesh)
                        path.append(Route.create)
                    }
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
            OpeningScanView { outline, features in
                opening = outline
                proposals = features.compactMap { FixtureRules.propose(for: $0, panelThickness: panelThickness) }
                accepted = Set(proposals.map(\.id))
                fitOnOpening(outline)
            }
        }
        .onChange(of: scale) { manualFixtures.removeAll(); if let o = opening { fitOnOpening(o) } }
        .onChange(of: axis) { manualFixtures.removeAll(); if let o = opening { fitOnOpening(o) } }
        .task {
            if let url = preloaded, original == nil { load(.success(url), secured: false) }
        }
        .alert("Import impossible", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    static let types: [UTType] = ModelImport.supportedExtensions.compactMap { UTType(filenameExtension: $0) }

    /// Calage sur l'emplacement vide : bouton, puis écart mesuré et proposition d'échelle.
    /// Nettoyer le scan : retirer la table restée dessous, refaire une pièce ronde parfaitement régulière.
    @ViewBuilder private var cleanupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nettoyer le scan").font(.subheadline.bold())
            HStack(spacing: 10) {
                GlassButton("Retirer la table", systemImage: "rectangle.portrait.bottomhalf.inset.filled") { removeTable() }
                if beforeCleanup != nil {
                    GlassButton("Annuler", systemImage: "arrow.uturn.backward") { undoCleanup() }
                }
            }
            if let round = roundAnalysis, round.isRound {
                Toggle("Creuse, ouverte en haut (bol, pot)", isOn: $roundHollow).tint(Theme.accent)
                if roundHollow {
                    MillimeterSlider("Épaisseur de paroi (mesurée au bord)", value: $roundWall, in: 0.8...6, step: 0.2)
                }
                PrimaryButton("Pièce ronde", systemImage: "circle.circle") { makeRound(round) }
                Text("L'objet est rond : Forge peut le refaire parfaitement régulier, à partir de son profil.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let cleanupNote {
                Text(cleanupNote).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .task(id: original?.vertices.count) {
            guard let m = original else { roundAnalysis = nil; return }
            roundAnalysis = await Task.detached(priority: .userInitiated) { RoundPart.analyze(m) }.value
        }
    }

    private func removeTable() {
        guard let m = original else { return }
        guard let cleaned = ScanCleanup.removingTable(from: m) else {
            cleanupNote = "Pas de table trouvée sous l'objet : rien à retirer."
            return
        }
        if beforeCleanup == nil { beforeCleanup = (m, originalColors) }
        withAnimation(Theme.spring) {
            original = cleaned
            originalColors = nil
            multicolor = false
        }
        cleanupNote = "Table retirée, dessous refermé à plat."
        saved = false
    }

    private func makeRound(_ a: RoundPart.Analysis) {
        guard let m = original else { return }
        if beforeCleanup == nil { beforeCleanup = (m, originalColors) }
        withAnimation(Theme.spring) {
            original = RoundPart.rebuild(a, wall: roundHollow ? roundWall : nil)
            originalColors = nil
            multicolor = false
        }
        cleanupNote = roundHollow
            ? "Pièce ronde refaite, creuse, paroi de \(Measure.mm(roundWall, decimals: 1))."
            : "Pièce ronde refaite, pleine."
        saved = false
    }

    private func undoCleanup() {
        guard let before = beforeCleanup else { return }
        withAnimation(Theme.spring) {
            original = before.mesh
            originalColors = before.colors
        }
        beforeCleanup = nil
        cleanupNote = nil
        saved = false
    }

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
                fixtureProposals
                HStack {
                    if abs(fit.scale - 1) > 0.005 {
                        Button("Ajuster la taille", systemImage: "arrow.up.left.and.arrow.down.right") {
                            withAnimation(Theme.spring) { scale *= fit.scale }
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

    /// Fixations proposées d'après les trous et vis repérés sur l'emplacement.
    @ViewBuilder private var fixtureProposals: some View {
        if proposals.isEmpty {
            Text("Aucun trou ni vis repéré sur l'emplacement : tu peux poser des fixations au doigt.")
                .font(.footnote).foregroundStyle(.secondary)
        } else {
            Text("Fixations proposées").font(.subheadline.bold())
            ForEach(proposals) { p in
                Toggle(isOn: Binding(
                    get: { accepted.contains(p.id) },
                    set: { on in if on { accepted.insert(p.id) } else { accepted.remove(p.id) } }
                )) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(p.kind.title) · \(p.kind.detail)").font(.subheadline)
                            Text(p.reason).font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: p.kind.systemImage).foregroundStyle(Theme.accent)
                    }
                }
                .tint(Theme.accent)
            }
            if proposals.contains(where: { if case .screwBoss = $0.kind { false } else { true } }) {
                MillimeterSlider("Épaisseur de la tôle", value: $panelThickness, in: 0.5...4, step: 0.1)
            }
            Toggle("Fixations sur l'autre face", isOn: $otherSide.animation(Theme.spring)).tint(Theme.accent)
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
            let found = await Task.detached(priority: .userInitiated) { () -> (ContourFit, Bool, Plane)? in
                guard let s = Fit2D.silhouette(of: mesh),
                      let r = Fit2D.fitAllowingMirror(s.outline, onto: outline.contour, allowScale: true) else { return nil }
                return (r.fit, r.mirrored, s.plane)
            }.value
            withAnimation(Theme.spring) {
                openingFit = found?.0
                fitMirrored = found?.1 ?? false
                silhouettePlane = found?.2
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
            // Scans USD/PLY : y vers le haut → z vers le haut, sinon la pièce sort couchée sur le côté.
            let yUp = !["stl", "obj"].contains(url.pathExtension.lowercased())
            let upright: (Mesh) -> Mesh = { yUp ? $0.mapped { Vec3($0.x, -$0.z, $0.y) } : $0 }
            if let painted = ModelImport.loadPainted(url) {
                original = upright(painted.mesh)
                originalColors = painted.triangleColors
            } else {
                original = try upright(ModelImport.load(url))
                originalColors = nil
            }
            multicolor = false
            fileName = url.deletingPathExtension().lastPathComponent
            beforeCleanup = nil
            cleanupNote = nil
            saved = false
        } catch {
            self.error = error.localizedDescription
        }
    }
}
