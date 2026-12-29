import DesignSystem
import GeometryKit
import SwiftData
import SwiftUI

/// Accueil : les projets, et un grand bouton « Fabriquer ».
struct HomeView: View {
    @Query(sort: \Project.createdAt, order: .reverse) private var projects: [Project]
    @Environment(\.modelContext) private var context
    @State private var path = NavigationPath()
    @State private var showSettings = false
    @State private var search = ""
    @AppStorage("triParNom") private var sortByName = false
    @AppStorage("derniereSauvegarde") private var lastBackup: Double = 0

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 14)]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if projects.isEmpty {
                        emptyState
                    } else {
                        if needsBackupReminder {
                            Button { showSettings = true } label: {
                                Label("Pense à sauvegarder tes projets : l'app d'essai doit être réinstallée tous les 7 jours. Réglages › Sauvegarder.",
                                      systemImage: "externaldrive.badge.exclamationmark")
                                    .font(.subheadline).multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(14)
                                    .glassEffect(.regular.tint(Theme.accent.opacity(0.15)), in: .rect(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                        }
                        Text("Mes projets").font(.title3.bold())
                        if !vehicles.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    ForEach(vehicles, id: \.self) { v in
                                        Button(v, systemImage: "car") { search = v }.buttonStyle(.glass)
                                    }
                                }
                            }
                        }
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filtered) { project in
                                NavigationLink(value: project.mode == .house ? Route.house(project.persistentModelID) : Route.project(project.persistentModelID)) {
                                    ProjectCard(project: project)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Supprimer", systemImage: "trash", role: .destructive) {
                                        context.delete(project)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
                .padding(.bottom, 90)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Forge")
            .searchable(text: $search, prompt: "Chercher un projet ou un véhicule")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu("Trier", systemImage: "arrow.up.arrow.down") {
                        Picker("Trier", selection: $sortByName) {
                            Text("Plus récents").tag(false)
                            Text("Par nom").tag(true)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Réglages", systemImage: "gearshape") { showSettings = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton("Créer une pièce", systemImage: "plus") {
                    path.append(Route.modePicker)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            .navigationDestination(for: Route.self) { route in
                route.destination(path: $path)
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Crée ce que tu veux.")
                .font(.largeTitle.bold())
            Text("Scanne une pièce, dis ce qu'il faut, imprime-la aux bonnes cotes.")
                .foregroundStyle(.secondary)
        }
    }

    /// Recherche (F-40) : nom, description ou véhicule.
    private var filtered: [Project] {
        let q = search.trimmingCharacters(in: .whitespaces)
        let sorted = sortByName ? projects.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } : projects
        guard !q.isEmpty else { return sorted }
        return sorted.filter {
            $0.name.localizedStandardContains(q) || $0.summary.localizedStandardContains(q) || ($0.vehicle ?? "").localizedStandardContains(q)
        }
    }

    /// Carnets du véhicule (F-26) : un bouton par véhicule nommé.
    private var vehicles: [String] {
        Array(Set(projects.compactMap { $0.vehicle?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })).sorted()
    }

    /// Rappel de sauvegarde (F-39) : jamais faite, ou plus vieille que 5 jours.
    private var needsBackupReminder: Bool {
        Date().timeIntervalSince1970 - lastBackup > 5 * 86_400
    }

    /// Projet exemple (F-02) : un bouchon de 20 mm, pour essayer « Ça rentre ? » sans rien scanner.
    private func addSample() {
        let hole = Contour.circle(diameter: 20, segments: PlugBuilder.resolution)
        var settings = PlugSettings()
        settings.clearance = Workshop.current.startingClearance(for: Workshop.current.material)
        guard let plug = try? PlugBuilder.build(hole: hole, settings: settings, smoothing: 0) else { return }
        context.insert(Project(name: "Exemple : bouchon 20 mm", mode: .fill,
                               summary: "Trou rond de 20 mm, jeu \(Measure.mm(settings.clearance, decimals: 2))",
                               mesh: PlugBuilder.printable(plug), contour: hole, settings: settings, smoothing: 0))
    }

    private var emptyState: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "cube.transparent")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.accent)
                Text("Pas encore de projet").font(.headline)
                Text("Touche « Créer une pièce » : décris-la en une phrase, ou pars d'une pièce que tu scannes.")
                    .foregroundStyle(.secondary)
                Button("Essayer avec un projet exemple", systemImage: "sparkles") { addSample() }
                    .buttonStyle(.glass)
            }
        }
    }
}

/// Vignette d'un projet sur l'accueil.
struct ProjectCard: View {
    let project: Project

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(Theme.background)
                Image(systemName: project.mode.systemImage)
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Theme.accent)
            }
            .frame(height: 110)
            Text(project.name).font(.headline).lineLimit(1)
            Text(project.summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(12)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.cornerRadius))
        .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
    }
}

/// Les écrans atteignables depuis l'accueil.
enum Route: Hashable {
    case modePicker
    case scanEdge(WorkMode)
    case manualPlug
    case atelier(AtelierSource)
    case create
    case importModel(WorkMode)
    case capture(WorkMode)
    case capturedModel(WorkMode, URL)
    case bodySource
    case bodyModel(URL)
    case sceneScan
    case addOn
    case house(PersistentIdentifier?)
    case project(PersistentIdentifier)

    @MainActor @ViewBuilder
    func destination(path: Binding<NavigationPath>) -> some View {
        switch self {
        case .modePicker: ModePickerView(path: path)
        case .scanEdge(let mode): ScanEdgeView(mode: mode, path: path)
        case .manualPlug: ManualPlugView(path: path)
        case .atelier(let source): AtelierView(source: source, path: path)
        case .create: CreateView(path: path)
        case .importModel(let mode): ImportModelView(mode: mode, path: path)
        case .capture(let mode): CaptureView(mode: mode, path: path)
        case .capturedModel(let mode, let url): ImportModelView(mode: mode, path: path, preloaded: url)
        case .bodySource: BodySourceView(path: path)
        case .addOn: AddOnView()
        case .house(let id): HouseView(projectID: id)
        case .bodyModel(let url): BodyModelView(url: url)
        case .sceneScan: SceneScanView()
        case .project(let id): ProjectDetailView(id: id)
        }
    }
}

/// Ce que l'atelier reçoit pour fabriquer un bouchon.
struct AtelierSource: Hashable {
    var mode: WorkMode
    var contour: Contour
    /// Écart moyen au plan (mm), affiché comme indice de confiance ; nil si saisi à la main.
    var planarityError: Double?
    /// Plan du trou dans le repère du monde AR (mm), pour l'aperçu dans le trou réel.
    var plane: Plane?
    /// Trou relevé au scan : « Forme seulement » tant qu'une cote n'est pas mesurée (F-81).
    var shapeOnly = false
    /// Consigne écrite (mode Réparer).
    var instruction: String = ""
    var initialSettings = PlugSettings()

    static func == (a: AtelierSource, b: AtelierSource) -> Bool {
        a.mode == b.mode && a.contour == b.contour && a.instruction == b.instruction
    }

    func hash(into h: inout Hasher) {
        h.combine(mode)
        h.combine(contour.count)
        h.combine(instruction)
    }
}
