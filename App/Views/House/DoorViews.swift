import CoreImage
import CoreImage.CIFilterBuiltins
import DesignSystem
import GeometryKit
import PhotosUI
import SwiftUI
import UIKit

/// Changer une porte (F-103) : la photo du magasin posée dans la baie, puis avant / après (F-95).
struct DoorReplacementView: View {
    @Binding var building: Building
    let facadeID: UUID
    let houseID: UUID
    let onChange: () -> Void
    @State private var picked: PhotosPickerItem?
    @State private var productImage: UIImage?
    @State private var widthCm: Double?
    @State private var heightCm: Double?
    @State private var before: UIImage?
    @State private var after: UIImage?
    @State private var afterFile: URL?

    private var index: Int? { building.facades?.firstIndex { $0.id == facadeID } }

    var body: some View {
        if let index, let facade = building.facades?[index] {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if facade.size == nil {
                        Label("Cote d'abord la façade : place la porte et donne ses deux mesures.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(Theme.accent)
                    }
                    PhotosPicker(selection: $picked, matching: .images) {
                        Label(facade.replacement == nil ? "Choisir la photo du magasin" : "Changer la photo du magasin", systemImage: "photo.badge.plus")
                    }
                    .buttonStyle(.glassProminent)
                    if let r = facade.replacement {
                        Text("Glisse les 4 ronds sur les coins de la porte, sans le fond du magasin.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if let productImage {
                            CornerEditor(image: productImage, corners: Binding(
                                get: { building.facades?[index].replacement?.productCorners ?? [] },
                                set: { building.facades?[index].replacement?.productCorners = $0 }
                            )) {
                                onChange()
                                Task { await compose() }
                            }
                            .frame(maxHeight: 360)
                        }
                        productForm(r, facade: facade, index: index)
                        if let before, let after {
                            Text("Avant / après").font(.headline)
                            BeforeAfterView(before: before, after: after)
                            Text("Glisse le trait pour passer de l'avant à l'après. L'image « après » porte la mention « Photomontage du projet ».")
                                .font(.caption).foregroundStyle(.secondary)
                            if let afterFile {
                                HouseShareButton(title: "Exporter l'image après (insertion)", file: afterFile)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Changer la porte")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                widthCm = facade.replacement?.width.map { $0 / 10 }
                heightCm = facade.replacement?.height.map { $0 / 10 }
                await loadImages()
            }
            .onChange(of: picked) {
                guard let item = picked else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        saveProduct(image, index: index)
                    }
                    picked = nil
                }
            }
        } else {
            ContentUnavailableView("Façade supprimée", systemImage: "trash")
        }
    }

    @ViewBuilder private func productForm(_ r: OpeningReplacement, facade: Facade, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ta nouvelle porte").font(.headline)
            LabeledContent("Largeur (cm)") {
                TextField("cm", value: $widthCm, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            LabeledContent("Hauteur (cm)") {
                TextField("cm", value: $heightCm, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            TextField("Matière avant", text: Binding(get: { r.materialBefore }, set: { building.facades?[index].replacement?.materialBefore = $0 }))
            TextField("Matière après", text: Binding(get: { r.materialAfter }, set: { building.facades?[index].replacement?.materialAfter = $0 }))
            TextField("Couleur avant", text: Binding(get: { r.colorBefore ?? "" }, set: { building.facades?[index].replacement?.colorBefore = $0.isEmpty ? nil : $0 }))
            TextField("Couleur après", text: Binding(get: { r.colorAfter }, set: { building.facades?[index].replacement?.colorAfter = $0 }))
            Button("Enregistrer") {
                building.facades?[index].replacement?.width = widthCm.map { $0 * 10 }
                building.facades?[index].replacement?.height = heightCm.map { $0 * 10 }
                onChange()
            }
            .buttonStyle(.glass)
            if let bay = facade.reference.flatMap(facade.measure),
               let warning = building.facades?[index].replacement?.fitWarning(bayWidth: bay.width, bayHeight: bay.height) {
                Label(warning, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.accent)
            }
            let diffs = r.differences(colorBefore: r.colorBefore ?? r.colorAfter)
            Text(diffs.isEmpty ? "À l'identique : oui" : "À l'identique : non (\(diffs.joined(separator: " ; ")))")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }

    private func saveProduct(_ image: UIImage, index: Int) {
        let clean = FacadeImage.normalized(image, maxSide: 2400)
        guard let data = clean.pngData() ?? clean.jpegData(compressionQuality: 0.9) else { return }
        let name = "Facades/produit-\(UUID().uuidString).png"
        do { try HouseFiles.write(data, to: HouseFiles.file(name, in: houseID)) } catch { return }
        let old = building.facades?[index].replacement
        var r = OpeningReplacement(productPhoto: name, productPhotoSize: Vec2(Double(clean.size.width), Double(clean.size.height)))
        if let old { r.width = old.width; r.height = old.height; r.materialBefore = old.materialBefore; r.materialAfter = old.materialAfter; r.colorAfter = old.colorAfter }
        building.facades?[index].replacement = r
        productImage = clean
        onChange()
        Task { await compose() }
    }

    private func loadImages() async {
        guard let index, let f = building.facades?[index] else { return }
        before = (try? Data(contentsOf: HouseFiles.file(f.photo, in: houseID))).flatMap(UIImage.init(data:))
        if let r = f.replacement {
            productImage = (try? Data(contentsOf: HouseFiles.file(r.productPhoto, in: houseID))).flatMap(UIImage.init(data:))
        }
        await compose()
    }

    private func compose() async {
        guard let index, let f = building.facades?[index], let before, let productImage,
              let r = f.replacement, let bay = f.bayCornersOnPhoto else { after = nil; return }
        after = DoorMontage.after(photo: before, product: productImage, productCorners: r.productCorners, bay: bay)
        afterFile = after.map { exportAfter($0, name: f.name) }
    }

    private func exportAfter(_ image: UIImage, name: String) -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "DPC6 insertion \(name).jpg")
        try? image.jpegData(compressionQuality: 0.9)?.write(to: url, options: .atomic)
        return url
    }
}

/// Photomontage : le produit mis à plat puis posé dans la baie de la photo, marqué « Photomontage du projet ».
enum DoorMontage {
    static func after(photo: UIImage, product: UIImage, productCorners: [Vec2], bay: [Vec2]) -> UIImage? {
        guard productCorners.count == 4, bay.count == 4, let photoCG = photo.cgImage, let productCG = product.cgImage else { return nil }
        let base = CIImage(cgImage: photoCG)
        let prod = CIImage(cgImage: productCG)
        let ph = prod.extent.height, bh = base.extent.height
        func pp(_ v: Vec2) -> CGPoint { CGPoint(x: v.x, y: ph - v.y) }
        func bp(_ v: Vec2) -> CGPoint { CGPoint(x: v.x, y: bh - v.y) }
        // 1. Le produit seul, à plat (sans le fond du magasin).
        let flat = CIFilter.perspectiveCorrection()
        flat.inputImage = prod
        flat.topLeft = pp(productCorners[0]); flat.topRight = pp(productCorners[1])
        flat.bottomRight = pp(productCorners[2]); flat.bottomLeft = pp(productCorners[3])
        guard let flatImage = flat.outputImage else { return nil }
        // 2. Posé dans la baie, avec la perspective de la photo.
        let place = CIFilter.perspectiveTransform()
        place.inputImage = flatImage.transformed(by: CGAffineTransform(translationX: -flatImage.extent.minX, y: -flatImage.extent.minY))
        place.topLeft = bp(bay[0]); place.topRight = bp(bay[1])
        place.bottomRight = bp(bay[2]); place.bottomLeft = bp(bay[3])
        guard let placed = place.outputImage else { return nil }
        let composed = placed.composited(over: base).cropped(to: base.extent)
        guard let cg = CIContext().createCGImage(composed, from: base.extent) else { return nil }
        // 3. Mention obligatoire.
        let size = CGSize(width: cg.width, height: cg.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: size))
            let text = "Photomontage du projet" as NSString
            let font = UIFont.systemFont(ofSize: max(18, size.width / 36), weight: .semibold)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white]
            let t = text.size(withAttributes: attrs)
            let box = CGRect(x: 16, y: size.height - t.height - 28, width: t.width + 24, height: t.height + 12)
            UIColor.black.withAlphaComponent(0.55).setFill()
            UIBezierPath(roundedRect: box, cornerRadius: 8).fill()
            text.draw(at: CGPoint(x: box.minX + 12, y: box.minY + 6), withAttributes: attrs)
        }
    }
}

