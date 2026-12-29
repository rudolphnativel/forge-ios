import AIKit
import DesignSystem
import GeometryKit
import ScanKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Pièce de départ de la création libre : un scan, un projet ou un fichier 3D.
struct FreeStart {
    var name: String
    var mesh: Mesh
    /// Contour relevé (projets Combler, Réparer) : peut devenir une forme de la pièce.
    var contour: Contour?

    /// Passage de relais depuis un autre écran (Copier, Miroir) vers Créer.
    @MainActor static var pending: FreeStart?
}

/// Créer (F-12, F-55) : création libre. On part de rien, d'une pièce scannée, d'un projet ou d'un fichier ;
/// on dit ce qu'on veut, on retouche en phrase ou à la main autant de fois qu'on veut.
/// L'IA remplit la liste des formes ; GeometryKit construit la pièce aux cotes.
struct CreateView: View {
    @Binding var path: NavigationPath
    /// Projet rouvert pour être retravaillé.
    var project: Project?
    /// Pièce de départ donnée par l'écran qui ouvre Créer (projet enregistré).
    var initialStart: FreeStart?
    /// Pièce déjà préparée (tablette de niche, F-102) et la phrase à afficher avec.
    var initialPart: FreePart?
    var initialNote: String?
    @Environment(\.modelContext) private var context

    @State private var part: FreePart?
    @State private var history: [FreePart] = []
    @State private var start: FreeStart?
    /// Pièce de départ posée sur le plateau et centrée, et formes ajoutées construites (gardées en mémoire).
    @State private var startMesh = Mesh()
    /// La pièce de départ telle qu'on la voit et l'exporte : creusée par les formes « creuses » (F-62).
    @State private var shownStart = Mesh()
    /// La pièce de départ est fermée : on peut la couper, la creuser, l'épaissir.
    @State private var startClosed = false
    /// Retouche du scan à annuler.
    @State private var scanUndo: Mesh?
    @State private var showCut = false
    @State private var cutHeight = 10.0
    @State private var cutKeepBelow = true
    @State private var showKeep = false
    @State private var keepName = ""
    @State private var added = Mesh()
    @State private var buildError: String?
    @State private var includeStart = true
    @State private var request = ""
    @State private var isThinking = false
    @State private var error: String?
    @State private var note: String?
    /// Question posée quand une cote manque (F-61) : on touche une réponse au lieu de la deviner.
    @State private var question: FreeQuestion?
    /// Endroit touché sur la pièce (F-59) : le prochain ajout s'y pose.
    @State private var anchor: (point: Vec3, normal: Vec3)?
    /// Mesure en deux points sur la pièce (F-60).
    @State private var measuring = false
    @State private var measurePoints: [Vec3] = []
    @State private var showExport = false
    @State private var showEditor = false
    @State private var showProjects = false
    @State private var showImporter = false
    @State private var showOnline = false
    @State private var saved = false
    /// Projet enregistré automatiquement (F-67) ; une retouche d'un projet rouvert crée une seule version.
    @State private var savedProject: Project?
    @State private var versioned = false
    @State private var didLoad = false
    @FocusState private var focused: Bool

    private let ideas = [
        "Bouchon de 30 mm, 8 mm d'épaisseur, avec un pas de vis M8 au milieu",
        "Plaque 80 × 50 × 4 mm avec quatre trous de 4 mm",
        "Bouchon pour bouteille d'eau, qui se visse",
        "Boîte 60 × 40 × 30 évidée, paroi 2 mm",
        "Vis M6 longueur 30",
        "Plaque 80 × 50 × 4, arêtes arrondies, écris FORGE dessus",
        "Disque de 50, 5 mm d'épaisseur, 6 trous de 4 en cercle de 36",
    ]

    // MARK: Pièce construite

    private var startingPiece: StartingPiece? {
        guard let start, let b = startMesh.bounds else { return nil }
        return StartingPiece(name: start.name, size: b.max - b.min)
    }

    private func setStart(_ s: FreeStart?) {
        start = s
        if let s, let b = s.mesh.bounds {
            startMesh = s.mesh.translated(by: Vec3(-(b.min.x + b.max.x) / 2, -(b.min.y + b.max.y) / 2, -b.min.z))
        } else {
            startMesh = Mesh()
        }
        startClosed = !startMesh.isEmpty && MeshEdit.isClosed(startMesh)
        scanUndo = nil
        rebuild()
    }

