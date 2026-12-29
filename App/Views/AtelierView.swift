import AIKit
import DesignSystem
import GeometryKit
import ScanKit
import SwiftData
import SwiftUI

/// Atelier : la pièce en 3D, les curseurs qui la modifient en direct, les cotes de contrôle.
struct AtelierView: View {
    let source: AtelierSource
    @Binding var path: NavigationPath

    @Environment(\.modelContext) private var context
    @State private var settings = PlugSettings()
    @State private var contour: Contour
    @State private var mesh = Mesh()
    @State private var error: String?
    @State private var aiSummary: String?
    @State private var isThinking = false
    @State private var showExport = false
    @State private var correctedWidth: Double?
    @State private var showCorrection = false
    @State private var saved = false
    @State private var showAR = false
    /// Vrai si au moins une cote vient du pied à coulisse (saisie manuelle ou correction).
    @State private var measured: Bool
    @State private var showPlan = false
    @State private var showLifeSize = false
    /// Variante : normale, dépannage rapide ou fusible (F-21, F-22).
    @State private var variant: PartVariant = .standard
    @State private var showOnline = false
    /// Consigne en phrase (F-67 : Réparer est devenu la barre de phrase du bouchon).
    @State private var instruction: String
    @State private var draft = ""
    @FocusState private var phraseFocused: Bool

