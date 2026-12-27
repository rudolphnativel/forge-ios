import DesignSystem
import GeometryKit
import SwiftData
import SwiftUI

/// Ma maison (F-29 à F-32) : salles par niveau, cotes à vérifier, plans cotés, surfaces, maquette.
struct HouseView: View {
    let projectID: PersistentIdentifier?
    @Environment(\.modelContext) private var context
    @State private var project: Project?
    @State private var building = Building()
    @State private var level = 0
    @State private var showScan = false
    @State private var showManual = false
    @State private var showModel = false
    @State private var renaming: Room?
    @State private var newName = ""
    @AppStorage("conseilsMaisonVus") private var tipsSeen = false

    var body: some View {
        List {
            if !tipsSeen {
                Section {
                    Label("Allume partout, ouvre les portes, et ne quitte pas l'app pendant le relevé.", systemImage: "lightbulb")
                    Label("Le relevé donne la forme à 10–20 cm près : tu confirmeras les cotes ensuite.", systemImage: "ruler")
                    Button("Compris") { tipsSeen = true }
                }
            }
            Section {
                areaCounter
            }
            Section {
                Picker("Niveau", selection: $level) {
                    ForEach(levelChoices, id: \.self) { Text(Building.levelName($0)).tag($0) }
                }
                .pickerStyle(.menu)
                ForEach(building.rooms(on: level)) { room in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(room.name).font(.headline)
                            Text("\(area(room.area)) · hauteur \(Measure.mm(room.height))").font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .swipeActions {
                        Button("Supprimer", role: .destructive) { building.rooms.removeAll { $0.id == room.id }; save() }
                        Button("Renommer") { newName = room.name; renaming = room }.tint(Theme.accent)
                    }
                }
                if building.rooms(on: level).isEmpty {
                    Text("Aucune salle à ce niveau.").foregroundStyle(.secondary)
                }
                if RoomScanner.isSupported {
                    Button("Relever une salle", systemImage: "viewfinder") { showScan = true }
                }
                Button("Ajouter une salle à la main", systemImage: "square.dashed") { showManual = true }
            } header: {
                Text("Salles")
            } footer: {
                Text("Glisse une salle vers la gauche pour la renommer ou la supprimer.")
            }
            ImagineSection(building: $building, onChange: save)
            TerrainSection(building: $building, onChange: save)
            if !building.rooms.isEmpty {
                Section {
                    NavigationLink { DossierView(building: $building) } label: {
                        Label("Dossier de mairie", systemImage: "doc.text")
                    }
                    NavigationLink { DimensionsView(building: $building, onChange: save) } label: {
                        Label("Vérifier les cotes : \(building.confirmedCount) sur \(building.dimensions.count)", systemImage: "checklist")
                    }
                    NavigationLink { PlanView(building: building, level: building.levels.contains(level) ? level : (building.levels.first ?? 0)) } label: {
                        Label("Plan coté du niveau", systemImage: "square.split.bottomrightquarter")
                    }
                    Button("Maquette à imprimer", systemImage: "cube") { showModel = true }
                    Stepper("Épaisseur des murs : \(Measure.mm(building.wallThickness))", value: $building.wallThickness, in: 50...600, step: 10)
                        .onChange(of: building.wallThickness) { save() }
                } header: {
                    Text("Plans et maquette")
                } footer: {
                    Text("Plans d'aide à la conception : à relire et valider par toi ou un professionnel avant tout dépôt en mairie.")
                }
            }
        }
        .navigationTitle(building.name)
        .onAppear(perform: load)
        .sheet(isPresented: $showManual) {
            ManualRoomSheet(level: level) { add($0) }
                .presentationDetents([.medium])
        }
        .fullScreenCover(isPresented: $showScan) {
            RoomScanSheet(level: level) { add($0) }
        }
        .sheet(isPresented: $showModel) { HouseModelSheet(building: building) }
        .alert("Renommer la salle", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Nom", text: $newName)
            Button("OK") {
                if let r = renaming, let i = building.rooms.firstIndex(where: { $0.id == r.id }), !newName.isEmpty {
                    building.rooms[i].name = newName; save()
                }
                renaming = nil
            }
            Button("Annuler", role: .cancel) { renaming = nil }
        }
    }

