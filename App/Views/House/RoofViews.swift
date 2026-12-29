import CoreMotion
import DesignSystem
import GeometryKit
import SwiftUI

/// Champ en centimètres lié à une valeur en millimètres.
struct CentimeterField: View {
    let label: String
    @Binding var mm: Double

    var body: some View {
        LabeledContent(label) {
            TextField("cm", value: Binding(get: { (mm / 10).rounded() }, set: { mm = $0 * 10 }), format: .number)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 90)
            Text("cm").foregroundStyle(.secondary)
        }
    }
}

/// Inclinaison de l'iPhone posé à plat sur un chevron.
@MainActor @Observable
final class SlopeMeter {
    var degrees: Double?
    @ObservationIgnored private let motion = CMMotionManager()

    func start() {
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 0.1
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let g = data?.gravity else { return }
            let angle = acos(min(1, abs(g.z))) * 180 / .pi
            MainActor.assumeIsolated { self?.degrees = angle }
        }
    }

    func stop() { motion.stopDeviceMotionUpdates() }
}

/// Mes lucarnes (E-30, F-109, F-104, F-105, F-107) : le pan sur rue, ses fenêtres de toit, les lucarnes contrôlées.
struct RoofView: View {
    @Binding var building: Building
    let onChange: () -> Void
    @State private var meter = SlopeMeter()
    @State private var measuring = false
    @State private var editingWindow: RoofWindow?
    @State private var editingDormer: Dormer?

    private var roof: RoofSide { building.roofSide ?? defaultRoof }

    private var defaultRoof: RoofSide {
        var r = RoofSide()
        if let f = building.facades?.first, let s = f.size {
            r.length = s.x
            if let eaves = f.marks.first(where: { $0.kind == .eaves }), let m = f.measure(eaves) { r.eavesHeight = m.heightAboveGround }
            r.partyLeft = f.marks.contains { $0.kind == .partyLimit && min($0.a.x, $0.b.x) < 0.5 }
            r.partyRight = f.marks.contains { $0.kind == .partyLimit && max($0.a.x, $0.b.x) >= 0.5 }
        }
        return r
    }

    private func update(_ change: (inout RoofSide) -> Void) {
        var r = roof
        change(&r)
        building.roofSide = r
        onChange()
    }

    private func bind(_ key: WritableKeyPath<RoofSide, Double>) -> Binding<Double> {
        Binding(get: { roof[keyPath: key] }, set: { v in update { $0[keyPath: key] = v } })
    }

    private func bindBool(_ key: WritableKeyPath<RoofSide, Bool>) -> Binding<Bool> {
        Binding(get: { roof[keyPath: key] }, set: { v in update { $0[keyPath: key] = v } })
    }

