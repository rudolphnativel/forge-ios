import CoreMotion
import DesignSystem
import GeometryKit
import SwiftUI
import UIKit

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
    var houseID: UUID?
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
            if let houseID, !roof.dormers.isEmpty {
                Section {
                    NavigationLink { DormerDossierView(building: $building, houseID: houseID, onChange: onChange) } label: {
                        Label("Dossier des lucarnes", systemImage: "doc.richtext")
                    }
                }
            }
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

/// Dossier des lucarnes (F-34, F-106) : plan de masse, toit avant / après, aspect, notice, photos.
struct DormerDossierView: View {
    @Binding var building: Building
    let houseID: UUID
    let onChange: () -> Void
    @State private var protected = true
    @State private var checked = false
    @State private var files: [URL] = []

    var body: some View {
        let roof = building.roofSide ?? RoofSide()
        let created = roof.createdFloorArea / 1_000_000
        let advice = PermitRules.advice(for: WorkQuestions(kind: .roof, protectedSector: protected, createdArea: created,
                                                           totalAfter: building.surfaces.totalFloorArea / 1_000_000 + created))
        let failed = roof.dormers.flatMap { roof.results(for: $0) }.filter { $0.state == .notRespected }
        List {
            Section {
                Toggle("Secteur des Bâtiments de France", isOn: $protected).tint(Theme.accent)
                Text("\(advice.kind.label) probable · \(advice.form ?? "")").font(.headline)
                if let delay = advice.delay { Text("Délai : \(delay)").font(.footnote) }
                if created > 0 { LabeledContent("Surface de plancher créée", value: SurfaceReport.m2(roof.createdFloorArea)) }
                if roof.rule == nil {
                    Label("Saisis l'article du PLU de ta commune avant de déposer : sans lui, rien n'est contrôlé.", systemImage: "exclamationmark.triangle")
                        .font(.footnote).foregroundStyle(Theme.accent)
                }
                ForEach(failed, id: \.message) { Label($0.message, systemImage: "xmark.circle.fill").font(.footnote).foregroundStyle(.red) }
            } header: {
                Text("Tes lucarnes")
            }
            Section("Pièces") {
                ForEach(advice.documents, id: \.self) { code in
                    LabeledContent("\(code) \(PermitRules.documentTitle(code))", value: ["DPC2", "DPC4", "DPC5", "DPC11"].contains(code) ? "Prête" : (building.dossierPhotos[code] != nil ? "Prête" : "À faire"))
                }
            }
            Section {
                Toggle("J'ai vérifié ces documents (moi ou un professionnel)", isOn: $checked).tint(Theme.accent)
                if checked && !files.isEmpty {
                    HouseShareButton(title: "Exporter les documents du dossier (\(files.count))", files: files)
                }
            } footer: {
                Text("Les photos DPC7 et DPC8 se prennent dans le dossier de la porte et servent aux deux. Forge ne dit jamais qu'un projet est conforme.")
            }
        }
        .navigationTitle("Dossier des lucarnes")
        .task(id: "\(checked)-\(protected)") {
            files = checked ? DormerDossierExporter.export(building: building, houseID: houseID, advice: advice) : []
        }
    }
}