    private var levelChoices: [Int] {
        let used = building.levels
        return Array(Set(used + [0, (used.max() ?? 0) + 1])).sorted()
    }

    @ViewBuilder private var areaCounter: some View {
        let total = building.totalFloorArea
        let seuils = OnlineService.buildingThresholds
        let status = AreaStatus.of(squareMeters: total, warning: seuils.warning, limit: seuils.limit)
        let limite = String(format: "%.0f", seuils.limit)
        VStack(alignment: .leading, spacing: 6) {
            Text("Surface de plancher").font(.subheadline).foregroundStyle(.secondary)
            Text(String(format: "%.1f m²", total).replacingOccurrences(of: ".", with: ","))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(status == .normal ? Color.primary : Theme.accent)
            ForEach(building.levels, id: \.self) { l in
                Text("\(Building.levelName(l)) : \(String(format: "%.1f", building.floorArea(level: l)).replacingOccurrences(of: ".", with: ",")) m²")
                    .font(.footnote)
            }
            switch status {
            case .normal: EmptyView()
            case .nearLimit: Label("Proche de \(limite) m² : au-delà, un architecte est obligatoire.", systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.accent)
            case .overLimit: Label("Plus de \(limite) m² : le dossier doit passer par un architecte.", systemImage: "exclamationmark.octagon").font(.footnote).foregroundStyle(.red)
            }
            Text("Calcul simplifié (salles d'au moins 1,80 m de haut) : à vérifier avant un dossier.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func area(_ mm2: Double) -> String {
        String(format: "%.1f m²", mm2 / 1_000_000).replacingOccurrences(of: ".", with: ",")
    }

    private func load() {
        guard project == nil else { return }
        if let id = projectID, let p = context.model(for: id) as? Project {
            project = p
            building = p.building ?? Building()
            level = building.levels.first ?? 0
        }
    }

    /// Pose la salle à droite des salles déjà relevées du même niveau (chaque relevé a sa propre origine).
    private func add(_ room: Room) {
        var r = room
        let b = r.outline.bounds
        let others = building.rooms(on: r.level)
        let x = others.map { $0.outline.bounds.max.x }.max().map { $0 + building.wallThickness } ?? 0
        r.outline = r.outline.translated(by: Vec2(x - b.min.x, -b.min.y))
        r.openings = room.openings
        building.rooms.append(r)
        save()
    }

    /// Le projet est créé à la première salle, puis mis à jour à chaque changement.
    private func save() {
        if project == nil {
            let p = Project(name: building.name, mode: .house, summary: "Relevé de maison", mesh: Mesh())
            context.insert(p)
            project = p
        }
        project?.building = building
        project?.summary = "\(building.rooms.count) salle\(building.rooms.count > 1 ? "s" : "") · \(building.levels.count) niveau\(building.levels.count > 1 ? "x" : "")"
        let m = building.model(level: building.levels.first ?? 0)
        if !m.isEmpty {
            project?.meshData = MeshExporter.binarySTL(m, header: building.name)
        }
        try? context.save()
    }
}

/// Saisie d'une salle rectangulaire.
struct ManualRoomSheet: View {
    let level: Int
    let onAdd: (Room) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Chambre"
    @State private var length = 4.0
    @State private var width = 3.5
    @State private var height = 2.5

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nom", text: $name)
                LabeledContent("Longueur (m)") { TextField("m", value: $length, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                LabeledContent("Largeur (m)") { TextField("m", value: $width, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                LabeledContent("Hauteur (m)") { TextField("m", value: $height, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            }
            .navigationTitle("Nouvelle salle")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        onAdd(.rectangle(name: name, level: level, length: length * 1000, width: width * 1000, height: height * 1000))
                        dismiss()
                    }
                    .disabled(length <= 0 || width <= 0 || height <= 0)
                }
            }
        }
    }
}