    private func rebuild() {
        buildError = nil
        added = Mesh()
        shownStart = startMesh
        guard let part, !part.elements.isEmpty else { return }
        do {
            // Sur une pièce de départ, des formes qui ne font que creuser sont permises (« perce ici »).
            if !(part.isOnlyCuts && start != nil) { added = try part.build() }
            if start != nil, includeStart, part.elements.contains(where: \.isCut) {
                shownStart = try MeshEdit.carve(startMesh, with: part)
            }
        } catch {
            added = Mesh()
            buildError = error.localizedDescription
        }
    }

    /// Ce qui part dans le fichier : la pièce de départ (si on la garde) et les formes ajoutées.
    private var finalMesh: Mesh {
        var m = includeStart ? shownStart : Mesh()
        m.append(added)
        return m.placedOnBed()
    }

    /// Aperçu : la pièce de départ en gris, les formes ajoutées en orange.
    private var previewColors: [RGB]? {
        guard start != nil || !markers.mesh.isEmpty else { return nil }
        return Array(repeating: RGB.gray, count: shownStart.triangles.count)
            + Array(repeating: RGB(0.95, 0.42, 0.11), count: added.triangles.count)
    }

    /// Repères à l'écran : point touché en orange, points de mesure en bleu.
    private var markers: (mesh: Mesh, colors: [RGB]) {
        let size = max(1.2, (previewMesh.size.length) / 70)
        var mesh = Mesh(), colors: [RGB] = []
        func dot(_ p: Vec3, _ c: RGB) {
            guard let m = try? FreePart(elements: [FreeElement(shape: .dome, width: size * 2, height: size, x: p.x, y: p.y, z: p.z - size / 3)]).build() else { return }
            mesh.append(m)
            colors += Array(repeating: c, count: m.triangles.count)
        }
        if let anchor { dot(anchor.point, RGB(1, 0.35, 0)) }
        for p in measurePoints { dot(p, RGB(0.1, 0.45, 0.95)) }
        return (mesh, colors)
    }

    private var previewMesh: Mesh {
        var m = shownStart
        m.append(added)
        return m
    }

