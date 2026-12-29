import DesignSystem
import GeometryKit
import PhotosUI
import SwiftUI
import UIKit

/// Photo rangée dans le dossier protégé de la maison, sans métadonnées (position retirée, F-99).
enum HousePhotoStore {
    static func save(_ image: UIImage, prefix: String, in houseID: UUID) -> String? {
        let clean = FacadeImage.normalized(image, maxSide: 3000)
        guard let jpeg = clean.jpegData(compressionQuality: 0.88) else { return nil }
        let name = "Photos/\(prefix)-\(UUID().uuidString).jpg"
        do { try HouseFiles.write(jpeg, to: HouseFiles.file(name, in: houseID)) } catch { return nil }
        return name
    }

    static func load(_ name: String?, in houseID: UUID) -> UIImage? {
        guard let name else { return nil }
        return (try? Data(contentsOf: HouseFiles.file(name, in: houseID))).flatMap(UIImage.init(data:))
    }
}

/// Bouton photo : appareil ou photothèque, rend l'image choisie.
struct PhotoButtons: View {
    let title: String
    let onImage: (UIImage) -> Void
    @State private var showCamera = false
    @State private var picked: PhotosPickerItem?

    var body: some View {
        HStack {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button(title, systemImage: "camera") { showCamera = true }.buttonStyle(.glass)
            }
            PhotosPicker(selection: $picked, matching: .images) { Image(systemName: "photo") }
                .buttonStyle(.glass)
        }
        .fullScreenCover(isPresented: $showCamera) { CameraPicker(onImage: onImage).ignoresSafeArea() }
        .onChange(of: picked) {
            guard let item = picked else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { onImage(image) }
                picked = nil
            }
        }
    }
}

/// Les portes de la rue (E-41, F-111) : précédents, ce que dira la notice.
struct StreetPrecedentsView: View {
    @Binding var building: Building
    let houseID: UUID
    let onChange: () -> Void
    @State private var editing: Precedent?

    var body: some View {
        List {
            Section {
                Label(PrecedentText.warning, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.accent)
            }
            Section {
                ForEach(building.precedents) { p in
                    Button { editing = p } label: { row(p) }
                        .swipeActions {
                            Button("Supprimer", role: .destructive) {
                                building.precedents.removeAll { $0.id == p.id }
                                onChange()
                            }
                        }
                }
                Button("Ajouter une porte de la rue", systemImage: "plus") {
                    editing = Precedent(place: building.precedents.isEmpty ? .opposite : .endOfStreet)
                }
            } header: {
                Text("Portes semblables")
            } footer: {
                Text("Photographie chaque porte depuis la rue, jamais depuis chez le voisin. Le numéro de ta maison n'apparaît jamais dans la notice.")
            }
            Section("Ce que dira la notice") {
                let lines = PrecedentText.sentences(building.precedents)
                if lines.isEmpty {
                    Text(PrecedentText.noneRetained).foregroundStyle(.secondary)
                } else {
                    ForEach(lines, id: \.self) { Text($0) }
                }
            }
        }
        .navigationTitle("Les portes de la rue")
        .sheet(item: $editing) { p in
            PrecedentEditor(precedent: p, houseID: houseID) { saved in
                if let i = building.precedents.firstIndex(where: { $0.id == saved.id }) {
                    building.precedents[i] = saved
                } else {
                    building.precedents.append(saved)
                }
                onChange()
            }
        }
    }

    private func row(_ p: Precedent) -> some View {
        HStack(spacing: 12) {
            if let image = HousePhotoStore.load(p.photo, in: houseID) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 72, height: 72).clipShape(.rect(cornerRadius: 10))
            } else {
                RoundedRectangle(cornerRadius: 10).fill(.quaternary).frame(width: 72, height: 72)
                    .overlay(Image(systemName: "camera").foregroundStyle(.secondary))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(p.place.label.capitalized) · \(p.streetNumber.map { "n° \($0)" } ?? "sans numéro")").foregroundStyle(.primary)
                Text("Autorisée en mairie : \(p.authorized.label)\(p.authorizedYear.map { " · \($0)" } ?? "")")
                    .font(.footnote).foregroundStyle(.secondary)
                if p.authorized == .no {
                    Text("Non retenue : pas autorisée en mairie.").font(.footnote).foregroundStyle(.red)
                } else if p.retained {
                    Text("Retenue pour la notice").font(.footnote).foregroundStyle(.green)
                }
            }
        }
    }
}

