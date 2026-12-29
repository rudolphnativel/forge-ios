import DesignSystem
import GeometryKit
import QuickLook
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
    @State private var showPlacement = false
    @State private var renaming: Room?
    @State private var newName = ""
    /// Décalage posé sur un relevé qui n'est pas dans le repère des salles déjà là (à replacer à la main).
    @State private var recordOffsets: [UUID: Vec2] = [:]
    @State private var preview3D: URL?
    /// Salle relevée à nouveau (F-88) : l'ancienne, puis la nouvelle à comparer.
    @State private var rescanTarget: Room?
    @State private var rescanned: (old: Room, new: Room)?
    @State private var showCompare = false
    /// Dernière salle supprimée : « Annuler » pendant 10 s.
    @State private var lastDeleted: TrashedRoom?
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
                TextField("Nom de la maison", text: $building.name)
                    .onSubmit(save)
                TextField("Commune", text: Binding(get: { building.city ?? "" }, set: { building.city = $0.isEmpty ? nil : $0 }))
                    .onSubmit(save)
            } header: {
                Text("Ta maison")
            } footer: {
                Text("Une fiche par maison : crée un autre projet Maison pour ta deuxième maison.")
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
                    NavigationLink {
                        RoomDetailView(building: $building, roomID: room.id, onChange: save,
                                       onRescan: { rescanTarget = $0 }, onDelete: { delete($0) })
                    } label: {
                        VStack(alignment: .leading) {
                            Text(room.name).font(.headline)
                            Text("\(area(room.area)) · hauteur \(Measure.mm(room.height))").font(.footnote).foregroundStyle(.secondary)
                            if room.needsReview == true {
                                Label("Relevée à part : vérifie sa place sur le plan", systemImage: "exclamationmark.triangle")
                                    .font(.caption).foregroundStyle(Theme.accent)
                            }
                        }
                    }
                    .swipeActions {
                        Button("Supprimer", role: .destructive) { delete(room) }
                        Button("Renommer") { newName = room.name; renaming = room }.tint(Theme.accent)
                    }
                }
                if building.rooms(on: level).isEmpty {
                    Text("Aucune salle à ce niveau.").foregroundStyle(.secondary)
                }
                if RoomScanner.isSupported {
                    Button(building.rooms(on: level).isEmpty ? "Relever ce niveau" : "Relever d'autres salles", systemImage: "viewfinder") { showScan = true }
                }
                ForEach(records(on: level)) { record in
                    Button("Voir en 3D (\(record.createdAt.formatted(date: .abbreviated, time: .shortened)))", systemImage: "rotate.3d") {
                        if let file = record.model3D {
                            preview3D = HouseFiles.url(file, of: record, in: houseID)
                        }
                    }
                }
                Button("Ajouter une salle à la main", systemImage: "square.dashed") { showManual = true }
                if level != 0, !building.rooms(on: level).isEmpty {
                    if building.stairsPlacement(level: level) != nil {
                        Button("Caler ce niveau par l'escalier", systemImage: "stairs") {
                            if let p = building.stairsPlacement(level: level) {
                                building.applyPlacement(p, level: level)
                                save()
                            }
                        }
                    }
                    Button("Caler ce niveau à la main", systemImage: "arrow.up.and.down.and.arrow.left.and.right") { showPlacement = true }
                    if let p = building.levelPlacements[level] {
                        Text(p.byHand ? "Niveau calé à la main." : "Niveau calé par l'escalier\(p.residual.map { " : \(Int(($0 / 10).rounded())) cm de décalage restant" } ?? "").")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Salles")
            } footer: {
                Text("Relève toutes les salles du niveau d'une traite : passe de l'une à l'autre par les portes, chacune reste à sa place. Touche une salle pour voir ses murs, la relever à nouveau ou la supprimer.")
            }
            FacadeSection(building: $building, houseID: houseID, onChange: save)
            Section {
                NavigationLink { WorkAdviceView(building: $building) } label: {
                    Label("Quelle formalité pour mon projet ?", systemImage: "doc.questionmark")
                }
                NavigationLink { RoofView(building: $building, houseID: houseID, onChange: save) } label: {
                    Label("Mes lucarnes : toit et règles du PLU", systemImage: "house.lodge")
                }
                if building.facades?.contains(where: { $0.replacement != nil }) == true {
                    NavigationLink { DoorDossierView(building: $building, houseID: houseID, onChange: save) } label: {
                        Label("Dossier de la porte", systemImage: "doc.richtext")
                    }
                }
            } header: {
                Text("Mon projet")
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
                    Stepper("Murs de façade : \(Measure.mm(building.wallThickness))", value: $building.wallThickness, in: 50...1500, step: 10)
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
            RoomScanSheet(level: level, buildingID: houseID, onRoom: { room, record in
                add(scanned: room, record: record)
            }, onFinish: { record in
                keep(record)
            })
        }
        .fullScreenCover(item: $rescanTarget, onDismiss: {
            if rescanned != nil { showCompare = true }
        }) { old in
            RoomScanSheet(level: old.level, buildingID: houseID, kind: .rescan, onRoom: { new, record in
                var aligned = new.aligned(onto: old)
                aligned.scanRecordID = record.id
                rescanned = (old, aligned)
            }, onFinish: { record in
                keep(record)
            })
        }
        .sheet(isPresented: $showCompare, onDismiss: { rescanned = nil }) {
            if let pair = rescanned {
                RoomCompareSheet(old: pair.old, new: pair.new,
                                 comparison: RoomComparison(old: pair.old, new: pair.new, measured: building.measured)) {
                    building.replaceRoom(pair.old.id, with: pair.new)
                    save()
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let gone = lastDeleted {
                HStack {
                    Text("\(gone.room.name) supprimée")
                    Spacer()
                    Button("Annuler") {
                        building.restoreRoom(gone.id)
                        lastDeleted = nil
                        save()
                    }
                    .font(.headline).foregroundStyle(Theme.accent)
                }
                .padding(16)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
                .padding(.horizontal, 16)
                .task(id: gone.id) {
                    try? await Task.sleep(for: .seconds(10))
                    if lastDeleted?.id == gone.id { lastDeleted = nil }
                }
            }
        }
        .quickLookPreview($preview3D)
        .sheet(isPresented: $showModel) { HouseModelSheet(building: building) }
        .sheet(isPresented: $showPlacement) {
            LevelPlacementSheet(level: level) { p in
                building.applyPlacement(p, level: level)
                save()
            }
            .presentationDetents([.medium])
        }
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

    /// Cave, rez-de-chaussée, étages et combles : on ajoute le niveau au-dessus du plus haut.
    /// Identifiant stable de la maison : nomme son dossier de relevés.
    private var houseID: UUID { building.existingID ?? UUID() }

    private var levelChoices: [Int] {
        let used = building.levels
        return Array(Set(used + [-1, 0, min((used.max() ?? 0) + 1, 3)])).sorted()
    }

    private func records(on level: Int) -> [RoomScanRecord] {
        (building.scanRecords ?? []).filter { $0.level == level && $0.model3D != nil }
    }

    @ViewBuilder private var areaCounter: some View {
        let report = building.surfaces
        let total = report.totalFloorArea / 1_000_000
        let seuils = OnlineService.buildingThresholds
        let status = AreaStatus.of(squareMeters: total, warning: seuils.warning, limit: seuils.limit)
        let limite = String(format: "%.0f", seuils.limit)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading) {
                    Text("Surface de plancher").font(.subheadline).foregroundStyle(.secondary)
                    Text(SurfaceReport.m2(report.totalFloorArea))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(status == .normal ? Color.primary : Theme.accent)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("Emprise au sol").font(.subheadline).foregroundStyle(.secondary)
                    Text(SurfaceReport.m2(report.footprint))
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                }
            }
            ForEach(building.levels, id: \.self) { l in
                Text("\(Building.levelName(l)) : \(SurfaceReport.m2(report.floorArea(level: l)))")
                    .font(.footnote)
            }
            switch status {
            case .normal: EmptyView()
            case .nearLimit: Label("Proche de \(limite) m² : au-delà, un architecte est obligatoire.", systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.accent)
            case .overLimit: Label("Plus de \(limite) m² : le dossier doit passer par un architecte.", systemImage: "exclamationmark.octagon").font(.footnote).foregroundStyle(.red)
            }
            let margin = building.floorMargin(threshold: seuils.limit)
            if margin.margin > 0 {
                Text("À \(String(format: "%.1f", margin.margin).replacingOccurrences(of: ".", with: ",")) m² près, tant que les cotes ne sont pas mesurées.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let w = margin.warning {
                Label(w, systemImage: "ruler").font(.footnote).foregroundStyle(Theme.accent)
                ForEach(margin.toMeasure, id: \.self) { id in
                    Text("· \(building.dimensions.first { $0.id == id }?.label ?? id)").font(.footnote)
                }
            }
            if report.estimatedOuterWalls > 0 {
                Text("Emprise calculée avec \(report.estimatedOuterWalls) mur\(report.estimatedOuterWalls > 1 ? "s" : "") de façade estimé\(report.estimatedOuterWalls > 1 ? "s" : "") : règle l'épaisseur ci-dessous.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Surface de plancher : salles d'au moins 1,80 m de haut, garage retiré. Emprise : la maison vue du ciel, murs compris. À vérifier avant un dossier.")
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
            building.purgeTrash()
            if building.existingID == nil {
                // Ancienne maison : on lui donne son identifiant une fois pour toutes.
                _ = building.id
                p.building = building
                try? context.save()
            }
            level = building.levels.first ?? 0
        }
    }

    /// Salle ajoutée à la main : posée à droite des salles du niveau.
    private func add(_ room: Room) {
        var r = room
        let b = r.outline.bounds
        let others = building.rooms(on: r.level)
        let x = others.map { $0.outline.bounds.max.x }.max().map { $0 + building.wallThickness } ?? 0
        r.outline = r.outline.translated(by: Vec2(x - b.min.x, -b.min.y))
        r.openings = room.openings
        r.outlineSource = .manual
        building.rooms.append(r)
        building.deduceWalls()
        save()
    }

    /// Salle relevée (F-85) : les salles d'un même relevé gardent le repère d'Apple, donc leur vraie place.
    /// Un relevé fait à part, sur un niveau déjà relevé, est posé à droite et signalé « à vérifier ».
    private func add(scanned room: Room, record: RoomScanRecord) {
        var r = room
        let offset: Vec2
        if let known = recordOffsets[record.id] {
            offset = known
        } else {
            let others = building.rooms(on: r.level).filter { $0.scanRecordID != record.id }
            if others.isEmpty {
                offset = Vec2(0, 0)
            } else {
                let right = others.map { $0.outline.bounds.max.x }.max() ?? 0
                let top = others.map { $0.outline.bounds.min.y }.min() ?? 0
                let b = r.outline.bounds
                offset = Vec2(right + 1000 - b.min.x, top - b.min.y)
            }
            recordOffsets[record.id] = offset
        }
        if offset != Vec2(0, 0) {
            r.outline = r.outline.translated(by: offset)
            r.fixtures = r.fixtures?.map { var f = $0; f.center = f.center + offset; return f }
            r.needsReview = true
        }
        building.rooms.append(r)
        building.deduceWalls()
        keep(record)
    }

    /// Supprime une salle (corbeille de 30 jours) et propose « Annuler » 10 s.
    private func delete(_ room: Room) {
        lastDeleted = building.deleteRoom(room.id)
        save()
    }

    /// Garde la fiche du relevé brut (fichiers, état) dans la maison.
    private func keep(_ record: RoomScanRecord) {
        var list = building.scanRecords ?? []
        if let i = list.firstIndex(where: { $0.id == record.id }) { list[i] = record } else { list.append(record) }
        building.scanRecords = list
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
        let m = building.model(level: building.levels.first ?? 0, openings: false)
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

/// Calage d'un niveau à la main (F-86) : glisser et tourner, en centimètres et en degrés.
struct LevelPlacementSheet: View {
    let level: Int
    let onApply: (LevelPlacement) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var dx = 0.0
    @State private var dy = 0.0
    @State private var turn = 0.0

    var body: some View {
        NavigationStack {
            Form {
                Stepper("Vers la droite : \(Int(dx)) cm", value: $dx, in: -2000...2000, step: 5)
                Stepper("Vers le haut : \(Int(dy)) cm", value: $dy, in: -2000...2000, step: 5)
                Stepper("Tourner : \(Int(turn))°", value: $turn, in: -180...180, step: 1)
                Text("Le plus simple : relève l'escalier en bas et en haut, Forge cale les niveaux tout seul.").font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Caler \(Building.levelName(level))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Appliquer") {
                        onApply(LevelPlacement(offset: Vec2(dx * 10, dy * 10), rotation: turn, byHand: true))
                        dismiss()
                    }
                }
            }
        }
    }
}
