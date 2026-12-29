import DesignSystem
import GeometryKit
import StoreKit
import SwiftData
import SwiftUI

/// Export : choix du format, contrôle d'imprimabilité, partage vers Fichiers, AirDrop ou le trancheur.
struct ExportPanel: View {
    let mesh: Mesh
    let name: String
    /// Version multicolore de la pièce (un filament par couleur), si elle existe.
    var multiColor: MultiColorPart? = nil
    /// Bouchon : `false` ou `true` (clipsé) pour joindre la fiche de réglages (F-20) ; `nil` sinon.
    var plugSnapFit: Bool? = nil
    var variant: PartVariant = .standard
    /// Code de recette à graver en relief sur le bout de la pièce (F-24), pour un bouchon.
    var recipe: String? = nil
    /// Avertissement propre à la pièce, montré avant l'export (poupée : petits morceaux).
    var warning: String? = nil
    @State private var engrave = false
    @AppStorage("usagePiece") private var use: PartUse = .home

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
    /// Contrôle qualité avant export (F-54) : rien ne part à l'impression sans lui.
    @State private var quality: QualityReport?

    private var choices: [Choice] {
        (multiColor != nil ? [.colored3MF, .coloredOBJ] : []) + ExportFormat.allCases.map { .plain($0) }
    }