/// Avant / après : même cadrage, un trait à glisser.
struct BeforeAfterView: View {
    let before: UIImage
    let after: UIImage
    @State private var split = 0.5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Image(uiImage: before).resizable().frame(width: geo.size.width, height: geo.size.height)
                Image(uiImage: after).resizable().frame(width: geo.size.width, height: geo.size.height)
                    .mask(alignment: .leading) { Rectangle().frame(width: geo.size.width * split) }
                Rectangle().fill(.white).frame(width: 3).offset(x: geo.size.width * split - 1.5)
                HStack {
                    Text("Après").font(.caption.bold()).padding(6).glassEffect(.regular, in: .capsule)
                    Spacer()
                    Text("Avant").font(.caption.bold()).padding(6).glassEffect(.regular, in: .capsule)
                }
                .padding(8)
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                split = min(max(v.location.x / geo.size.width, 0), 1)
            })
        }
        .aspectRatio(before.size.width / max(before.size.height, 1), contentMode: .fit)
        .clipShape(.rect(cornerRadius: 14))
    }
}

/// Quelle formalité ? (E-33, F-106) : trois questions, la formalité probable et les pièces.
struct WorkAdviceView: View {
    @Binding var building: Building
    @State private var kind: WorkKind = .doorOrWindow
    @State private var identical = false
    @State private var visible = true
    @State private var protected: Int = 0   // 0 ne sait pas, 1 oui, 2 non
    @State private var created = 0.0

