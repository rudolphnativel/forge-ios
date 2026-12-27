import DesignSystem
import GeometryKit
import ScanKit
import SwiftUI
import UniformTypeIdentifiers

/// Personne ou animal : on scanne en tournant autour (ou on importe un scan),
/// puis on choisit une figurine à imprimer ou un personnage à animer.
struct BodySourceView: View {
    @Binding var path: NavigationPath
    @State private var showImporter = false
    /// Accord de la personne scannée (F-35, F-49) : obligatoire avant le scan d'une personne.
    @State private var consent = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Qui veux-tu scanner ?").font(.title2.bold())
                Text("La personne ou l'animal doit rester immobile pendant que tu tournes autour, deux tours suffisent : un à hauteur d'épaules, un plus bas.")
                    .foregroundStyle(.secondary)
                Toggle(isOn: $consent) {
                    Text("La personne scannée est d'accord (ses parents pour un enfant), ou c'est un animal.")
                        .font(.subheadline)
                }
                .tint(Theme.accent)
                PrimaryButton("Scanner en tournant autour", systemImage: "figure.walk.circle") {
                    path.append(Route.capture(.body))
                }
                .disabled(!consent)
                .opacity(consent ? 1 : 0.5)
                GlassButton("Ouvrir un scan déjà fait", systemImage: "folder") { showImporter = true }
                Label("Un animal qui bouge ? Attends qu'il dorme, ou scanne-le en plusieurs fois.", systemImage: "pawprint")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(WorkMode.body.title)
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: ModelImport.supportedExtensions.compactMap { UTType(filenameExtension: $0) }) { result in
            if case .success(let url) = result {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let copy = FileManager.default.temporaryDirectory.appending(path: url.lastPathComponent)
                try? FileManager.default.removeItem(at: copy)
                if (try? FileManager.default.copyItem(at: url, to: copy)) != nil { path.append(Route.bodyModel(copy)) }
            }
        }
    }
}

struct BodyModelView: View {
    let url: URL
    @Environment(\.modelContext) private var context

    enum Use: String, CaseIterable, Identifiable {
        case print = "Imprimer"
        case doll = "Poupée"
        case animate = "Animer"
        var id: String { rawValue }
    }

