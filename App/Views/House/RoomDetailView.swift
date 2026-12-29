import DesignSystem
import GeometryKit
import SwiftUI

/// Fiche de salle (E-09, F-88) : surfaces, murs, ouvertures, éléments ; renommer, relever à nouveau, supprimer.
struct RoomDetailView: View {
    @Binding var building: Building
    let roomID: UUID
    let onChange: () -> Void
    let onRescan: (Room) -> Void
    let onDelete: (Room) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var newName = ""
    @State private var editedWall: Int?
    @State private var confirmDelete = false
    @State private var addingOpening = false
    @State private var addingFixture = false
    @State private var makingPiece: Fixture?

    private var room: Room? { building.rooms.first { $0.id == roomID } }
    private var index: Int? { building.rooms.firstIndex { $0.id == roomID } }

    var body: some View {
        if let room, let index {
            List {
                Section {
                    LabeledContent("Surface au sol", value: SurfaceReport.m2(room.area))
                    LabeledContent("Hauteur sous plafond", value: Measure.mm(room.height))
                    Picker("Usage", selection: $building.rooms[index].usage) {
                        ForEach(Room.Usage.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .onChange(of: building.rooms[index].usage) { onChange() }
                    if room.needsReview == true {
                        Button("Sa place est bonne", systemImage: "checkmark.circle") {
                            building.rooms[index].needsReview = nil
                            onChange()
                        }
                    }
                } footer: {
                    if room.usage == .garage { Text("Un garage ne compte pas dans la surface de plancher, mais compte dans l'emprise au sol.") }
                }
                Section {
                    let walls = building.walls(of: room)
                    ForEach(Array(walls.enumerated()), id: \.offset) { i, wall in
                        Button {
                            editedWall = i
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("Mur \(i + 1) · \(Measure.mm(room.wallLength(i)))").foregroundStyle(.primary)
                                    Text(wall.kind.label).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(thickness(wall))
                                    .foregroundStyle(wall.thicknessOrigin == .measured ? Color.primary : Color.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Murs")
                } footer: {
                    Text("Touche un mur pour dire s'il est en façade, une cloison ou collé au voisin, et régler son épaisseur. En gris : estimé ou calculé ; en noir : mesuré.")
                }
                Section {
                    if room.openings.isEmpty { Text("Aucune trouvée.").foregroundStyle(.secondary) }
                    ForEach(Array(room.openings.enumerated()), id: \.offset) { i, o in
                        LabeledContent("\(o.label.capitalized) · mur \(o.wall + 1)", value: "\(Measure.mm(o.width)) × \(Measure.mm(o.height))")
                            .swipeActions {
                                Button("Retirer", role: .destructive) {
                                    building.rooms[index].openings.remove(at: i)
                                    onChange()
                                }
                            }
                    }
                    Button("Ajouter une fenêtre ou une porte oubliée", systemImage: "plus") { addingOpening = true }
                } header: {
                    Text("Portes et fenêtres")
                } footer: {
                    Text("Au fond d'un mur épais, le relevé rate souvent la fenêtre : ajoute-la, avec la profondeur de l'embrasure.")
                }
                Section {
                    let fixtures = room.fixtures ?? []
                    if fixtures.isEmpty { Text("Aucun élément fixe trouvé.").foregroundStyle(.secondary) }
                    let thickest: Double = building.walls(of: room).map(\.thickness).max() ?? building.wallThickness
                    let warnings: [String] = fixtures.compactMap { room.nicheWarning($0, wallThickness: thickest) }
                    ForEach(warnings, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.accent) }
                    ForEach(fixtures) { f in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(f.kind.label)
                                Text("\(Measure.mm(f.width)) × \(Measure.mm(f.depth)) · haut. \(Measure.mm(f.height))")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if HousePiece.shelf(for: f) != nil {
                                Button("Fabriquer", systemImage: "printer") { makingPiece = f }
                                    .buttonStyle(.glass).labelStyle(.iconOnly)
                            }
                            if f.recognized && !f.confirmed {
                                Button("C'est bon") { setFixture(f.id) { $0.confirmed = true } }
                                    .buttonStyle(.glass)
                            } else {
                                Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                            }
                        }
                        .swipeActions {
                            Button("Retirer", role: .destructive) {
                                building.rooms[index].fixtures?.removeAll { $0.id == f.id }
                                onChange()
                            }
                        }
                    }
                    Button("Ajouter un élément", systemImage: "plus") { addingFixture = true }
                } header: {
                    Text("Éléments fixes")
                } footer: {
                    Text("Trouvés par le relevé : vérifie-les. Glisse vers la gauche pour retirer ce qui n'existe pas. Un insert dans la cheminée reste dans le corps de cheminée.")
                }
                Section {
                    Button("Renommer", systemImage: "pencil") { newName = room.name; renaming = true }
                    if RoomScanner.isSupported {
                        Button("Relever à nouveau", systemImage: "arrow.triangle.2.circlepath") { onRescan(room) }
                    }
                    Button("Supprimer la salle", systemImage: "trash", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationTitle(room.name)
            .sheet(isPresented: Binding(get: { editedWall != nil }, set: { if !$0 { editedWall = nil } })) {
                if let i = editedWall {
                    WallSheet(wall: building.walls(of: room)[i], title: "Mur \(i + 1) · \(room.name)") { wall in
                        setWall(i, wall)
                    }
                    .presentationDetents([.medium, .large])
                }
            }
            .sheet(isPresented: $addingOpening) {
                AddOpeningSheet(room: room) { kind, wall, offset, width, height, sill, reveal in
                    building.rooms[index].addOpening(kind, wall: wall, offset: offset, width: width, height: height,
                                                     sill: sill, reveal: reveal, defaultWalls: building.walls(of: room))
                    onChange()
                }
            }
            .sheet(isPresented: $addingFixture) {
                AddFixtureSheet(room: room) { fixture in
                    building.rooms[index].fixtures = (building.rooms[index].fixtures ?? []) + [fixture]
                    onChange()
                }
            }
            .sheet(item: $makingPiece) { f in
                NavigationStack {
                    CreateView(path: .constant(NavigationPath()), initialPart: HousePiece.shelf(for: f), initialNote: pieceNote(f))
                }
            }
            .alert("Renommer la salle", isPresented: $renaming) {
                TextField("Nom", text: $newName)
                Button("OK") {
                    if !newName.isEmpty { building.rooms[index].name = newName; onChange() }
                }
                Button("Annuler", role: .cancel) {}
            }
            .confirmationDialog("Supprimer \(room.name) ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) {
                    onDelete(room)
                    dismiss()
                }
            } message: {
                Text("Tu pourras l'annuler pendant 10 secondes, puis elle reste 30 jours dans la corbeille.")
            }
        } else {
            ContentUnavailableView("Salle supprimée", systemImage: "trash")
        }
    }

    private func pieceNote(_ f: Fixture) -> String {
        if let shelf = HousePiece.shelf(for: f), shelf.name.hasPrefix("Taquets"), let b = HousePiece.board(for: f) {
            return "La tablette (\(Measure.mm(b.width)) × \(Measure.mm(b.depth))) est plus grande que le plateau : coupe-la dans une planche, et imprime ces deux taquets. \(HousePiece.warning)"
        }
        return HousePiece.warning
    }

    private func thickness(_ w: Wall) -> String {
        let value = Measure.mm(w.thickness)
        return w.thicknessOrigin.label.map { "\(value) \($0)" } ?? value
    }

    private func setWall(_ i: Int, _ wall: Wall) {
        guard let index else { return }
        var walls = building.walls(of: building.rooms[index])
        guard i < walls.count else { return }
        walls[i] = wall
        building.rooms[index].walls = walls
        building.deduceWalls()
        onChange()
    }

    private func setFixture(_ id: UUID, _ change: (inout Fixture) -> Void) {
        guard let index, let j = building.rooms[index].fixtures?.firstIndex(where: { $0.id == id }) else { return }
        change(&building.rooms[index].fixtures![j])
        onChange()
    }
}

/// Mur (E-11, F-89, F-101) : sorte de mur et épaisseur.
struct WallSheet: View {
    @State var wall: Wall
    let title: String
    let onSave: (Wall) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var centimeters = 20.0

    var body: some View {
        NavigationStack {
            Form {
                Picker("Ce mur est", selection: $wall.kind) {
                    ForEach(Wall.Kind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.inline)
                Section {
                    HStack {
                        ForEach([100.0, 20.0, 10.0], id: \.self) { cm in
                            Button(cm == 100 ? "~1 m" : "~\(Int(cm)) cm") {
                                centimeters = cm
                                apply(origin: .estimated)
                            }
                            .buttonStyle(.glass)
                        }
                    }
                    Stepper("\(Int(centimeters)) cm", value: $centimeters, in: 3...150, step: 1)
                        .onChange(of: centimeters) { apply(origin: .measured) }
                } header: {
                    Text("Épaisseur")
                } footer: {
                    Text(wall.kind == .party || wall.kind == .unreachable
                         ? "Collé au voisin ou inaccessible : Forge ne te demandera ni photo ni façade de ce côté. Mesure l'épaisseur dans l'embrasure d'une porte si tu peux."
                         : "Un choix rapide reste « estimé » (gris) ; régler au centimètre près compte comme mesuré (noir).")
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { onSave(wall); dismiss() }
                }
            }
            .onAppear { centimeters = (wall.thickness / 10).rounded() }
        }
    }

    private func apply(origin: ValueOrigin) {
        wall.thickness = centimeters * 10
        wall.thicknessOrigin = origin
    }
}

/// Garder lequel ? (E-10) : ancien et nouveau relevé d'une salle côte à côte.
struct RoomCompareSheet: View {
    let old: Room
    let new: Room
    let comparison: RoomComparison
    let onKeepNew: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    outline("Avant", old, .secondary)
                    outline("Nouveau", new, Theme.accent)
                }
                .frame(height: 220)
                VStack(alignment: .leading, spacing: 6) {
                    line("Surface", SurfaceReport.m2(comparison.areaBefore), SurfaceReport.m2(comparison.areaAfter))
                    line("Portes et fenêtres", "\(comparison.openingsBefore)", "\(comparison.openingsAfter)")
                    line("Éléments fixes", "\(comparison.fixturesBefore)", "\(comparison.fixturesAfter)")
                    if !comparison.contradicted.isEmpty {
                        Label("Tes mesures sont gardées ; le nouveau relevé s'en écarte de plus de 10 cm : \(comparison.contradicted.joined(separator: ", ")).",
                              systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(Theme.accent)
                    }
                }
                Spacer()
                PrimaryButton("Garder le nouveau", systemImage: "checkmark") { onKeepNew(); dismiss() }
                Button("Garder l'ancien") { dismiss() }.buttonStyle(.glass).font(.headline)
            }
            .padding(20)
            .navigationTitle("Garder lequel ?")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func line(_ label: String, _ a: String, _ b: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text("\(a) → \(b)").monospacedDigit()
        }
        .font(.subheadline)
    }

    private func outline(_ title: String, _ room: Room, _ color: Color) -> some View {
        VStack {
            Text(title).font(.headline)
            Canvas { ctx, size in
                let b = room.outline.bounds
                let w = max(b.max.x - b.min.x, 1), h = max(b.max.y - b.min.y, 1)
                let k = min((size.width - 16) / w, (size.height - 16) / h)
                var path = Path()
                path.addLines(room.outline.points.map { CGPoint(x: 8 + ($0.x - b.min.x) * k, y: size.height - 8 - ($0.y - b.min.y) * k) })
                path.closeSubpath()
                ctx.stroke(path, with: .color(color), lineWidth: 3)
            }
            .background(.white, in: .rect(cornerRadius: 12))
        }
    }
}

/// Fenêtre ou porte oubliée (F-90).
struct AddOpeningSheet: View {
    let room: Room
    let onAdd: (Opening.Kind, Int, Double, Double, Double, Double, Double?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var kind: Opening.Kind = .window
    @State private var wall = 0
    @State private var offset = 1000.0
    @State private var width = 1000.0
    @State private var height = 1200.0
    @State private var sill = 900.0
    @State private var reveal = 0.0

    var body: some View {
        NavigationStack {
            Form {
                Picker("Quoi", selection: $kind) {
                    Text("Fenêtre").tag(Opening.Kind.window); Text("Porte").tag(Opening.Kind.door); Text("Passage").tag(Opening.Kind.passage)
                }
                .pickerStyle(.segmented)
                Picker("Sur le mur", selection: $wall) {
                    ForEach(0..<room.outline.count, id: \.self) { i in Text("Mur \(i + 1) · \(Measure.mm(room.wallLength(i)))").tag(i) }
                }
                CentimeterField(label: "Du début du mur au bord", mm: $offset)
                CentimeterField(label: "Largeur (au mètre, le cadre)", mm: $width)
                CentimeterField(label: "Hauteur", mm: $height)
                if kind == .window { CentimeterField(label: "Allège (sol à l'appui)", mm: $sill) }
                CentimeterField(label: "Profondeur de l'embrasure", mm: $reveal)
            }
            .navigationTitle("Ajouter une ouverture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        onAdd(kind, wall, offset, width, height, sill, reveal > 0 ? reveal : nil)
                        dismiss()
                    }
                    .disabled(width <= 0 || height <= 0)
                }
            }
        }
    }
}

/// Élément fixe ajouté à la main (F-91).
struct AddFixtureSheet: View {
    let room: Room
    let onAdd: (Fixture) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var kind: Fixture.Kind = .chimneyBreast
    @State private var wall = 0
    @State private var along = 1000.0
    @State private var width = 1400.0
    @State private var depth = 500.0
    @State private var height = 2500.0
    @State private var bottom = 0.0

    var body: some View {
        NavigationStack {
            Form {
                Picker("Élément", selection: $kind) {
                    ForEach(Fixture.Kind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .onChange(of: kind) { preset() }
                Picker("Contre le mur", selection: $wall) {
                    ForEach(0..<room.outline.count, id: \.self) { i in Text("Mur \(i + 1) · \(Measure.mm(room.wallLength(i)))").tag(i) }
                }
                CentimeterField(label: "Du début du mur au bord", mm: $along)
                CentimeterField(label: "Largeur", mm: $width)
                CentimeterField(label: kind == .niche ? "Profondeur dans le mur" : "Profondeur", mm: $depth)
                CentimeterField(label: "Hauteur", mm: $height)
                CentimeterField(label: "Bas au-dessus du sol", mm: $bottom)
            }
            .navigationTitle("Ajouter un élément")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        if let f = room.fixture(kind, wall: wall, along: along, width: width, depth: depth, height: height, bottom: bottom) {
                            onAdd(f)
                        }
                        dismiss()
                    }
                }
            }
        }
    }

    private func preset() {
        switch kind {
        case .chimneyBreast: width = 1400; depth = 500; height = 2500; bottom = 0
        case .stove: width = 700; depth = 450; height = 700; bottom = 0
        case .radiator: width = 1000; depth = 120; height = 600; bottom = 150
        case .niche: width = 600; depth = 300; height = 800; bottom = 900
        case .tallFurniture: width = 1000; depth = 450; height = 2000; bottom = 0
        case .stairs: width = 900; depth = 3000; height = 2700; bottom = 0
        case .other: width = 600; depth = 400; height = 1000; bottom = 0
        }
    }
}