    var body: some View {
        let report = PrintReport(quality?.mesh ?? mesh)
        NavigationStack {
            Form {
                qualitySection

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

                if let snap = plugSnapFit {
                    let sheet = variant.adapt(PrintSheet.plug(use: use, snapFit: snap))
                    Section {
                        Picker("Où sera la pièce ?", selection: $use) {
                            ForEach(PartUse.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        LabeledContent("Matière conseillée", value: sheet.material)
                        if use.discouraged.contains(Workshop.current.material.rawValue) {
                            Label("Ta matière habituelle (\(Workshop.current.material.rawValue)) ne tiendra pas ici : prends du \(sheet.material).",
                                  systemImage: "thermometer.sun.fill")
                                .foregroundStyle(Theme.warning)
                        }
                        Text(sheet.text).font(.footnote).foregroundStyle(.secondary)
                        ShareLink(item: sheet.text) { Label("Partager la fiche de réglages", systemImage: "doc.text") }
                    } header: {
                        Text("Matière et réglages")
                    }
                }

                if let code = recipe, canEngrave {
                    Section {
                        Toggle(isOn: $engrave) {
                            Label("Graver la recette « \(code) »", systemImage: "number")
                        }
                        .tint(Theme.accent)
                    } footer: {
                        Text("Un petit code en relief sur le dessus de la pièce : il dit la version et le jeu, pour refaire la pièce même sans l'app. À éviter si le trou est borgne.")
                    }
                }

                if let warning {
                    Section {
                        Label(warning, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }

                Section {
                    Label(SafetyRules.exportReminder, systemImage: "exclamationmark.shield")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Contrôle") {
                    LabeledContent("Dimensions", value: "\(Measure.mm(report.size.x)) × \(Measure.mm(report.size.y)) × \(Measure.mm(report.size.z))")
                    LabeledContent("Poids estimé (PLA plein)", value: Measure.grams(report.mass()))
                }

                Section {
                    if quality == nil {
                        ProgressView("Contrôle du modèle…")
                    } else if quality?.verdict.isPrintable == false {
                        Label("Export pour l'impression bloqué", systemImage: "nosign")
                            .foregroundStyle(Theme.warning)
                    } else if let url = fileURL {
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
        .task {
            let input = mesh
            quality = await Task.detached(priority: .userInitiated) { MeshQuality.check(input) }.value
            write()
        }
        .onChange(of: engrave) { if quality != nil { write() } }
        .task(id: choice) { if quality != nil { write() } }
    }

    /// Le code tient-il sur le bout de la pièce ?
    private var canEngrave: Bool {
        guard let code = recipe else { return false }
        let s = mesh.size
        return Recipe.width(of: code) < 0.7 * min(s.x, s.y) && s.z > 2
    }

    /// La pièce nettoyée, avec le code en relief si demandé. Le code est ajouté après le contrôle
    /// de qualité : ses plots, petits et séparés, seraient sinon retirés comme des débris.
    private func withRecipe(_ m: Mesh) -> Mesh {
        guard engrave, let code = recipe, canEngrave, let b = m.bounds else { return m }
        let top = b.max.z
        let center = Vec3((b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2, 0)
        return m.appending(Recipe.emboss(code, base: top).translated(by: center))
    }

    @ViewBuilder private var qualitySection: some View {
        if let q = quality {
            Section("Contrôle qualité") {
                switch q.verdict {
                case .ready:
                    Label("Prêt à imprimer", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Theme.success).font(.headline)
                case .repaired(let notes):
                    Label("Réparé automatiquement", systemImage: "wrench.and.screwdriver.fill")
                        .foregroundStyle(Theme.accent).font(.headline)
                    ForEach(notes, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.secondary) }
                case .notPrintable(let why):
                    Label("Pas imprimable", systemImage: "xmark.octagon.fill")
                        .foregroundStyle(Theme.warning).font(.headline)
                    Text(why).font(.subheadline)
                }
            }
        }
    }

    private var footer: String {
        switch choice {
        case .colored3MF: "Une couleur par filament. Bambu Studio, OrcaSlicer et PrusaSlicer proposent d'associer chaque couleur à un filament de l'AMS ou du MMU."
        case .coloredOBJ: "Archive ZIP (OBJ + MTL) : à décompresser puis glisser dans Bambu Studio, qui associe les couleurs aux filaments."
        default: "3MF garde l'unité (mm) : idéal pour Bambu Studio, PrusaSlicer, Cura. STL marche partout."
        }
    }

    private func write() {
        guard let q = quality, q.verdict.isPrintable else { fileURL = nil; return }
        let safe = name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        let base = safe.isEmpty ? "Forge" : safe
        let data: Data
        let ext: String
        switch choice {
        case .plain(let f):
            data = MeshExporter.data(for: withRecipe(q.mesh), format: f, name: base); ext = f.fileExtension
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

/// Détail d'un projet enregistré : la pièce, ses versions, et « Ça rentre ? » (F-38, F-17).
struct ProjectDetailView: View {
    let id: PersistentIdentifier
    @Environment(\.modelContext) private var context
    @State private var showExport = false
    @State private var showFit = false
    @State private var showRename = false
    @State private var newName = ""
    @State private var confirmDelete = false
    @State private var fitNote: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @AppStorage("dernierAvisDemande") private var lastReviewAsked: Double = 0

    var body: some View {
        if let project = context.model(for: id) as? Project {
            let mesh = project.mesh
            VStack(spacing: 0) {
                MeshPreview(mesh: mesh, autoRotate: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(project.mode.title, systemImage: project.mode.systemImage).foregroundStyle(Theme.accent)
                                Text(project.summary).foregroundStyle(.secondary)
                                if let s = project.plugSettings {
                                    Text("Jeu actuel : \(Measure.mm(s.clearance, decimals: 2)) de chaque côté").font(.subheadline)
                                }
                                Text("Version \(project.currentVersion.number) · \(project.currentVersion.date.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Carnet", systemImage: "car").font(.headline)
                                TextField("Véhicule, machine ou client (ex. Ma Clio)", text: Binding(
                                    get: { project.vehicle ?? "" },
                                    set: { project.vehicle = $0.isEmpty ? nil : $0 }))
                                    .textFieldStyle(.roundedBorder)
                                Text("Range ici les pièces fragiles encore intactes : le jour où l'une casse, tu la retrouves et tu imprimes.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        NavigationLink { MountingSheetView(project: project) } label: {
                            Label("Fiche de pose", systemImage: "list.bullet.clipboard")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .glassEffect(.regular, in: .rect(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                        if project.canAdjustFit {
                            PrimaryButton("Ça rentre ?", systemImage: "hand.point.up.left") { showFit = true }
                        } else if let free = project.freePart, free.fitAdjusted(looser: true) != nil {
                            // Pièce créée (F-56, F-66) : on règle seulement ce qui s'emboîte.
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Ça rentre ?").font(.headline)
                                HStack(spacing: 8) {
                                    Button("Forcé") { refit(project, free, looser: true) }
                                    Button("Pile") { pile(project) }
                                    Button("Flotte") { refit(project, free, looser: false) }
                                }
                                .buttonStyle(.glass)
                                Text(fitNote ?? "Seul ce qui s'emboîte change, de 0,2 mm. Une nouvelle version est créée.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            .padding(14)
                            .glassEffect(.regular, in: .rect(cornerRadius: 16))
                        }
                        if project.mode != .house {
                            // Création libre (F-55) : rouvrir la pièce pour la retoucher, ou partir d'elle.
                            NavigationLink {
                                CreateView(path: .constant(NavigationPath()), project: project.freePart != nil ? project : nil,
                                           initialStart: project.freePart == nil ? FreeStart(name: project.name, mesh: mesh, contour: project.contour) : nil)
                            } label: {
                                Label(project.freePart != nil ? "Retravailler la pièce" : "Créer à partir de cette pièce", systemImage: "wand.and.stars")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(14)
                                    .glassEffect(.regular, in: .rect(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                        }
                        if project.versions.count > 1 {
                            Text("Versions").font(.headline)
                            ForEach(project.versions.reversed()) { v in
                                HStack(alignment: .top) {
                                    Text("v\(v.number)").font(.headline.monospacedDigit()).foregroundStyle(Theme.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(v.reason).font(.subheadline)
                                        Text(v.date.formatted(date: .abbreviated, time: .shortened)).font(.footnote).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                    .padding(20)
                }
                .frame(maxHeight: 360)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(project.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Plus", systemImage: "ellipsis.circle") {
                        Button("Renommer", systemImage: "pencil") { newName = project.name; showRename = true }
                        Button("Supprimer", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Exporter", systemImage: "square.and.arrow.up") { showExport = true }
                }
            }
            .alert("Renommer le projet", isPresented: $showRename) {
                TextField("Nom", text: $newName)
                Button("Annuler", role: .cancel) {}
                Button("Renommer") {
                    let n = newName.trimmingCharacters(in: .whitespaces)
                    if !n.isEmpty { project.name = n }
                }
            }
            .confirmationDialog("Supprimer « \(project.name) » ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer le projet", role: .destructive) {
                    dismiss()
                    // Effacé une fois l'écran refermé, pour ne pas afficher un projet qui n'existe plus.
                    Task {
                        try? await Task.sleep(for: .milliseconds(500))
                        context.delete(project)
                    }
                }
            } message: {
                Text("La pièce et ses versions seront effacées de l'iPhone.")
            }
            .sheet(isPresented: $showExport) {
                ExportPanel(mesh: mesh, name: project.fileName,
                            recipe: project.plugSettings.map { Recipe.code(version: project.currentVersion.number, clearance: $0.clearance) })
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showFit) {
                FitFeedbackView(project: project).presentationDetents([.large])
            }
        } else {
            ContentUnavailableView("Projet introuvable", systemImage: "questionmark.folder")
        }
    }
}

/// Numéro de la version d'essai du plan de développement, affiché dans les réglages.
enum AppInfo {
    static let trialVersion = "v0.036.00"
}

/// Réglages : apparence et informations.
struct SettingsView: View {
    @AppStorage("apparence") private var appearance: Appearance = .light
    @AppStorage("modeGarage") private var garage = false
    @AppStorage(OnlineService.countersKey) private var counters = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Picker("Apparence", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.label).tag($0) }
                }
                Toggle(isOn: $garage) {
                    Label("Mode garage : gros textes et gros boutons", systemImage: "wrench.adjustable")
                }
                .tint(Theme.accent)
                NavigationLink {
                    WorkshopView()
                } label: {
                    Label("Mon atelier : imprimante, matière, plaque test", systemImage: "printer")
                }
                Section {
                    NavigationLink { AccountView() } label: {
                        Label("Mon compte (IA en ligne)", systemImage: "person.crop.circle")
                    }
                    Toggle(isOn: $counters) {
                        Label("Aider à améliorer Forge", systemImage: "chart.bar")
                    }
                    .tint(Theme.accent)
                } header: {
                    Text("En ligne")
                } footer: {
                    Text("Si tu l'actives, Forge envoie seulement « ce mode a donné : pile, forcé ou flotte », sans pièce, sans photo et sans compte.")
                }
                Section {
                    NavigationLink { BackupView() } label: {
                        Label("Sauvegarder ou restaurer mes projets", systemImage: "externaldrive")
                    }
                    NavigationLink { ScansSettingsView() } label: {
                        Label("Scans : place prise, essais gardés", systemImage: "camera.viewfinder")
                    }
                    NavigationLink { HelpView() } label: {
                        Label("Aide et signaler un problème", systemImage: "questionmark.circle")
                    }
                }
                PrivacySettings()
                Section("À savoir") {
                    Label("Toutes les cotes sont en millimètres.", systemImage: "ruler")
                    Label("Surfaces noires, brillantes ou chromées : un spray matifiant améliore beaucoup le scan.", systemImage: "sparkles")
                    Label("Pièces non structurelles uniquement : pas de pièce de sécurité.", systemImage: "exclamationmark.shield")
                }
                Section {
                    LabeledContent("Version d'essai", value: AppInfo.trialVersion)
                    LabeledContent("iPhone", value: DeviceSupport.isSupported ? "compatible (Pro, 15 ou plus récent)" : "non prévu pour Forge")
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


// MARK: - « Ça rentre ? » d'une pièce créée

extension ProjectDetailView {
    fileprivate func refit(_ project: Project, _ free: FreePart, looser: Bool) {
        guard let next = free.fitAdjusted(looser: looser) else { return }
        do {
            let mesh = try project.rebuiltFreeMesh(next)
            project.freePart = next
            project.addVersion(reason: looser ? "C'était forcé : emboîtement desserré de 0,2 mm" : "Ça flottait : emboîtement resserré de 0,2 mm",
                               settings: nil, feedback: looser ? .tooTight : .tooLoose, mesh: mesh)
            fitNote = "Version \(project.currentVersion.number) prête : réimprime-la et dis-moi."
        } catch {
            fitNote = error.localizedDescription
        }
    }

    fileprivate func pile(_ project: Project) {
        fitNote = "Parfait. Garde-la dans « Morceaux prêts » depuis Retravailler pour la reprendre ailleurs."
        OnlineService.shared.count(mode: project.mode.rawValue, result: FitFeedback.perfect.rawValue)
        let now = Date().timeIntervalSince1970
        guard now - lastReviewAsked > 60 * 24 * 3600 else { return }
        lastReviewAsked = now
        Task {
            try? await Task.sleep(for: .seconds(2))
            requestReview()
        }
    }
}