    init(source: AtelierSource, path: Binding<NavigationPath>) {
        self.source = source
        self._path = path
        self._contour = State(initialValue: source.contour)
        self._measured = State(initialValue: source.planarityError == nil)
        self._instruction = State(initialValue: source.instruction)
        // Jeu de départ : celui appris dans Mon atelier pour la matière choisie (F-16).
        var start = source.initialSettings
        if start == PlugSettings() {
            let w = Workshop.current
            start.clearance = w.startingClearance(for: w.material)
        }
        self._settings = State(initialValue: start)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                MeshPreview(mesh: mesh)
                    .background(Theme.background)
                measures
                    .padding(.top, 8)
            }
            .frame(maxHeight: .infinity)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        TextField("Dis ce que tu veux : « plus profond de 3 mm », « sans lèvre »…", text: $draft, axis: .vertical)
                            .lineLimit(1...3)
                            .focused($phraseFocused)
                            .padding(12)
                            .glassEffect(.regular, in: .rect(cornerRadius: 16))
                        Button {
                            let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { return }
                            instruction = text
                            draft = ""
                            phraseFocused = false
                            Task { await readInstruction() }
                        } label: {
                            Image(systemName: "arrow.up").font(.headline).frame(width: 28, height: 28)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.accent)
                        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || isThinking)
                    }
                    if isThinking {
                        Label("L'assistant lit ta consigne…", systemImage: "sparkles")
                            .foregroundStyle(Theme.accent)
                    } else if let s = aiSummary {
                        Label(s, systemImage: "sparkles").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if !isThinking && !instruction.trimmingCharacters(in: .whitespaces).isEmpty
                        && SafetyRules.blockedTerm(in: instruction) == nil {
                        Button("Demander à l'IA en ligne", systemImage: "network") { showOnline = true }
                            .font(.subheadline)
                    }
                    Button("Créer librement à partir de ce trou", systemImage: "wand.and.stars") {
                        // Création libre (F-55) : le contour relevé devient une forme modifiable.
                        FreeStart.pending = FreeStart(name: defaultName, mesh: PlugBuilder.printable(mesh), contour: contour)
                        path.append(Route.create)
                    }
                    .font(.subheadline)
                    Picker("Variante", selection: $variant) {
                        ForEach(PartVariant.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(variant.explanation).font(.footnote).foregroundStyle(.secondary)
                    MillimeterSlider("Jeu (de chaque côté)", value: $settings.clearance, in: 0...1, step: 0.05)
                    MillimeterSlider("Profondeur", value: $settings.depth, in: 1...40, step: 0.5)
                    MillimeterSlider("Lèvre (0 = affleurant)", value: $settings.lipWidth, in: 0...8, step: 0.5)
                    if settings.lipWidth > 0 {
                        MillimeterSlider("Épaisseur de lèvre", value: $settings.lipThickness, in: 0.6...5, step: 0.2)
                    }
                    MillimeterSlider("Chanfrein d'entrée", value: $settings.chamfer, in: 0...2, step: 0.1)
                    Toggle("Creux, ouvert dessous (plus souple, moins de matière)", isOn: Binding(
                        get: { settings.wallThickness > 0 },
                        set: { settings.wallThickness = $0 ? 1.2 : 0 }
                    ))
                    .tint(Theme.accent)
                    if settings.wallThickness > 0 {
                        MillimeterSlider("Épaisseur de paroi", value: $settings.wallThickness, in: 0.8...3, step: 0.1)
                    }
                    Toggle("À clipser derrière la tôle", isOn: Binding(
                        get: { settings.snapFit },
                        set: { on in
                            settings.snapFit = on
                            if on && settings.wallThickness == 0 { settings.wallThickness = 1.2 }
                            if on { settings.depth = max(settings.depth, settings.panelThickness + 4) }
                        }
                    ))
                    .tint(Theme.accent)
                    if settings.snapFit {
                        MillimeterSlider("Épaisseur de la tôle", value: $settings.panelThickness, in: 0.5...4, step: 0.1)
                        MillimeterSlider("Bourrelet de retenue", value: $settings.beadHeight, in: 0.2...1, step: 0.05)
                        Text("Imprime en PETG ou PLA souple. Commence avec un bourrelet de 0,3 à 0,4 mm.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
            .frame(height: 330)
            .background(Theme.surface)
        }
        .navigationTitle("Bouchon")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Corriger une cote", systemImage: "ruler") { showCorrection = true }
            }
            if canPreviewInAR {
                ToolbarItem(placement: .bottomBar) {
                    Button("Voir dans le trou", systemImage: "arkit") { showAR = true }
                }
            }
            ToolbarItem(placement: .bottomBar) {
                Button(saved ? "Enregistré" : "Enregistrer", systemImage: saved ? "checkmark" : "tray.and.arrow.down") { save() }
                    .disabled(mesh.isEmpty || saved)
            }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Button("Exporter", systemImage: "square.and.arrow.up") { showExport = true }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
                    .disabled(mesh.isEmpty)
            }
        }
        .onChange(of: settings) { rebuild() }
        .onChange(of: variant) { _, v in
            if v == .fuse { settings = PartVariant.fuse.adapt(settings) } else { rebuild() }
        }
        .onChange(of: contour) { rebuild() }
        .task {
            rebuild()
            await readInstruction()
        }
        .fullScreenCover(isPresented: $showAR) { arPreview }
        .sheet(isPresented: $showOnline) {
            OnlineAISheet(kind: "reparer", instructions: OnlineAssistant.fitInstructions,
                          prompt: OnlineAssistant.fitPrompt(instruction: instruction, base: settings)) { answer in
                let fit = try OnlineAssistant.fit(fromJSON: answer, base: settings)
                withAnimation(Theme.spring) {
                    settings = fit.settings
                    aiSummary = fit.summary.isEmpty ? "Réglé par l'IA en ligne." : "IA en ligne : \(fit.summary)"
                }
            }
        }
        .sheet(isPresented: $showPlan) {
            MeasurementPlanView(contour: contour) { c in contour = c; measured = true }
        }
        .sheet(isPresented: $showLifeSize) { LifeSizeView(contour: contour.offset(by: -settings.clearance)) }
        .sheet(isPresented: $showExport) {
            ExportPanel(mesh: PlugBuilder.printable(mesh), name: defaultName, plugSnapFit: settings.snapFit, variant: variant,
                        recipe: Recipe.code(version: 1, clearance: settings.clearance))
                .presentationDetents([.medium, .large])
        }
        .alert("Corriger la largeur du trou", isPresented: $showCorrection) {
            TextField("Largeur mesurée (mm)", value: $correctedWidth, format: .number)
                .keyboardType(.decimalPad)
            Button("Appliquer") {
                if let w = correctedWidth, w > 1 { contour = contour.scaled(toWidth: w); measured = true }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Mesurée au scan : \(Measure.mm(contour.size.x)). Entre la cote relevée au pied à coulisse ; la forme est ajustée en proportion.")
        }
    }

    private var canPreviewInAR: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        source.plane != nil && ActiveScan.scanner?.arSession != nil && !mesh.isEmpty
        #endif
    }

    @ViewBuilder private var arPreview: some View {
        #if !targetEnvironment(simulator)
        if let session = ActiveScan.scanner?.arSession, let plane = source.plane {
            ZStack(alignment: .top) {
                ARPartPreview(session: session, part: mesh, plane: plane)
                    .ignoresSafeArea()
                VStack {
                    HintBanner("Vise le trou : la pièce orange doit en épouser le bord", systemImage: "viewfinder")
                    Spacer()
                    GlassEffectContainer {
                        HStack {
                            MeasureBadge("Jeu", value: settings.clearance)
                            Button("Fermer", systemImage: "xmark") { showAR = false }
                                .buttonStyle(.glassProminent)
                                .tint(Theme.accent)
                                .controlSize(.large)
                        }
                    }
                }
                .padding(16)
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: showAR)
        }
        #endif
    }

    private var defaultName: String {
        source.mode == .repair ? "Pièce de réparation" : "Bouchon \(Measure.mm(contour.size.x, decimals: 0))"
    }

    @ViewBuilder private var measures: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if abs(contour.size.x - contour.size.y) < 0.5 {
                    MeasureBadge("Ø trou", value: contour.equivalentDiameter, tolerance: source.planarityError)
                } else {
                    MeasureBadge("Trou", value: contour.size.x, tolerance: source.planarityError)
                    MeasureBadge("×", value: contour.size.y)
                }
            }
            HStack(spacing: 8) {
                ConfidenceBadge(confidence: confidence)
                if confidence == .formOnly {
                    Button("Mesure ici", systemImage: "ruler") { showPlan = true }
                        .buttonStyle(.glassProminent).tint(Theme.accent)
                }
                Button("Taille réelle", systemImage: "rectangle.dashed") { showLifeSize = true }
                    .buttonStyle(.glass)
            }
            if let e = error {
                Label(e, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.warning)
                    .padding(10)
                    .glassEffect(.regular, in: .rect(cornerRadius: 14))
            }
        }
    }

    private var confidence: ScanConfidence {
        if source.shapeOnly, !measured { return .formOnly }
        return ScanAssessment.confidence(size: min(contour.size.x, contour.size.y),
                                  planarityError: source.planarityError, measured: measured)
    }

    /// Lit la consigne en phrase et règle le bouchon (IA de l'iPhone, sinon règles).
    private func readInstruction() async {
        let text = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let term = SafetyRules.blockedTerm(in: text) {
            error = SafetyRules.refusal(for: term)
            return
        }
        isThinking = true
        let fit = await PartAssistant().fit(for: text, base: settings)
        withAnimation(Theme.spring) {
            settings = fit.settings
            aiSummary = fit.summary
            isThinking = false
        }
    }

    private func rebuild() {
        do {
            let m = try PlugBuilder.build(hole: contour, settings: settings, smoothing: source.planarityError == nil ? 0 : 2)
            mesh = m
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save() {
        let summary = "Trou \(Measure.mm(contour.size.x)) × \(Measure.mm(contour.size.y)), jeu \(Measure.mm(settings.clearance, decimals: 2))"
        context.insert(Project(name: defaultName, mode: source.mode, summary: summary, mesh: PlugBuilder.printable(mesh),
                               contour: contour, settings: settings, smoothing: source.planarityError == nil ? 0 : 2))
        withAnimation(Theme.spring) { saved = true }
    }
}