/// Fiche d'une porte de la rue.
struct PrecedentEditor: View {
    @State var precedent: Precedent
    let houseID: UUID
    let onSave: (Precedent) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var number = ""
    @State private var year: Int?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let image = HousePhotoStore.load(precedent.photo, in: houseID) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 200)
                    }
                    PhotoButtons(title: precedent.photo == nil ? "Photographier" : "Reprendre") { image in
                        precedent.photo = HousePhotoStore.save(image, prefix: "precedent", in: houseID)
                    }
                }
                Picker("Où", selection: $precedent.place) {
                    ForEach(Precedent.Place.allCases, id: \.self) { Text($0.label.capitalized).tag($0) }
                }
                TextField("Numéro dans la rue (facultatif)", text: $number).keyboardType(.numbersAndPunctuation)
                if !number.isEmpty && !Precedent.isValidNumber(number) {
                    Text("Un numéro : chiffres, « bis » ou « ter ».").font(.footnote).foregroundStyle(.red)
                }
                Picker("Autorisée en mairie ?", selection: $precedent.authorized) {
                    ForEach(Answer.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                if precedent.authorized == .yes {
                    TextField("Année (facultatif)", value: $year, format: .number.grouping(.never)).keyboardType(.numberPad)
                }
                TextField("Ce qui se ressemble (ex. porte alu gris anthracite vitrée)", text: $precedent.likeness)
                Toggle("Citer dans la notice", isOn: $precedent.retained)
                    .disabled(precedent.authorized == .no).tint(Theme.accent)
            }
            .navigationTitle("Porte de la rue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        let n = number.trimmingCharacters(in: .whitespaces)
                        precedent.streetNumber = n.isEmpty ? nil : n
                        let thisYear = Calendar.current.component(.year, from: Date())
                        precedent.authorizedYear = year.flatMap { (1950...thisYear).contains($0) ? $0 : nil }
                        onSave(precedent)
                        dismiss()
                    }
                    .disabled(!number.isEmpty && !Precedent.isValidNumber(number))
                }
            }
            .onAppear {
                number = precedent.streetNumber ?? ""
                year = precedent.authorizedYear
            }
        }
    }
}

/// Dossier de la porte (F-106, F-93, F-111) : photos de près et de loin, pièces, export sous Face ID.
struct DoorDossierView: View {
    @Binding var building: Building
    let houseID: UUID
    let onChange: () -> Void
    @State private var visible = true
    @State private var protected = true
    @State private var checked = false
    @State private var files: [URL] = []
    @State private var preparing = false

    private var facade: Facade? { building.facades?.first { $0.replacement != nil } ?? building.facades?.first }

    var body: some View {
        let advice = PermitRules.advice(for: WorkQuestions(kind: .doorOrWindow, identical: facade?.replacement?.isIdentical ?? false,
                                                           visibleFromStreet: visible, protectedSector: protected))
        List {
            Section {
                Toggle("Visible de la rue", isOn: $visible).tint(Theme.accent)
                Toggle("Secteur des Bâtiments de France", isOn: $protected).tint(Theme.accent)
                Text(advice.kind == .none ? "Pas de dossier probable" : "\(advice.kind.label) probable · \(advice.form ?? "")").font(.headline)
                if let delay = advice.delay { Text("Délai : \(delay)").font(.footnote) }
            } header: {
                Text("Ta porte")
            }
            Section("Pièces") {
                ForEach(advice.documents, id: \.self) { code in
                    LabeledContent("\(code) \(PermitRules.documentTitle(code))", value: state(code))
                }
                if !building.precedents.isEmpty {
                    LabeledContent("Planche « Insertion dans la rue »", value: PrecedentText.retained(building.precedents).isEmpty ? "Aucune porte retenue" : "Prête")
                }
            }
            Section {
                ForEach(["DPC7", "DPC8"], id: \.self) { code in
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(code) · \(PermitRules.documentTitle(code))").font(.headline)
                        Text(code == "DPC7" ? "La porte et sa façade, depuis le trottoir d'en face." : "La maison dans la rue, de plus loin, avec les maisons voisines.")
                            .font(.footnote).foregroundStyle(.secondary)
                        if let image = HousePhotoStore.load(building.dossierPhotos[code], in: houseID) {
                            Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 160).clipShape(.rect(cornerRadius: 10))
                        }
                        PhotoButtons(title: building.dossierPhotos[code] == nil ? "Prendre la photo" : "Reprendre") { image in
                            if let name = HousePhotoStore.save(image, prefix: code, in: houseID) {
                                building.dossierPhotos[code] = name
                                onChange()
                            }
                        }
                    }
                }
                NavigationLink {
                    StreetPrecedentsView(building: $building, houseID: houseID, onChange: onChange)
                } label: {
                    Label("Les portes de la rue (\(building.precedents.count))", systemImage: "door.right.hand.closed")
                }
            } header: {
                Text("Photos du dossier")
            } footer: {
                Text("Les photos sont gardées sans leur position GPS. Floute toi-même un visage ou une plaque avant de déposer.")
            }
            Section {
                Toggle("J'ai vérifié ces documents (moi ou un professionnel)", isOn: $checked).tint(Theme.accent)
                if preparing { ProgressView("Je prépare les documents…") }
                if checked && !files.isEmpty {
                    HouseShareButton(title: "Exporter les documents du dossier (\(files.count))", files: files)
                }
            } footer: {
                Text("DPC1 (plan de situation) arrive avec la maison posée sur la parcelle. Forge aide à préparer le dossier, sans responsabilité sur son contenu ; il ne dit jamais qu'un projet est conforme.")
            }
        }
        .navigationTitle("Dossier de la porte")
        .task(id: "\(checked)-\(visible)-\(protected)") {
            guard checked else { files = []; return }
            preparing = true
            files = DoorDossierExporter.export(building: building, houseID: houseID, advice: advice)
            preparing = false
        }
    }

    private func state(_ code: String) -> String {
        switch code {
        case "DPC1": "À faire"
        case "DPC4", "DPC6": facade?.replacement == nil ? "À faire" : "Prête"
        case "DPC5", "DPC11": facade?.replacement == nil ? "À faire" : "Prête"
        case "DPC7", "DPC8": building.dossierPhotos[code] == nil ? "Photo à prendre" : "Prête"
        default: "À faire"
        }
    }
}