    var body: some View {
        List {
            Section {
                RoofElevation(roof: roof).frame(height: 200)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                if roof.createdFloorArea > 0 {
                    LabeledContent("Surface de plancher créée", value: SurfaceReport.m2(roof.createdFloorArea))
                }
            } footer: {
                Text("Vue de la rue : façade, toit, fenêtres de toit (gris) et lucarnes (orange), aux cotes saisies.")
            }
            Section {
                LabeledContent("Pente", value: "\(Int(roof.pitch.rounded()))° \(roof.pitchOrigin.label ?? "")")
                Stepper("Régler la pente", value: Binding(get: { roof.pitch }, set: { v in update { $0.pitch = v; $0.pitchOrigin = .estimated } }), in: 5...75, step: 1)
                if measuring {
                    HStack {
                        Text(meter.degrees.map { "\(Int($0.rounded()))°" } ?? "…").font(.title2.monospacedDigit())
                        Spacer()
                        Button("Garder cette pente") {
                            if let d = meter.degrees { update { $0.pitch = d.rounded(); $0.pitchOrigin = .measured } }
                            meter.stop(); measuring = false
                        }
                        .buttonStyle(.glassProminent)
                    }
                    Text("Pose l'iPhone à plat sur un chevron, écran vers toi, et attends que le chiffre ne bouge plus.").font(.footnote)
                } else {
                    Button("Mesurer la pente avec l'iPhone", systemImage: "level") { measuring = true; meter.start() }
                }
                if let w = roof.pitchWarning { Label(w, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.accent) }
                CentimeterField(label: "Longueur du toit sur rue", mm: bind(\.length))
                CentimeterField(label: "Égout au-dessus du sol", mm: bind(\.eavesHeight))
                CentimeterField(label: "Plancher des combles au-dessus du sol", mm: bind(\.atticFloor))
                CentimeterField(label: "Profondeur de la maison", mm: bind(\.depth))
                Toggle("Côté gauche mitoyen", isOn: bindBool(\.partyLeft)).tint(Theme.accent)
                Toggle("Côté droit mitoyen", isOn: bindBool(\.partyRight)).tint(Theme.accent)
                LabeledContent("Faîtage (calculé)", value: Measure.mm(roof.ridgeHeight)).foregroundStyle(.secondary)
            } header: {
                Text("Le toit sur rue")
            }
            Section {
                ForEach(roof.windows) { w in
                    Button { editingWindow = w } label: {
                        LabeledContent("Fenêtre de toit", value: "axe à \(Measure.mm(w.axisX)) du bord gauche")
                    }
                    .swipeActions {
                        Button("Supprimer", role: .destructive) { update { $0.windows.removeAll { $0.id == w.id } } }
                    }
                }
                Button("Ajouter une fenêtre de toit", systemImage: "plus") { editingWindow = RoofWindow(axisX: roof.length / 2, alongSlope: 500) }
            } header: {
                Text("Fenêtres de toit")
            } footer: {
                Text("Relève-les depuis les combles, au mètre : du bord gauche (ou du mur mitoyen) à l'axe, puis de l'égout à l'appui le long du rampant.")
            }
            Section("Lucarnes") {
                ForEach(roof.dormers) { d in
                    Button { editingDormer = d } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Lucarne \((roof.dormers.firstIndex(of: d) ?? 0) + 1) · \(Measure.mm(d.width)) × \(Measure.mm(d.height))").foregroundStyle(.primary)
                            ForEach(roof.results(for: d), id: \.check) { r in
                                Label(r.message, systemImage: r.state == .respected ? "checkmark.circle.fill" : (r.state == .notRespected ? "xmark.circle.fill" : "questionmark.circle"))
                                    .font(.footnote)
                                    .foregroundStyle(r.state == .respected ? .green : (r.state == .notRespected ? .red : .orange))
                            }
                            ForEach(roof.viewWarnings.filter { $0.dormerID == d.id }, id: \.message) { v in
                                Label(v.message, systemImage: "eye.trianglebadge.exclamationmark").font(.footnote).foregroundStyle(Theme.accent)
                            }
                        }
                    }
                    .swipeActions {
                        Button("Supprimer", role: .destructive) { update { $0.dormers.removeAll { $0.id == d.id } } }
                    }
                }
                Menu {
                    ForEach(roof.windows) { w in
                        Button("À la place de la fenêtre de toit à \(Measure.mm(w.axisX))") {
                            editingDormer = Dormer(replaces: w.id, axisX: w.axisX, bayBelowAxis: nearestBay(to: w.axisX))
                        }
                    }
                    Button("Nouvelle lucarne") { editingDormer = Dormer(axisX: roof.length / 2, bayBelowAxis: nearestBay(to: roof.length / 2)) }
                } label: {
                    Label("Ajouter une lucarne gerbière", systemImage: "plus")
                }
            }
            PLURuleSection(rule: Binding(get: { roof.rule ?? PLURule(commune: building.city ?? "") }, set: { v in update { $0.rule = v } }))
            Section {
                Text("Forge contrôle seulement les règles que tu as saisies, et ne dit jamais qu'un projet est conforme. Les vues sur la rue ne sont pas contrôlées.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Mes lucarnes")
        .onDisappear { meter.stop() }
        .sheet(item: $editingWindow) { w in
            RoofWindowSheet(window: w) { saved in
                update { r in
                    if let i = r.windows.firstIndex(where: { $0.id == saved.id }) { r.windows[i] = saved } else { r.windows.append(saved) }
                }
            }
        }
        .sheet(item: $editingDormer) { d in
            DormerSheet(dormer: d, bays: bays) { saved in
                update { r in
                    if let i = r.dormers.firstIndex(where: { $0.id == saved.id }) { r.dormers[i] = saved } else { r.dormers.append(saved) }
                }
            }
        }
    }

    /// Axes des baies de la façade (portes et fenêtres pointées), en mm depuis le bord gauche.
    private var bays: [Double] {
        guard let f = building.facades?.first, let s = f.size else { return [] }
        let marks = f.marks.filter { $0.kind == .window || $0.kind == .door } + [f.reference].compactMap { $0 }
        return marks.map { ($0.a.x + $0.b.x) / 2 * s.x }.sorted()
    }

    private func nearestBay(to x: Double) -> Double? {
        bays.min { abs($0 - x) < abs($1 - x) }
    }
}

/// Règle du PLU saisie (F-105).
struct PLURuleSection: View {
    @Binding var rule: PLURule

    var body: some View {
        Section {
            TextField("Commune", text: $rule.commune)
            TextField("Zone (ex. A, UC)", text: $rule.zone)
            TextField("Article", text: $rule.article)
            TextField("Texte de l'article (tape ou colle-le)", text: $rule.text, axis: .vertical).lineLimit(3...8)
            ForEach(PLURule.Check.allCases, id: \.self) { c in
                Toggle(c.label, isOn: Binding(
                    get: { rule.checks.contains(c) },
                    set: { on in
                        if on { rule.checks.append(c) } else { rule.checks.removeAll { $0 == c } }
                    }))
                .tint(Theme.accent)
            }
            if rule.checks.contains(.alignedOnBayBelow) { CentimeterField(label: "Écart toléré avec l'axe", mm: $rule.alignTolerance) }
            if rule.checks.contains(.maxWidth) {
                CentimeterField(label: "Largeur maximale", mm: Binding(get: { rule.maxWidth ?? 1200 }, set: { rule.maxWidth = $0 }))
            }
            if rule.checks.contains(.minSpacing) {
                CentimeterField(label: "Espacement minimal", mm: Binding(get: { rule.minSpacing ?? 1500 }, set: { rule.minSpacing = $0 }))
            }
            if rule.checks.contains(.maxCount) {
                Stepper("Au plus \(rule.maxCount ?? 2) lucarnes", value: Binding(get: { rule.maxCount ?? 2 }, set: { rule.maxCount = $0 }), in: 1...10)
            }
        } header: {
            Text("Règles du PLU")
        } footer: {
            Text("Choisis seulement les contrôles que dit l'article : une règle non choisie n'est pas contrôlée. Forge ne devine jamais le sens d'une règle.")
        }
    }
}