enum DormerDossierExporter {
    @MainActor
    static func export(building: Building, houseID: UUID, advice: WorkAdvice) -> [URL] {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Dossier lucarnes", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let roof = building.roofSide else { return [] }
        var urls: [URL] = []
        if advice.documents.contains("DPC2"), let svg = building.siteSVG(scale: 200) {
            let url = folder.appending(path: "DPC2 plan de masse 1-200.svg")
            try? svg.data(using: .utf8)?.write(to: url)
            urls.append(url)
        }
        if advice.documents.contains("DPC4") {
            var before = roof
            before.dormers = []
            let url = folder.appending(path: "DPC4 façade et toit avant après.pdf")
            render(url, page: CGRect(x: 0, y: 0, width: 1191, height: 842)) {
                draw("DPC4 · Façade et toit sur rue, avant et après (1/100)", at: CGPoint(x: 40, y: 40), size: 20)
                elevation(before, origin: CGPoint(x: 60, y: 760))
                elevation(roof, origin: CGPoint(x: 640, y: 760))
                draw("Avant", at: CGPoint(x: 60, y: 780))
                draw("Après", at: CGPoint(x: 640, y: 780))
            }
            urls.append(url)
        }
        if advice.documents.contains("DPC5") {
            let url = folder.appending(path: "DPC5 aspect extérieur des lucarnes.pdf")
            render(url, page: CGRect(x: 0, y: 0, width: 595, height: 842)) {
                draw("DPC5 · Lucarnes gerbières", at: CGPoint(x: 40, y: 40), size: 20)
                var y = 100.0
                for (i, d) in roof.dormers.enumerated() {
                    draw("Lucarne \(i + 1) : baie \(Measure.mm(d.width)) × \(Measure.mm(d.height)), petit toit \(d.shape.label.lowercased()), face avant dans le plan du mur", at: CGPoint(x: 40, y: y))
                    y += 22
                    if let bay = d.bayBelowAxis {
                        draw("   axée sur la baie du dessous (écart \(Int((abs(d.axisX - bay) / 10).rounded())) cm)", at: CGPoint(x: 40, y: y)); y += 22
                    }
                }
                y += 10
                draw("Pente du toit : \(Int(roof.pitch.rounded()))° · égout à \(Measure.mm(roof.eavesHeight))", at: CGPoint(x: 40, y: y))
                if let rule = roof.rule {
                    y += 40
                    draw("Règle saisie : \(rule.commune) · zone \(rule.zone) · article \(rule.article)", at: CGPoint(x: 40, y: y), size: 14)
                    y += 24
                    (rule.text as NSString).draw(in: CGRect(x: 40, y: y, width: 515, height: 200), withAttributes: [.font: UIFont.systemFont(ofSize: 11)])
                }
            }
            urls.append(url)
        }
        if advice.documents.contains("DPC11") {
            let url = folder.appending(path: "DPC11 notice des matériaux.pdf")
            render(url, page: CGRect(x: 0, y: 0, width: 595, height: 842)) {
                draw("DPC11 · Notice des matériaux", at: CGPoint(x: 40, y: 40), size: 20)
                draw("Couverture des lucarnes : comme le toit existant (à préciser).", at: CGPoint(x: 40, y: 100))
                draw("Menuiseries : à préciser (matière, couleur).", at: CGPoint(x: 40, y: 124))
                draw("Les fenêtres de toit remplacées sont déposées et la couverture refaite à l'identique.", at: CGPoint(x: 40, y: 148))
            }
            urls.append(url)
        }
        for (code, name) in [("DPC7", "photo de près"), ("DPC8", "photo de loin")] where advice.documents.contains(code) {
            if let data = HousePhotoStore.load(building.dossierPhotos[code], in: houseID)?.jpegData(compressionQuality: 0.9) {
                let url = folder.appending(path: "\(code) \(name).jpg")
                try? data.write(to: url)
                urls.append(url)
            }
        }
        return urls
    }

    private static func render(_ url: URL, page: CGRect, _ body: () -> Void) {
        try? UIGraphicsPDFRenderer(bounds: page).writePDF(to: url) { ctx in
            ctx.beginPage()
            body()
        }
    }

    private static func draw(_ s: String, at p: CGPoint, size: CGFloat = 12) {
        (s as NSString).draw(at: p, withAttributes: [.font: UIFont.systemFont(ofSize: size)])
    }

    /// Élévation au 1/100 : 1 mm réel = 0,01 mm papier.
    private static func elevation(_ roof: RoofSide, origin: CGPoint) {
        let k = 72 / 25.4 / 100
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: origin.x + x * k, y: origin.y - y * k) }
        let path = UIBezierPath()
        path.move(to: p(0, 0)); path.addLine(to: p(roof.length, 0)); path.addLine(to: p(roof.length, roof.eavesHeight))
        path.addLine(to: p(roof.length, roof.ridgeHeight)); path.addLine(to: p(0, roof.ridgeHeight)); path.addLine(to: p(0, 0))
        path.move(to: p(0, roof.eavesHeight)); path.addLine(to: p(roof.length, roof.eavesHeight))
        UIColor.black.setStroke(); path.lineWidth = 1; path.stroke()
        let s = sin(roof.pitch * .pi / 180)
        for w in roof.windows where !roof.dormers.contains(where: { $0.replaces == w.id }) {
            let y0 = roof.eavesHeight + w.alongSlope * s
            let r = UIBezierPath(rect: CGRect(origin: p(w.axisX - w.width / 2, y0 + w.height * s), size: CGSize(width: w.width * k, height: w.height * s * k)))
            UIColor.gray.setFill(); r.fill()
        }
        for d in roof.dormers {
            let base = roof.atticFloor + d.sill, top = base + d.height
            let face = UIBezierPath(rect: CGRect(origin: p(d.left - 150, top + 150), size: CGSize(width: (d.width + 300) * k, height: (d.height + 250) * k)))
            face.lineWidth = 1; face.stroke()
            let ridge = top + 150 + (d.width / 2 + 150) * (d.shape == .gable ? 1 : 0.6)
            let cap = UIBezierPath()
            cap.move(to: p(d.left - 250, top + 150)); cap.addLine(to: p(d.axisX, ridge)); cap.addLine(to: p(d.right + 250, top + 150))
            cap.lineWidth = 1; cap.stroke()
        }
    }
}