/// Fabrique les pièces du dossier de la porte, une par fichier.
enum DoorDossierExporter {
    static let a4 = CGRect(x: 0, y: 0, width: 595, height: 842)
    static let a3Landscape = CGRect(x: 0, y: 0, width: 1191, height: 842)
    static let mmToPt = 72 / 25.4

    @MainActor
    static func export(building: Building, houseID: UUID, advice: WorkAdvice) -> [URL] {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Dossier porte", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var urls: [URL] = []
        guard let facade = building.facades?.first(where: { $0.replacement != nil }),
              let r = facade.replacement,
              let photo = HousePhotoStore.load(facade.photo, in: houseID),
              let product = HousePhotoStore.load(r.productPhoto, in: houseID),
              let bay = facade.bayCornersOnPhoto,
              let after = DoorMontage.after(photo: photo, product: product, productCorners: r.productCorners, bay: bay)
        else { return photos(building, houseID, advice, folder) }

        if advice.documents.contains("DPC4"),
           let flatBefore = FacadeImage.flattened(photo, corners: facade.corners),
           let flatAfter = FacadeImage.flattened(after, corners: facade.corners) {
            let url = folder.appending(path: "DPC4 façade sur rue avant après.pdf")
            pdf(url, page: a3Landscape) { ctx in
                title("DPC4 · Façade sur rue, avant et après", in: ctx)
                let scale = facade.size == nil ? "sans échelle" : "1/100"
                let size = facade.size.map { CGSize(width: $0.x / 100 * mmToPt, height: $0.y / 100 * mmToPt) }
                    ?? CGSize(width: 480, height: 480 / max(facade.aspect, 0.1))
                flatBefore.draw(in: CGRect(x: 60, y: 120, width: size.width, height: size.height))
                flatAfter.draw(in: CGRect(x: 640, y: 120, width: size.width, height: size.height))
                text("Avant", at: CGPoint(x: 60, y: 100))
                text("Après", at: CGPoint(x: 640, y: 100))
                var lines = ["Échelle : \(scale)"]
                if let s = facade.size { lines.append("Façade : \(Measure.mm(s.x)) × \(Measure.mm(s.y))") }
                if let w = facade.doorWidth, let h = facade.doorHeight { lines.append("Baie de la porte (mesurée) : \(Measure.mm(w)) × \(Measure.mm(h))") }
                text(lines.joined(separator: "   ·   "), at: CGPoint(x: 60, y: 790))
            }
            urls.append(url)
        }
        if advice.documents.contains("DPC5"), let flatProduct = FacadeImage.flattened(product, corners: r.productCorners) {
            let url = folder.appending(path: "DPC5 aspect extérieur.pdf")
            pdf(url, page: a4) { ctx in
                title("DPC5 · Aspect extérieur de la nouvelle porte", in: ctx)
                let h = 420.0, w = h * flatProduct.size.width / max(flatProduct.size.height, 1)
                flatProduct.draw(in: CGRect(x: (595 - w) / 2, y: 110, width: w, height: h))
                var y = 560.0
                for line in [
                    "Matière : \(r.materialBefore) → \(r.materialAfter)",
                    "Couleur : \(r.colorBefore ?? "—") → \(r.colorAfter)",
                    "Dimensions : \(r.width.map { Measure.mm($0) } ?? "—") × \(r.height.map { Measure.mm($0) } ?? "—")",
                ] { text(line, at: CGPoint(x: 60, y: y)); y += 24 }
                if advice.documents.contains("DPC11") == false {
                    for s in PrecedentText.sentences(building.precedents) { y += 20; y = paragraph(s, y: y) }
                }
            }
            urls.append(url)
        }
        if advice.documents.contains("DPC6") {
            let url = folder.appending(path: "DPC6 insertion.jpg")
            try? after.jpegData(compressionQuality: 0.9)?.write(to: url)
            urls.append(url)
            let kept = PrecedentText.retained(building.precedents)
            if !kept.isEmpty {
                let plate = folder.appending(path: "DPC6 annexe insertion dans la rue.pdf")
                pdf(plate, page: a3Landscape) { ctx in
                    title("Insertion dans la rue", in: ctx)
                    after.draw(in: fit(after.size, in: CGRect(x: 40, y: 80, width: 540, height: 600)))
                    text("Le projet (photomontage)", at: CGPoint(x: 40, y: 700))
                    var x = 620.0
                    var y = 80.0
                    for p in kept.prefix(4) {
                        if let img = HousePhotoStore.load(p.photo, in: houseID) {
                            img.draw(in: fit(img.size, in: CGRect(x: x, y: y, width: 260, height: 260)))
                        }
                        text("\(p.place.label.capitalized)\(p.streetNumber.map { ", n° \($0)" } ?? "")", at: CGPoint(x: x, y: y + 270))
                        if x > 700 { x = 620; y += 320 } else { x += 290 }
                    }
                    text(PrecedentText.warning, at: CGPoint(x: 40, y: 790))
                }
                urls.append(plate)
            }
        }
        if advice.documents.contains("DPC11") {
            let url = folder.appending(path: "DPC11 notice des matériaux.pdf")
            pdf(url, page: a4) { ctx in
                title("DPC11 · Notice des matériaux", in: ctx)
                var y = 110.0
                for line in ["Élément : porte d'entrée sur rue",
                             "Matière avant : \(r.materialBefore) · après : \(r.materialAfter)",
                             "Couleur avant : \(r.colorBefore ?? "—") · après : \(r.colorAfter)",
                             "But : améliorer l'isolation de la maison."] {
                    text(line, at: CGPoint(x: 60, y: y)); y += 26
                }
                let lines = PrecedentText.sentences(building.precedents)
                if !lines.isEmpty {
                    y += 20
                    text("Précédents dans la rue", at: CGPoint(x: 60, y: y), size: 15, bold: true)
                    y += 28
                    for s in lines { y = paragraph(s, y: y) + 8 }
                }
            }
            urls.append(url)
        }
        return urls + photos(building, houseID, advice, folder)
    }