    var body: some View {
        let q = WorkQuestions(kind: kind, identical: identical, visibleFromStreet: visible,
                              protectedSector: protected == 0 ? nil : protected == 1,
                              createdArea: created, totalAfter: building.surfaces.totalFloorArea / 1_000_000 + created)
        let advice = PermitRules.advice(for: q)
        Form {
            Section("Qu'est-ce que tu changes ?") {
                Picker("Projet", selection: $kind) {
                    ForEach(WorkKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.inline).labelsHidden()
                if kind == .doorOrWindow {
                    Toggle("À l'identique (même modèle, matière, couleur, taille)", isOn: $identical).tint(Theme.accent)
                }
                if kind != .doorOrWindow {
                    Stepper("Surface créée : \(Int(created)) m²", value: $created, in: 0...200)
                }
                Toggle("Visible de la rue", isOn: $visible).tint(Theme.accent)
                Picker("Secteur des Bâtiments de France", selection: $protected) {
                    Text("Je ne sais pas").tag(0); Text("Oui").tag(1); Text("Non").tag(2)
                }
            }
            Section {
                Text(advice.kind == .none ? "Pas de dossier probable" : "\(advice.kind.label) probable")
                    .font(.title3.bold())
                Text(advice.reason)
                if let form = advice.form { LabeledContent("Formulaire", value: form) }
                if advice.needsArchitectOfFrance {
                    Label("Avis de l'architecte des Bâtiments de France", systemImage: "building.columns")
                        .foregroundStyle(Theme.accent)
                }
                if let delay = advice.delay { LabeledContent("Délai d'instruction", value: delay) }
                if advice.architectRequired {
                    Label("Plus de 150 m² après travaux : architecte obligatoire.", systemImage: "exclamationmark.octagon").foregroundStyle(.red)
                }
                ForEach(advice.notes, id: \.self) { Label($0, systemImage: "info.circle").font(.footnote) }
            } header: {
                Text("Formalité")
            } footer: {
                Text("Source : \(advice.source). Toujours à confirmer en mairie : Forge ne dit jamais qu'un projet est conforme.")
            }
            if !advice.documents.isEmpty {
                Section("Pièces à joindre") {
                    ForEach(advice.documents, id: \.self) { code in
                        LabeledContent(code, value: PermitRules.documentTitle(code))
                    }
                }
            }
        }
        .navigationTitle("Quelle formalité ?")
    }
}