    var body: some View {
        VStack(spacing: 0) {
            if previewMesh.isEmpty {
                startScreen
            } else {
                ZStack(alignment: .top) {
                    MeshPreview(mesh: previewMesh.appending(markers.mesh), autoRotate: start == nil && part?.elements.count ?? 0 < 2 && !measuring && anchor == nil,
                                triangleColors: previewColors.map { $0 + markers.colors }) { p, n in touched(p, n) }
                    VStack(spacing: 6) {
                        if let part {
                            Text(part.name)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .glassEffect(.regular, in: .capsule)
                        }
                        if let s = startingPiece {
                            Text("Départ : \(s.name), \(Measure.mm(s.size.x, decimals: 0)) × \(Measure.mm(s.size.y, decimals: 0)) × \(Measure.mm(s.size.z, decimals: 0))")
                                .font(.caption)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .glassEffect(.regular, in: .capsule)
                        }
                    }
                    .padding(.top, 8)
                }
                partBar
            }

            if let e = error ?? buildError {
                Label(e, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(Theme.warning)
                    .padding(.horizontal, 20).padding(.top, 6)
            } else if let note {
                Label(note, systemImage: "checkmark.circle")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 20).padding(.top, 6)
            }
            if let question {
                VStack(alignment: .leading, spacing: 8) {
                    Label(question.text, systemImage: "questionmark.bubble").font(.subheadline.weight(.semibold))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(question.choices, id: \.self) { choice in
                                Button(choice.label) { answer(choice) }
                                    .buttonStyle(.glassProminent)
                                    .tint(Theme.accent)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8)
            }
            if !request.trimmingCharacters(in: .whitespaces).isEmpty && !isThinking {
                Button("Demander à l'IA en ligne", systemImage: "network") {
                    if let term = SafetyRules.blockedTerm(in: request) { error = SafetyRules.refusal(for: term) } else { showOnline = true }
                }
                .font(.subheadline)
                .padding(.top, 6)
            }
            promptBar
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(project == nil ? "Créer" : "Retravailler")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarItems }
        .onAppear(perform: load)
        .sheet(isPresented: $showOnline) {
            OnlineAISheet(kind: "creer", instructions: FreeAssistant.instructions,
                          prompt: FreeAssistant.prompt(request: request, part: part, start: startingPiece)) { answer in
                let next = try FreePartCodec.part(fromJSON: answer, original: part)
                _ = try next.build()
                apply(next, note: "Pièce mise à jour par l'IA en ligne.")
                request = ""
            }
        }
        .sheet(isPresented: $showEditor) {
            if let part {
                FreePartEditor(part: part) { edited in apply(edited, note: "Cotes modifiées à la main.") }
            }
        }
        .sheet(isPresented: $showProjects) {
            StartProjectPicker { pick in useStart(pick) }
        }
        .sheet(isPresented: $showExport) {
            ExportPanel(mesh: finalMesh, name: part?.name ?? start?.name ?? "Pièce")
                .presentationDetents([.medium, .large])
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: ImportModelView.types) { res in
            importFile(res)
        }
        .sensoryFeedback(.success, trigger: part)
        .onChange(of: includeStart) { rebuild(); saved = false; autosave() }
        .sheet(isPresented: $showCut) { cutSheet }
        .alert("Garder ce morceau", isPresented: $showKeep) {
            TextField("Nom", text: $keepName)
            Button("Garder") { keep() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Il sera dans « Morceaux prêts », pour le reprendre sur une autre pièce.")
        }
        .onChange(of: measuring) { measurePoints = [] }
    }

    // MARK: Écran de départ

    private var startScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Crée ce que tu veux").font(.title2.bold())
                Text("Dis ce que tu veux en une phrase, avec tes cotes. Ou pars d'une pièce que tu as scannée, et dis ce qu'il faut lui ajouter.")
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    GlassButton("Pièce scannée ou projet", systemImage: "cube.transparent") { showProjects = true }
                    GlassButton("Fichier 3D", systemImage: "folder") { showImporter = true }
                }
                Button("Scanner une pièce maintenant", systemImage: "camera.viewfinder") { path.append(Route.capture(.copy)) }
                    .font(.subheadline)
                Text("Idées").font(.headline).padding(.top, 6)
                ForEach(ideas, id: \.self) { idea in
                    Button {
                        request = idea
                        Task { await send() }
                    } label: {
                        Text(idea).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.glass)
                }
                Text("Points de départ").font(.headline).padding(.top, 6)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(FreePart.starters.indices, id: \.self) { i in
                        Button {
                            apply(FreePart.starters[i].1, note: "Modifie-le en phrase ou à la main.")
                        } label: {
                            Text(FreePart.starters[i].0).font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glass)
                    }
                }
                Label(PartAssistant.isOnDeviceModelAvailable
                      ? "Compris par Apple Intelligence, sur ton iPhone, hors ligne. L'IA en ligne reste possible, avec ton accord."
                      : "Apple Intelligence indisponible : lecture simple de la demande. L'IA en ligne reste possible, avec ton accord.",
                      systemImage: "lock.shield")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            }
            .padding(20)
        }
    }

    // MARK: Barre de la pièce

    private var partBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if part != nil {
                    Button("Cotes", systemImage: "slider.horizontal.3") { showEditor = true }
                }
                Menu {
                    let mine = PieceLibrary.all
                    if !mine.isEmpty {
                        Section("Mes morceaux") {
                            ForEach(mine) { piece in
                                Button(piece.name) { addPiece(piece.name, piece.part.elements) }
                            }
                        }
                    }
                    Section("Prêts, avec leurs jeux") {
                        ForEach(FreePart.readyPieces, id: \.name) { piece in
                            Button(piece.name) { addPiece(piece.name, piece.elements) }
                        }
                    }
                } label: {
                    Label("Morceaux prêts", systemImage: "puzzlepiece.extension")
                }
                Toggle(isOn: $measuring) { Label("Mesurer", systemImage: "ruler") }
                    .toggleStyle(.button)
                if anchor != nil {
                    Button("Oublier le point", systemImage: "mappin.slash") { anchor = nil; note = nil }
                }
                if !history.isEmpty {
                    Button("Annuler", systemImage: "arrow.uturn.backward") { undo() }
                }
                if part != nil {
                    Menu {
                        Button("Garder ce morceau", systemImage: "bookmark") { keepName = part?.name ?? ""; showKeep = true }
                        Button("Faire une variante", systemImage: "square.on.square") { makeVariant() }
                    } label: {
                        Label("Garder", systemImage: "bookmark")
                    }
                }
                if start != nil {
                    Menu {
                        if startClosed {
                            Button("Couper à une hauteur…", systemImage: "scissors") {
                                cutHeight = ((startMesh.bounds?.max.z ?? 20) / 2).rounded()
                                showCut = true
                            }
                            Button("Percer à l'endroit touché", systemImage: "circle.dotted") {
                                if anchor == nil { note = "Touche d'abord l'endroit à percer sur la pièce." }
                                request = "perce ici en "
                                focused = true
                            }
                            Button("Épaissir de 0,5 mm", systemImage: "arrow.up.left.and.arrow.down.right") { applyScanEdit(.thicken(0.5)) }
                            Button("Bloc de calage à sa forme", systemImage: "tray") { applyScanEdit(.cradle(clearance: 0.3)) }
                        } else {
                            Text("Pièce non fermée (relevé de bord) : on ne peut pas la couper ni la percer.")
                        }
                    } label: {
                        Label("Modifier le scan", systemImage: "wand.and.rays")
                    }
                    if scanUndo != nil {
                        Button("Annuler la retouche du scan", systemImage: "arrow.uturn.backward.circle") { undoScan() }
                    }
                }
                if start != nil {
                    Toggle(isOn: $includeStart) { Label("Garder la pièce de départ", systemImage: "cube") }
                        .toggleStyle(.button)
                    Button("Retirer le départ", systemImage: "xmark") { setStart(nil); saved = false }
                } else {
                    Button("Partir d'un scan", systemImage: "cube.transparent") { showProjects = true }
                }
                if let contour = start?.contour {
                    Button("Utiliser son contour", systemImage: "scribble") { addContour(contour) }
                }
            }
            .buttonStyle(.glass)
            .font(.subheadline)
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
    }

    private var promptBar: some View {
        HStack(spacing: 10) {
            TextField(part == nil ? "Décris la pièce, avec ses cotes" : "Dis ce qu'il faut changer ou ajouter",
                      text: $request, axis: .vertical)
                .lineLimit(1...4)
                .focused($focused)
                .padding(14)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
                .submitLabel(.send)
            Button {
                Task { await send() }
            } label: {
                Image(systemName: isThinking ? "hourglass" : "arrow.up")
                    .font(.headline)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.accent)
            .disabled(request.trimmingCharacters(in: .whitespaces).isEmpty || isThinking)
        }
        .padding(16)
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        if !finalMesh.isEmpty, buildError == nil {
            if saved {
                ToolbarItem(placement: .topBarTrailing) {
                    Image(systemName: "checkmark.circle").foregroundStyle(.secondary)
                        .accessibilityLabel("Enregistré dans Mes projets")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Exporter", systemImage: "square.and.arrow.up") { showExport = true }
            }
        }
    }

    // MARK: Actions

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        if let project {
            savedProject = project
            part = project.freePart
            if part == nil {
                setStart(FreeStart(name: project.name, mesh: project.mesh, contour: project.contour))
            } else if let saved = project.startMesh {
                // La pièce de départ revient avec la pièce créée dessus.
                setStart(FreeStart(name: project.startName ?? project.name, mesh: saved, contour: project.contour))
            }
            rebuild()
            saved = true
        } else if let initialPart {
            part = initialPart
            note = initialNote
            rebuild()
        } else if let initialStart {
            setStart(initialStart)
        } else if let pending = FreeStart.pending {
            FreeStart.pending = nil
            setStart(pending)
        }
    }

    private func send() async {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        focused = false
        error = nil
        // Pièces de sécurité refusées avant toute IA (F-49).
        if let term = SafetyRules.blockedTerm(in: text) {
            error = SafetyRules.refusal(for: term)
            return
        }
        // Retouche de la pièce scannée elle-même (F-62) : couper, épaissir, percer ici, calage.
        if start != nil, let edit = ScanEditRules.read(text) {
            var isDrill = false
            if case .drill = edit { isDrill = true }
            if !isDrill || anchor != nil || part == nil {
                applyScanEdit(edit)
                request = ""
                return
            }
        }
        // Une cote importante manque : on demande au lieu de deviner (F-61).
        if let q = FreeAssistant.question(for: text) {
            withAnimation(Theme.spring) { question = q }
            return
        }
        question = nil
        isThinking = true
        defer { isThinking = false }
        do {
            let assistant = FreeAssistant()
            if let part {
                var next = try await assistant.modify(part, with: text, start: startingPiece)
                // Les formes ajoutées se posent à l'endroit touché.
                if let anchor, next.elements.count > part.elements.count {
                    let added = Array(next.elements[part.elements.count...])
                    next.elements.replaceSubrange(part.elements.count..., with: FreePart.placed(added, at: anchor.point, normal: anchor.normal))
                    self.anchor = nil
                }
                apply(next, note: FreeAssistant.understanding(of: next))
            } else {
                var next = try await assistant.create(text, start: startingPiece)
                // À l'endroit touché ; sinon, sur une pièce de départ, sur son dessus.
                if let anchor {
                    next.elements = FreePart.placed(next.elements, at: anchor.point, normal: anchor.normal)
                    self.anchor = nil
                } else if let s = startingPiece, includeStart {
                    for i in next.elements.indices { next.elements[i].z += s.size.z - 0.05 }
                }
                apply(next, note: FreeAssistant.understanding(of: next) + " Retouche-la en phrase ou avec « Cotes ».")
            }
            request = ""
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Toucher la pièce : choisir l'endroit du prochain ajout, ou mesurer.
    private func touched(_ p: Vec3, _ n: Vec3) {
        if measuring {
            if measurePoints.count >= 2 { measurePoints = [] }
            measurePoints.append(p)
            if measurePoints.count == 2 {
                note = "Distance : \(Measure.mm(measurePoints[0].distance(to: measurePoints[1]), decimals: 1)). Sur un scan, vérifie au pied à coulisse."
            } else {
                note = "Touche le second point."
            }
            return
        }
        withAnimation(Theme.spring) { anchor = (p, n) }
        let side = abs(n.z) < 0.6 ? " sur le côté" : (n.z < 0 ? " dessous" : " dessus")
        note = "Point choisi\(side). Dis ce qu'il faut mettre ici, par exemple « un cylindre de 10 mm, 15 de long »."
        focused = true
    }

    /// La réponse touchée complète la phrase, puis on construit.
    private func answer(_ choice: FreeQuestion.Choice) {
        request = request.trimmingCharacters(in: .whitespacesAndNewlines) + ", " + choice.answer
        question = nil
        Task { await send() }
    }

    // MARK: Retoucher la pièce scannée (F-62)

    private func applyScanEdit(_ edit: ScanEdit) {
        guard let current = start else { return }
        guard startClosed else { error = MeshEditError.notClosed.localizedDescription; return }
        let h = startMesh.bounds.map { $0.max.z - $0.min.z } ?? 0
        do {
            var next: Mesh
            switch edit {
            case let .cut(v, fromTop, keepBelow):
                next = try MeshEdit.cut(startMesh, at: fromTop ? h - v : v, keepBelow: keepBelow)
            case let .cutMiddle(keepBelow):
                next = try MeshEdit.cut(startMesh, at: h / 2, keepBelow: keepBelow)
            case let .thicken(d):
                next = try MeshEdit.thicken(startMesh, by: d)
            case let .cradle(c):
                next = try MeshEdit.cradle(for: startMesh, clearance: c)
            case let .drill(d, depth):
                drill(diameter: d, depth: depth)
                return
            }
            if let b = next.bounds { next = next.translated(by: Vec3(0, 0, -b.min.z)) }
            scanUndo = startMesh
            withAnimation(Theme.spring) {
                startMesh = next
                if case .cradle = edit { start?.name = "Calage de \(current.name)" }
                rebuild()
                note = ScanEditRules.describe(edit)
                error = nil
                saved = false
            }
            autosave()
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Perçage à l'endroit touché : une forme « creuse » qui traverse la pièce (ou sur la profondeur dite).
    private func drill(diameter d: Double, depth: Double?) {
        guard let anchor else { note = "Touche d'abord l'endroit à percer sur la pièce."; return }
        let p = anchor.point, n = anchor.normal
        let size = startMesh.size
        let depth = depth ?? (max(size.x, size.y, size.z) + 2)
        var e = FreeElement(shape: .cylinder, width: d, height: depth + 0.5, cut: true)
        if abs(n.z) >= 0.6 {
            e.x = p.x; e.y = p.y
            e.z = n.z > 0 ? p.z - depth : p.z - 0.5
        } else {
            let hz = Vec2(n.x, n.y).normalized
            e.lying = true
            e.rotation = atan2(hz.y, hz.x) * 180 / .pi
            e.x = p.x - hz.x * (depth / 2 - 0.25)
            e.y = p.y - hz.y * (depth / 2 - 0.25)
            e.z = p.z - d / 2
        }
        var next = part ?? FreePart(name: start?.name ?? "Pièce", elements: [])
        next.elements.append(e)
        self.anchor = nil
        apply(next, note: ScanEditRules.describe(.drill(diameter: d, depth: depth)) + " Le trou est dans « Cotes », creux.")
    }

    private func undoScan() {
        guard let previous = scanUndo else { return }
        withAnimation(Theme.spring) {
            startMesh = previous
            scanUndo = nil
            rebuild()
            note = "Retouche du scan annulée."
            saved = false
        }
        autosave()
    }

    private var cutSheet: some View {
        let h = startMesh.bounds.map { $0.max.z - $0.min.z } ?? 20
        return NavigationStack {
            Form {
                Section {
                    Slider(value: $cutHeight, in: 0.5...max(1, h - 0.5), step: 0.5)
                    Text("À \(Measure.mm(cutHeight, decimals: 1)) du bas, sur \(Measure.mm(h, decimals: 1)) de haut")
                        .font(.callout.monospacedDigit())
                    Picker("Garder", selection: $cutKeepBelow) {
                        Text("Le bas").tag(true)
                        Text("Le haut").tag(false)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("La coupe est refermée : la pièce reste imprimable.")
                }
            }
            .navigationTitle("Couper la pièce")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Couper") {
                        showCut = false
                        applyScanEdit(.cut(height: cutHeight, fromTop: false, keepBelow: cutKeepBelow))
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showCut = false } }
            }
        }
        .presentationDetents([.height(300)])
    }

    // MARK: Mes morceaux (F-65)

    private func keep() {
        guard let part else { return }
        PieceLibrary.save(keepName, part)
        note = "Gardé dans « Morceaux prêts » : « \(keepName.isEmpty ? part.name : keepName) »."
    }

    /// La suite des retouches part dans un nouveau projet ; l'original ne bouge plus.
    private func makeVariant() {
        savedProject = nil
        versioned = false
        saved = false
        autosave()
        note = "Variante créée : l'original reste tel quel dans tes projets."
    }

    /// Morceau prêt (F-64) : à l'endroit touché, sinon sur le dessus de la pièce ; seul s'il n'y a rien encore.
    private func addPiece(_ name: String, _ elements: [FreeElement]) {
        let fresh = elements.map { var e = $0; e.id = UUID(); return e }
        guard let part else {
            apply(FreePart(name: name, elements: fresh), note: "\(name) prêt, avec ses jeux. Dis ce qu'il faut changer.")
            return
        }
        var next = part
        if let anchor {
            next.elements += FreePart.placed(fresh, at: anchor.point, normal: anchor.normal)
            self.anchor = nil
        } else {
            let top = part.elements.map { $0.z + ($0.lying ? $0.width : $0.height) }.max() ?? 0
            next.elements += fresh.map { var e = $0; e.z += top - 0.05; return e }
        }
        apply(next, note: "\(name) ajouté. Touche la pièce avant pour choisir l'endroit.")
    }

    private func apply(_ next: FreePart, note: String) {
        if let part, part != next { history.append(part) }
        withAnimation(Theme.spring) {
            part = next
            rebuild()
            self.note = note
            error = nil
            saved = false
        }
        autosave()
    }

    private func undo() {
        guard let last = history.popLast() else { return }
        withAnimation(Theme.spring) { part = last; rebuild(); note = "Retour à la version d'avant."; saved = false }
        autosave()
    }

    private func useStart(_ s: FreeStart) {
        withAnimation(Theme.spring) { setStart(s); includeStart = true; saved = false }
        note = s.contour == nil ? "Dis ce qu'il faut ajouter à cette pièce." : "Tu peux aussi « Utiliser son contour » comme forme."
    }

    private func addContour(_ c: Contour) {
        let b = c.bounds
        let size = b.max - b.min
        let element = FreeElement(shape: .profile, width: size.x, length: size.y, height: 3, profile: c)
        var next = part ?? FreePart(name: "Pièce sur contour")
        next.elements.append(element)
        apply(next, note: "Le contour relevé est devenu une plaque de 3 mm : change-la en phrase ou avec « Cotes ».")
    }

    private func importFile(_ res: Result<URL, Error>) {
        do {
            let url = try res.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            var mesh = try ModelImport.load(url)
            // Scans USD/PLY : y vers le haut → z vers le haut.
            if !["stl", "obj"].contains(url.pathExtension.lowercased()) { mesh = mesh.mapped { Vec3($0.x, -$0.z, $0.y) } }
            useStart(FreeStart(name: url.deletingPathExtension().lastPathComponent, mesh: mesh))
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Enregistre tout seul dans Mes projets à chaque changement : rien ne se perd.
    private func autosave() {
        // Un scan seulement retouché (coupé, épaissi) s'enregistre aussi.
        guard let part = part ?? start.map({ FreePart(name: $0.name, elements: []) }),
              buildError == nil, !finalMesh.isEmpty else { return }
        let summary = [startingPiece.map { "Sur « \($0.name) »" }, part.summary].compactMap { $0 }.joined(separator: " : ")
        if let p = savedProject {
            if project != nil && !versioned {
                p.addVersion(reason: "Retouche : \(part.name)", settings: nil, feedback: nil, mesh: finalMesh)
                versioned = true
            } else {
                p.replaceCurrentMesh(finalMesh)
            }
            p.freePart = part.elements.isEmpty ? nil : part
            p.setStart(includeStart && start != nil ? startMesh : nil, name: start?.name)
            p.summary = summary
        } else {
            let p = Project(name: part.name, mode: .create, summary: summary, mesh: finalMesh)
            p.freePart = part.elements.isEmpty ? nil : part
            p.setStart(includeStart && start != nil ? startMesh : nil, name: start?.name)
            context.insert(p)
            savedProject = p
        }
        saved = true
    }
}

// MARK: - Choisir la pièce de départ

/// Les projets enregistrés (scans de Copier et Miroir, bouchons, pièces) peuvent servir de départ.
struct StartProjectPicker: View {
    let onPick: (FreeStart) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Project.createdAt, order: .reverse) private var projects: [Project]

    var body: some View {
        NavigationStack {
            List {
                if projects.filter({ $0.mode != .house }).isEmpty {
                    ContentUnavailableView("Aucune pièce enregistrée",
                                           systemImage: "cube.transparent",
                                           description: Text("Scanne une pièce dans Copier ou un trou dans Combler, enregistre-la, puis reviens ici."))
                }
                ForEach(projects.filter { $0.mode != .house }) { p in
                    Button {
                        onPick(FreeStart(name: p.name, mesh: p.mesh, contour: p.contour))
                        dismiss()
                    } label: {
                        Label {
                            VStack(alignment: .leading) {
                                Text(p.name)
                                Text(p.contour != nil ? "\(p.mode.title) · contour relevé" : p.mode.title)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: p.mode.systemImage).foregroundStyle(Theme.accent)
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .navigationTitle("Pièce de départ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }
}

// MARK: - Modifier les cotes à la main

struct FreePartEditor: View {
    @State var part: FreePart
    let onDone: (FreePart) -> Void
    @Environment(\.dismiss) private var dismiss

    private var error: String? {
        do { _ = try part.build(); return nil } catch { return error.localizedDescription }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nom") { TextField("Nom de la pièce", text: $part.name) }
                ForEach($part.elements) { $e in
                    Section {
                        Picker("Forme", selection: $e.shape) {
                            ForEach(FreeShape.allCases.filter { $0 != .profile || e.profile != nil }) { Text($0.displayName).tag($0) }
                        }
                        MMField(label: widthLabel(e.shape), value: $e.width)
                        if [.box, .profile].contains(e.shape) { MMField(label: "Longueur", value: $e.length) }
                        if e.shape == .cone { MMField(label: "Diamètre du haut", value: $e.length) }
                        MMField(label: e.shape == .threadedRod ? "Longueur" : "Hauteur", value: $e.height)
                        Toggle("Cotes tenues (s'emboîte sur l'objet)", isOn: Binding(get: { e.isLocked }, set: { e.locked = $0 ? true : nil }))
                        if e.shape == .profile {
                            Text("Cotes relevées sur le scan : vérifie-les au pied à coulisse.").font(.footnote).foregroundStyle(.secondary)
                        }
                        Toggle("Creuse au lieu d'ajouter", isOn: Binding(get: { e.isCut }, set: { e.cut = $0 ? true : nil; if $0 { e.wall = nil } }))
                        if e.isCut && e.shape == .cylinder {
                            Toggle("Filet à l'intérieur (se visse)", isOn: Binding(get: { e.pitch > 0 },
                                                                                  set: { e.pitch = $0 ? (FreePart.isoPitch(for: e.width) ?? 1.5) : 0 }))
                            if e.pitch > 0 { MMField(label: "Pas du filet", value: $e.pitch) }
                        }
                        if !e.isCut && [.cylinder, .box, .hexagon, .profile].contains(e.shape) && !e.lying {
                            Toggle("Évidée, ouverte en haut", isOn: Binding(get: { e.wall != nil }, set: { e.wall = $0 ? 2 : nil }))
                            if e.wall != nil {
                                MMField(label: "Paroi", value: Binding(get: { e.wall ?? 2 }, set: { e.wall = $0 }))
                            }
                        }
                        if e.shape == .box { MMField(label: "Rayon des angles", value: $e.cornerRadius) }
                        if !e.isCut && [.cylinder, .box, .hexagon, .profile].contains(e.shape) && !e.lying {
                            Toggle("Arêtes du haut arrondies", isOn: Binding(get: { (e.fillet ?? 0) > 0 }, set: { e.fillet = $0 ? 2 : nil }))
                            if (e.fillet ?? 0) > 0 {
                                MMField(label: "Rayon de l'arrondi", value: Binding(get: { e.fillet ?? 2 }, set: { e.fillet = $0 }))
                            }
                        }
                        if e.shape == .threadedRod { MMField(label: "Pas du filet", value: $e.pitch) }
                        DisclosureGroup("Position") {
                            MMField(label: "x", value: $e.x)
                            MMField(label: "y", value: $e.y)
                            MMField(label: "Hauteur de départ (z)", value: $e.z)
                            MMField(label: "Rotation (°)", value: $e.rotation, unit: "°")
                            Toggle("Couchée", isOn: $e.lying)
                        }
                        if e.shape.acceptsHoles {
                            ForEach($e.holes) { $h in
                                DisclosureGroup(holeTitle(h)) {
                                    MMField(label: "Diamètre", value: $h.diameter)
                                    MMField(label: "x", value: $h.x)
                                    MMField(label: "y", value: $h.y)
                                    Toggle("Débouchant", isOn: Binding(get: { h.depth == nil }, set: { h.depth = $0 ? nil : e.height / 2 }))
                                    if h.depth != nil {
                                        MMField(label: "Profondeur", value: Binding(get: { h.depth ?? 0 }, set: { h.depth = $0 }))
                                    }
                                    Toggle("Taraudé (pas de vis)", isOn: Binding(get: { h.isThreaded },
                                                                                 set: { h.threadPitch = $0 ? (FreePart.isoPitch(for: h.diameter) ?? 1) : nil }))
                                    if h.isThreaded {
                                        MMField(label: "Pas", value: Binding(get: { h.threadPitch ?? 1 }, set: { h.threadPitch = $0 }))
                                    }
                                    Button("Retirer ce trou", role: .destructive) { e.holes.removeAll { $0.id == h.id } }
                                }
                            }
                            Button("Ajouter un trou", systemImage: "circle.dashed") {
                                e.holes.append(FreeHole(diameter: min(4, e.width / 3)))
                            }
                        }
                        Button("Retirer cette forme", systemImage: "trash", role: .destructive) {
                            part.elements.removeAll { $0.id == e.id }
                        }
                    } header: {
                        Text(e.summary).textCase(nil)
                    }
                }
                Section {
                    Menu {
                        ForEach(FreeShape.allCases.filter { $0 != .profile }) { s in
                            Button(s.displayName) { addShape(s) }
                        }
                    } label: {
                        Label("Ajouter une forme", systemImage: "plus")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(Theme.warning)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.regularMaterial)
                }
            }
            .navigationTitle("Cotes de la pièce")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Appliquer") { onDone(part); dismiss() }.disabled(error != nil)
                }
            }
        }
    }

    private func widthLabel(_ s: FreeShape) -> String {
        switch s {
        case .box, .profile: "Largeur"
        case .hexagon: "Cote sur plats"
        case .cone: "Diamètre du bas"
        default: "Diamètre"
        }
    }

    private func holeTitle(_ h: FreeHole) -> String {
        h.isThreaded ? "Trou taraudé \(FreePart.threadName(diameter: h.diameter, pitch: h.threadPitch ?? 0))" : "Trou Ø \(FreePart.fmt(h.diameter))"
    }

    /// Nouvelle forme posée sur le dessus de la pièce.
    private func addShape(_ s: FreeShape) {
        let top = part.elements.map { $0.z + ($0.lying ? $0.width : $0.height) }.max() ?? 0
        var e = FreeElement(shape: s, width: 20, length: s == .cone ? 10 : 20, height: s == .dome ? 5 : 10, z: max(0, top - 0.05))
        if s == .threadedRod { e.width = 8; e.pitch = 1.25 }
        part.elements.append(e)
    }
}

/// Champ de cote en millimètres, au clavier numérique.
struct MMField: View {
    let label: String
    @Binding var value: Double
    var unit = "mm"

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField(label, value: $value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
            Text(unit).foregroundStyle(.secondary)
        }
    }
}