    private static func photos(_ b: Building, _ houseID: UUID, _ advice: WorkAdvice, _ folder: URL) -> [URL] {
        var urls: [URL] = []
        for (code, name) in [("DPC7", "photo de près"), ("DPC8", "photo de loin")] where advice.documents.contains(code) {
            guard let image = HousePhotoStore.load(b.dossierPhotos[code], in: houseID),
                  let data = image.jpegData(compressionQuality: 0.9) else { continue }
            let url = folder.appending(path: "\(code) \(name).jpg")
            try? data.write(to: url)
            urls.append(url)
        }
        return urls
    }

    private static func pdf(_ url: URL, page: CGRect, draw: (UIGraphicsPDFRendererContext) -> Void) {
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        try? renderer.writePDF(to: url) { ctx in
            ctx.beginPage()
            draw(ctx)
        }
    }

    private static func title(_ s: String, in ctx: UIGraphicsPDFRendererContext) {
        text(s, at: CGPoint(x: 40, y: 40), size: 20, bold: true)
    }

    private static func text(_ s: String, at p: CGPoint, size: CGFloat = 12, bold: Bool = false) {
        (s as NSString).draw(at: p, withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)])
    }

    private static func paragraph(_ s: String, y: Double) -> Double {
        let rect = CGRect(x: 60, y: y, width: 475, height: 200)
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12)]
        let h = (s as NSString).boundingRect(with: rect.size, options: .usesLineFragmentOrigin, attributes: attrs, context: nil).height
        (s as NSString).draw(with: rect, options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
        return y + h
    }

    private static func fit(_ size: CGSize, in r: CGRect) -> CGRect {
        let k = min(r.width / max(size.width, 1), r.height / max(size.height, 1))
        return CGRect(x: r.minX, y: r.minY, width: size.width * k, height: size.height * k)
    }
}