struct RoofWindowSheet: View {
    @State var window: RoofWindow
    let onSave: (RoofWindow) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                CentimeterField(label: "Du bord gauche à l'axe", mm: $window.axisX)
                CentimeterField(label: "De l'égout à l'appui (le long du toit)", mm: $window.alongSlope)
                CentimeterField(label: "Largeur", mm: $window.width)
                CentimeterField(label: "Hauteur", mm: $window.height)
            }
            .navigationTitle("Fenêtre de toit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("OK") { onSave(window); dismiss() } }
            }
        }
    }
}

struct DormerSheet: View {
    @State var dormer: Dormer
    let bays: [Double]
    let onSave: (Dormer) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CentimeterField(label: "Du bord gauche à l'axe", mm: $dormer.axisX)
                    if !bays.isEmpty {
                        Picker("Baie du dessous", selection: Binding(get: { dormer.bayBelowAxis ?? -1 }, set: { dormer.bayBelowAxis = $0 < 0 ? nil : $0 })) {
                            Text("Aucune").tag(-1.0)
                            ForEach(bays, id: \.self) { Text("Axe à \(Measure.mm($0))").tag($0) }
                        }
                        if let bay = dormer.bayBelowAxis {
                            Button("Aligner sur la baie du dessous") { dormer.axisX = bay }
                        }
                    } else {
                        CentimeterField(label: "Axe de la baie du dessous", mm: Binding(get: { dormer.bayBelowAxis ?? dormer.axisX }, set: { dormer.bayBelowAxis = $0 }))
                    }
                }
                Section("La lucarne") {
                    CentimeterField(label: "Largeur de la baie", mm: $dormer.width)
                    CentimeterField(label: "Hauteur de la baie", mm: $dormer.height)
                    CentimeterField(label: "Appui au-dessus du plancher", mm: $dormer.sill)
                    Picker("Petit toit", selection: $dormer.shape) {
                        ForEach(Dormer.RoofShape.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("Lucarne gerbière")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("OK") { onSave(dormer); dismiss() } }
            }
        }
    }
}

/// Élévation sur rue : façade, toit, fenêtres de toit et lucarnes aux cotes.
struct RoofElevation: View {
    let roof: RoofSide

    var body: some View {
        Canvas { ctx, size in
            let w = roof.length, h = roof.ridgeHeight
            guard w > 0, h > 0 else { return }
            let k = min((size.width - 16) / w, (size.height - 16) / h)
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: 8 + x * k, y: size.height - 8 - y * k) }
            func rect(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> Path {
                Path { $0.addLines([p(x0, y0), p(x1, y0), p(x1, y1), p(x0, y1)]); $0.closeSubpath() }
            }
            ctx.stroke(rect(0, 0, w, roof.eavesHeight), with: .color(.primary), lineWidth: 1.5)
            ctx.fill(rect(0, roof.eavesHeight, w, h), with: .color(.gray.opacity(0.18)))
            ctx.stroke(Path { $0.move(to: p(0, h)); $0.addLine(to: p(w, h)) }, with: .color(.primary), lineWidth: 1.5)
            let s = sin(roof.pitch * .pi / 180)
            for win in roof.windows {
                let y0 = roof.eavesHeight + win.alongSlope * s
                ctx.fill(rect(win.axisX - win.width / 2, y0, win.axisX + win.width / 2, y0 + win.height * s), with: .color(.gray.opacity(0.6)))
            }
            for d in roof.dormers {
                let base = roof.atticFloor + d.sill
                let top = base + d.height
                let face = rect(d.left - 150, base - 100, d.right + 150, top + 150)
                ctx.stroke(face, with: .color(Theme.accent), lineWidth: 2)
                ctx.fill(rect(d.left, base, d.right, top), with: .color(Theme.accent.opacity(0.25)))
                let ridge = top + 150 + (d.width / 2 + 150) * (d.shape == .gable ? 1 : 0.6)
                ctx.stroke(Path {
                    $0.move(to: p(d.left - 250, top + 150)); $0.addLine(to: p(d.axisX, ridge)); $0.addLine(to: p(d.right + 250, top + 150))
                }, with: .color(Theme.accent), lineWidth: 2)
                if let bay = d.bayBelowAxis {
                    ctx.stroke(Path { $0.move(to: p(bay, 0)); $0.addLine(to: p(bay, top)) },
                               with: .color(.blue.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
        }
        .background(.white, in: .rect(cornerRadius: 12))
    }
}