    @State private var source: PaintedMesh?
    @State private var body3D: AutoRig.Body = .human
    @State private var use: Use = .print
    @State private var height = 120.0
    @State private var base = true
    @State private var filaments = 4
    @State private var budget = 20_000
    @State private var printPart: MultiColorPart?
    @State private var animated: (mesh: PaintedMesh, skeleton: Skeleton?)?
    @State private var glbURL: URL?
    @State private var showExport = false
    @State private var error: String?
    @State private var saved = false
    @State private var dollSettings = DollSettings()
    @State private var dollPieces: [String] = []
    @State private var realHeight = 1700.0
    @State private var clipNames: [String] = []
    @State private var keptCharacter = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                preview.background(Theme.background)
                if let size = displayedSize {
                    HStack {
                        MeasureBadge("h", value: size.z)
                        MeasureBadge("L", value: max(size.x, size.y))
                    }
                    .padding(.top, 8)
                }
            }
            controls
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(body3D == .human ? "Personne" : "Animal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if use != .animate, printPart != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(saved ? "Enregistré" : "Enregistrer", systemImage: saved ? "checkmark" : "tray.and.arrow.down") { save() }
                        .disabled(saved)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Exporter", systemImage: "square.and.arrow.up") { showExport = true }
                }
            }
        }
        .task { await load() }
        .task(id: Key(body: body3D, use: use, height: height, base: base, filaments: filaments, budget: budget,
                      doll: dollSettings, realHeight: realHeight, loaded: source != nil)) { await rebuild() }
        .onChange(of: body3D) { if body3D != .human, use == .doll { use = .print } }
        .sheet(isPresented: $showExport) {
            if let part = printPart {
                ExportPanel(mesh: part.mesh, name: use == .doll ? "Poupee" : "Figurine", multiColor: part,
                            warning: use == .doll ? "Petits morceaux : pas pour les moins de 3 ans." : nil).presentationDetents([.medium, .large])
            }
        }
    }

    private struct Key: Equatable {
        var body: AutoRig.Body, use: Use, height: Double, base: Bool, filaments: Int, budget: Int
        var doll: DollSettings, realHeight: Double, loaded: Bool
    }

    private var displayedSize: Vec3? {
        use == .animate ? animated?.mesh.mesh.size : printPart?.mesh.size
    }

    @ViewBuilder private var preview: some View {
        if let part = printPart, use != .animate {
            MeshPreview(mesh: part.mesh, triangleColors: part.materialIndex.map { part.palette[$0] })
        } else if let a = animated, use == .animate {
            let withBones = Self.withBones(a.mesh, skeleton: a.skeleton)
            MeshPreview(mesh: withBones.mesh, triangleColors: withBones.triangleColors)
        } else if let error {
            ContentUnavailableView("Scan illisible", systemImage: "exclamationmark.triangle", description: Text(error))
        } else {
            ProgressView("Préparation du modèle…").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var controls: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Sujet", selection: $body3D) {
                    Text("Personne").tag(AutoRig.Body.human)
                    Text("Animal à 4 pattes").tag(AutoRig.Body.fourLegged)
                }
                .pickerStyle(.segmented)
                Picker("Usage", selection: $use) {
                    ForEach(Use.allCases.filter { $0 != .doll || body3D == .human }) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if use == .doll {
                    MillimeterSlider("Taille de la poupée", value: $dollSettings.height, in: 100...400, step: 10)
                    HStack {
                        Text("Cheveux").font(.subheadline)
                        Slider(value: $dollSettings.hairSmoothing, in: 0...1, step: 0.1).tint(Theme.accent)
                        Text(dollSettings.hairSmoothing > 0.6 ? "coque lisse" : dollSettings.hairSmoothing > 0.2 ? "relief léger" : "tel quel")
                            .font(.subheadline).foregroundStyle(.secondary).frame(width: 90)
                    }
                    MillimeterSlider("Jeu des pivots", value: $dollSettings.clearance, in: 0.1...0.5, step: 0.05)
                    Stepper("Filaments : \(filaments)", value: $filaments, in: 1...8)
                    if !dollPieces.isEmpty {
                        Text("\(dollPieces.count) morceaux sur la plaque. Les chevilles relient cou, épaules, coudes, hanches et genoux : enfonce-les, les membres pivotent. Les cheveux restent collés au crâne, en une seule coque.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else if use == .print {
                    MillimeterSlider("Hauteur", value: $height, in: 30...300, step: 5)
                    Toggle("Socle pour tenir debout", isOn: $base).tint(Theme.accent)
                    Stepper("Filaments : \(filaments)", value: $filaments, in: 1...8)
                } else {
                    Picker("Détail", selection: $budget) {
                        Text("Léger (jeu mobile)").tag(5_000)
                        Text("Moyen").tag(20_000)
                        Text("Fin").tag(60_000)
                    }
                    MillimeterSlider("Taille réelle", value: $realHeight, in: 50...2500, step: 10)
                    Text("Squelette posé automatiquement (os en orange), doigts et visage compris. Animations incluses : \(clipNames.joined(separator: ", ")). Le fichier .glb s'ouvre dans Blender, Unity, Unreal ou Godot.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let glbURL {
                        ShareLink(item: glbURL) {
                            Label("Exporter le personnage (.glb)", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.accent)
                    }
                    GlassButton(keptCharacter ? "Gardé pour tes décors" : "Garder pour un décor",
                                systemImage: keptCharacter ? "checkmark" : "person.crop.square.badge.plus") { keepCharacter() }
                        .disabled(keptCharacter || animated == nil)
                    Text(body3D == .human
                         ? "Pour un bon squelette : bras écartés, jambes un peu ouvertes pendant le scan."
                         : "Pour un bon squelette : l'animal debout, les quatre pattes visibles.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .frame(height: 290)
        .background(Theme.surface)
    }

    private func load() async {
        guard source == nil else { return }
        let url = self.url
        if url.pathExtension == CharacterStore.fileExtension, let saved = try? CharacterStore.load(url) {
            source = saved.painted.mapped { $0.placedOnBed() }
            body3D = saved.body
            use = .animate
            realHeight = source?.mesh.size.z ?? realHeight
            return
        }
        let result = await Task.detached(priority: .userInitiated) { () -> PaintedMesh? in
            let painted = ModelImport.loadPainted(url) ?? (try? ModelImport.load(url)).map { PaintedMesh(mesh: $0) }
            guard var p = painted, !p.mesh.isEmpty else { return nil }
            // Scans USD/PLY : y vers le haut → z vers le haut.
            if !["stl", "obj"].contains(url.pathExtension.lowercased()) {
                p = p.mapped { $0.mapped { Vec3($0.x, -$0.z, $0.y) } }
            }
            return p.mapped { $0.placedOnBed() }
        }.value
        if let result {
            source = result
            realHeight = result.mesh.size.z
        } else { error = "Ce fichier ne contient pas de modèle 3D lisible." }
    }

    private func rebuild() async {
        guard let source else { return }
        let use = self.use, body = body3D, h = height, base = self.base, n = filaments, budget = self.budget
        if use == .doll {
            let ds = dollSettings
            let result = await Task.detached(priority: .userInitiated) { () -> (MultiColorPart, [String])? in
                guard let pieces = try? DollBuilder.build(from: source, settings: ds) else { return nil }
                return (DollBuilder.plate(pieces).quantized(to: n), pieces.map(\.name))
            }.value
            if let result {
                error = nil
                withAnimation(Theme.spring) { printPart = result.0 }
                dollPieces = result.1
            } else {
                printPart = nil
                error = "Impossible de découper ce scan en poupée : il faut une personne debout, bras écartés."
            }
            saved = false
        } else if use == .print {
            let part = await Task.detached(priority: .userInitiated) { () -> MultiColorPart in
                var p = source.mapped { m in m.scaled(by: h / max(m.size.z, 1e-6)).placedOnBed() }
                if base, let b = p.mesh.bounds {
                    let c = (b.min + b.max) / 2
                    let d = max(b.max.x - b.min.x, b.max.y - b.min.y) * 1.1
                    let plate = cylinder(base: Vec3(c.x, c.y, -2.5), axis: Vec3(0, 0, 1), diameter: d, length: 3, segments: 96)
                    p = PaintedMesh(mesh: p.mesh.appending(plate),
                                    triangleColors: p.triangleColors + Array(repeating: RGB(0.25, 0.25, 0.27), count: plate.triangles.count))
                    p = p.mapped { $0.placedOnBed() }
                }
                return p.quantized(to: n)
            }.value
            withAnimation(Theme.spring) { printPart = part }
            saved = false
        } else {
            let target = realHeight
            let result = await Task.detached(priority: .userInitiated) { () -> (PaintedMesh, Skeleton?, URL?, [String]) in
                let sized = source.mapped { $0.scaled(by: target / max($0.size.z, 1e-6)).placedOnBed() }
                let light = sized.welded(tolerance: target / 2000).simplified(targetTriangles: budget)
                let item = SceneItem.character(name: body == .human ? "personnage" : "animal", painted: light, body: body)
                let data = MeshExporter.glbScene([item])
                let file = FileManager.default.temporaryDirectory
                    .appending(path: body == .human ? "forge-personnage.glb" : "forge-animal.glb")
                let ok = (try? data.write(to: file)) != nil
                return (light, item.skeleton, ok ? file : nil, item.clips.map(\.name))
            }.value
            withAnimation(Theme.spring) { animated = (result.0, result.1) }
            glbURL = result.2
            clipNames = result.3
            keptCharacter = false
        }
    }

    /// Ajoute de petits losanges orange aux articulations pour voir le squelette.
    static func withBones(_ painted: PaintedMesh, skeleton: Skeleton?) -> PaintedMesh {
        guard let skeleton, let b = painted.mesh.bounds else { return painted }
        let r = (b.max - b.min).length * 0.012
        var mesh = painted.mesh
        var colors = painted.triangleColors
        for j in skeleton.joints {
            let p = j.position
            let base = mesh.vertices.count
            mesh.vertices += [p + Vec3(r, 0, 0), p - Vec3(r, 0, 0), p + Vec3(0, r, 0),
                              p - Vec3(0, r, 0), p + Vec3(0, 0, r), p - Vec3(0, 0, r)]
            let faces = [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)]
            for f in faces { mesh.triangles.append(Triangle(base + f.0, base + f.1, base + f.2)) }
            colors += Array(repeating: RGB(0.95, 0.42, 0.11), count: faces.count)
        }
        return PaintedMesh(mesh: mesh, triangleColors: colors)
    }

    private func keepCharacter() {
        guard let a = animated else { return }
        let count = CharacterStore.all().count + 1
        let name = (body3D == .human ? "Personnage " : "Animal ") + "\(count)"
        if (try? CharacterStore.save(SavedCharacter(name: name, body: body3D, painted: a.mesh))) != nil {
            keptCharacter = true
        }
    }

    private func save() {
        guard let part = printPart else { return }
        let title = use == .doll ? "Poupée" : body3D == .human ? "Figurine personne" : "Figurine animal"
        context.insert(Project(name: title, mode: .body,
                               summary: "\(part.palette.count) couleurs, h \(Measure.mm(part.mesh.size.z, decimals: 0))",
                               mesh: part.mesh))
        saved = true
    }
}
