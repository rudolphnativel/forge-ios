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
                Section("Portes et fenêtres") {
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
                }
                Section {
                    let fixtures = room.fixtures ?? []
                    if fixtures.isEmpty { Text("Aucun élément fixe trouvé.").foregroundStyle(.secondary) }
                    ForEach(fixtures) { f in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(f.kind.label)
                                Text("\(Measure.mm(f.width)) × \(Measure.mm(f.depth)) · haut. \(Measure.mm(f.height))")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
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
                } header: {
                    Text("Éléments fixes")
                } footer: {
                    Text("Trouvés par le relevé : vérifie-les. Glisse vers la gauche pour retirer ce qui n'existe pas.")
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
