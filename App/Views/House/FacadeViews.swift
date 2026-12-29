import CoreImage
import CoreImage.CIFilterBuiltins
import DesignSystem
import GeometryKit
import PhotosUI
import SwiftUI
import UIKit

/// Façades de la maison (F-94) : photo de face, 4 coins, deux cotes au mètre.
struct FacadeSection: View {
    @Binding var building: Building
    let houseID: UUID
    let onChange: () -> Void
    @State private var showCamera = false
    @State private var picked: PhotosPickerItem?

    var body: some View {
        Section {
            ForEach(building.facades ?? []) { f in
                NavigationLink {
                    FacadeEditorView(building: $building, facadeID: f.id, houseID: houseID, onChange: onChange)
                } label: {
                    VStack(alignment: .leading) {
                        Text(f.name).font(.headline)
                        if let s = f.size {
                            Text("\(Measure.mm(s.x)) de large · \(Measure.mm(s.y)) de haut").font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Text("À coter : place la porte et donne ses deux mesures").font(.footnote).foregroundStyle(Theme.accent)
                        }
                    }
                }
                .swipeActions {
                    Button("Supprimer", role: .destructive) {
                        building.facades?.removeAll { $0.id == f.id }
                        onChange()
                    }
                }
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Photographier la façade sur rue", systemImage: "camera") { showCamera = true }
            }
            PhotosPicker(selection: $picked, matching: .images) {
                Label("Choisir une photo de façade", systemImage: "photo")
            }
        } header: {
            Text("Façades")
        } footer: {
            Text("Mets-toi bien en face, sur le trottoir d'en face. Les côtés collés au voisin ne sont jamais demandés. La position GPS de la photo n'est pas gardée.")
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in add(image) }.ignoresSafeArea()
        }
        .onChange(of: picked) {
            guard let item = picked else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    add(image)
                }
                picked = nil
            }
        }
    }

    /// Range la photo dans le dossier protégé de la maison, sans ses métadonnées (position comprise).
    private func add(_ image: UIImage) {
        let clean = FacadeImage.normalized(image, maxSide: 3000)
        guard let jpeg = clean.jpegData(compressionQuality: 0.88) else { return }
        let id = UUID()
        let name = "Facades/\(id.uuidString).jpg"
        let url = HouseFiles.file(name, in: houseID)
        do { try HouseFiles.write(jpeg, to: url) } catch { return }
        var f = Facade(id: id, photo: name, photoSize: Vec2(Double(clean.size.width), Double(clean.size.height)))
        f.name = (building.facades ?? []).isEmpty ? "Façade sur rue" : "Façade \((building.facades ?? []).count + 1)"
        building.facades = (building.facades ?? []) + [f]
        onChange()
    }
}

/// Outils d'image de la façade.
enum FacadeImage {
    /// Image remise droite (orientation appliquée) et réduite ; le JPEG refait n'a plus de position.
    static func normalized(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let s = image.size
        let k = min(1, maxSide / max(s.width, s.height))
        let size = CGSize(width: (s.width * k).rounded(), height: (s.height * k).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Façade mise à plat entre ses 4 coins (pixels, origine en haut à gauche).
    static func flattened(_ image: UIImage, corners c: [Vec2]) -> UIImage? {
        guard c.count == 4, let cg = image.cgImage else { return nil }
        let input = CIImage(cgImage: cg)
        let h = input.extent.height
        func p(_ v: Vec2) -> CGPoint { CGPoint(x: v.x, y: h - v.y) }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = input
        filter.topLeft = p(c[0]); filter.topRight = p(c[1])
        filter.bottomRight = p(c[2]); filter.bottomLeft = p(c[3])
        guard let out = filter.outputImage else { return nil }
        let context = CIContext()
        guard let result = context.createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: result)
    }
}

/// Éditeur d'une façade : les 4 coins, puis la façade à plat cotée.
struct FacadeEditorView: View {
    @Binding var building: Building
    let facadeID: UUID
    let houseID: UUID
    let onChange: () -> Void
    @State private var step = 0
    @State private var photo: UIImage?
    @State private var flat: UIImage?
    @State private var widthCm: Double?
    @State private var heightCm: Double?

    private var index: Int? { building.facades?.firstIndex { $0.id == facadeID } }

    var body: some View {
        if let index, let facade = building.facades?[index] {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("Étape", selection: $step) {
                        Text("1. Les 4 coins").tag(0)
                        Text("2. Les cotes").tag(1)
                    }
                    .pickerStyle(.segmented)
                    if step == 0 {
                        Text("Glisse les 4 ronds sur les coins de la façade : en haut sous le toit, en bas au ras du sol.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if let photo {
                            CornerEditor(image: photo, corners: Binding(
                                get: { building.facades?[index].corners ?? [] },
                                set: { building.facades?[index].corners = $0 }
                            )) {
                                if let c = building.facades?[index].corners {
                                    building.facades?[index].aspect = Facade.estimatedAspect(c)
                                }
                                flat = nil
                                onChange()
                            }
                        } else {
                            ProgressView()
                        }
                        PrimaryButton("Mettre à plat", systemImage: "rectangle.portrait.and.arrow.forward") { step = 1 }
                    } else {
                        flatStep(facade, index: index)
                    }
                }
                .padding(16)
            }
            .navigationTitle(facade.name)
            .navigationBarTitleDisplayMode(.inline)
            .task {
                if photo == nil {
                    let url = HouseFiles.file(facade.photo, in: houseID)
                    photo = (try? Data(contentsOf: url)).flatMap(UIImage.init(data:))
                }
                widthCm = facade.doorWidth.map { $0 / 10 }
                heightCm = facade.doorHeight.map { $0 / 10 }
            }
            .task(id: step) {
                if step == 1, flat == nil, let photo, let c = building.facades?[index].corners {
                    flat = FacadeImage.flattened(photo, corners: c)
                }
            }
        } else {
            ContentUnavailableView("Façade supprimée", systemImage: "trash")
        }
    }

    @ViewBuilder private func flatStep(_ facade: Facade, index: Int) -> some View {
        let ratio = facade.size.map { $0.x / $0.y } ?? facade.aspect
        if let flat {
            MarksEditor(image: flat, ratio: ratio, facade: facade, marks: Binding(
                get: {
                    var all = building.facades?[index].marks ?? []
                    if let r = building.facades?[index].reference { all.insert(r, at: 0) }
                    return all
                },
                set: { list in
                    let refID = building.facades?[index].reference?.id
                    building.facades?[index].reference = list.first { $0.id == refID }
                    building.facades?[index].marks = list.filter { $0.id != refID }
                }
            ), onEnd: onChange)
        } else {
            ProgressView("Je mets la façade à plat…")
        }
        if facade.reference == nil {
            PrimaryButton("Placer la porte d'entrée", systemImage: "door.left.hand.closed") {
                building.facades?[index].reference = FacadeMark(kind: .door, a: Vec2(0.42, 0.62), b: Vec2(0.56, 1))
                onChange()
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Mesure ta porte au mètre").font(.headline)
                LabeledContent("Largeur de la baie (cm)") {
                    TextField("cm", value: $widthCm, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                LabeledContent("Du sol au haut de la baie (cm)") {
                    TextField("cm", value: $heightCm, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                Button("Enregistrer les mesures") {
                    building.facades?[index].doorWidth = widthCm.map { $0 * 10 }
                    building.facades?[index].doorHeight = heightCm.map { $0 * 10 }
                    onChange()
                }
                .buttonStyle(.glassProminent)
                .disabled((widthCm ?? 0) <= 0 || (heightCm ?? 0) <= 0)
            }
            .padding(14)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
        }
        HStack {
            ForEach([FacadeMark.Kind.window, .eaves, .partyLimit], id: \.self) { kind in
                Button(kind.label) {
                    let mark = kind == .window
                        ? FacadeMark(kind: kind, a: Vec2(0.15, 0.25), b: Vec2(0.3, 0.45))
                        : (kind == .eaves ? FacadeMark(kind: kind, a: Vec2(0.05, 0.08), b: Vec2(0.95, 0.08))
                                          : FacadeMark(kind: kind, a: Vec2(0.02, 0.05), b: Vec2(0.02, 1)))
                    building.facades?[index].marks.append(mark)
                    onChange()
                }
                .buttonStyle(.glass).font(.footnote)
            }
        }
        measures(facade)
        if facade.size != nil {
            NavigationLink {
                DoorReplacementView(building: $building, facadeID: facade.id, houseID: houseID, onChange: onChange)
            } label: {
                Label("Changer la porte : poser la photo du magasin", systemImage: "door.left.hand.open")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
        }
    }

    @ViewBuilder private func measures(_ f: Facade) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let s = f.size {
                LabeledContent("Façade", value: "\(Measure.mm(s.x)) × \(Measure.mm(s.y))")
                if let r = f.reference, let m = f.measure(r) {
                    LabeledContent("Porte (tes mesures)", value: "\(Measure.mm(m.width)) × \(Measure.mm(m.height))")
                }
                ForEach(f.marks) { mark in
                    if let m = f.measure(mark) {
                        switch mark.kind {
                        case .window, .door:
                            LabeledContent(mark.kind.label, value: "\(Measure.mm(m.width)) × \(Measure.mm(m.height)), à \(Measure.mm(m.heightAboveGround)) du sol")
                                .foregroundStyle(.secondary)
                        case .eaves:
                            LabeledContent("Égout du toit", value: "\(Measure.mm(m.heightAboveGround)) du sol").foregroundStyle(.secondary)
                        case .partyLimit:
                            LabeledContent("Limite mitoyenne", value: "marquée").foregroundStyle(.secondary)
                        }
                    }
                }
                Text("En gris : lu sur la photo, à quelques centimètres près. Mesure au mètre ce qui compte pour le dossier.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Place la porte sur la photo, puis donne sa largeur et sa hauteur : elles donnent l'échelle de toute la façade.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Photo avec 4 ronds à glisser sur les coins de la façade.
struct CornerEditor: View {
    let image: UIImage
    @Binding var corners: [Vec2]
    let onEnd: () -> Void

    var body: some View {
        let ratio = image.size.width / max(image.size.height, 1)
        GeometryReader { geo in
            let k = geo.size.width / max(image.size.width, 1)
            ZStack(alignment: .topLeading) {
                Image(uiImage: image).resizable().frame(width: geo.size.width, height: geo.size.height)
                Path { p in
                    guard corners.count == 4 else { return }
                    p.addLines(corners.map { CGPoint(x: $0.x * k, y: $0.y * k) })
                    p.closeSubpath()
                }
                .stroke(Theme.accent, lineWidth: 2)
                ForEach(corners.indices, id: \.self) { i in
                    Circle()
                        .fill(Theme.accent.opacity(0.35))
                        .stroke(Theme.accent, lineWidth: 2)
                        .frame(width: 36, height: 36)
                        .position(x: corners[i].x * k, y: corners[i].y * k)
                        .gesture(DragGesture()
                            .onChanged { v in
                                let x = min(max(v.location.x / k, 0), image.size.width)
                                let y = min(max(v.location.y / k, 0), image.size.height)
                                corners[i] = Vec2(x, y)
                            }
                            .onEnded { _ in onEnd() })
                }
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
    }
}

/// Façade à plat avec ses marques (porte, fenêtres, égout, limites) à ajuster du doigt.
struct MarksEditor: View {
    let image: UIImage
    let ratio: Double
    let facade: Facade
    @Binding var marks: [FacadeMark]
    let onEnd: () -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                Image(uiImage: image).resizable().frame(width: w, height: h)
                ForEach(marks.indices, id: \.self) { i in
                    let m = marks[i]
                    let a = CGPoint(x: m.a.x * w, y: m.a.y * h), b = CGPoint(x: m.b.x * w, y: m.b.y * h)
                    let color: Color = m.id == facade.reference?.id ? Theme.accent : .blue
                    Group {
                        if m.kind == .door || m.kind == .window {
                            Rectangle().stroke(color, lineWidth: 2)
                                .frame(width: abs(b.x - a.x), height: abs(b.y - a.y))
                                .position(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                        } else {
                            Path { p in p.move(to: a); p.addLine(to: b) }.stroke(color, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        }
                    }
                    handle(color).position(a).gesture(drag(i, first: true, w, h))
                    handle(color).position(b).gesture(drag(i, first: false, w, h))
                }
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
    }

    private func handle(_ color: Color) -> some View {
        Circle().fill(color.opacity(0.3)).stroke(color, lineWidth: 2).frame(width: 30, height: 30)
    }

    private func drag(_ i: Int, first: Bool, _ w: CGFloat, _ h: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { v in
                let p = Vec2(min(max(v.location.x / w, 0), 1), min(max(v.location.y / h, 0), 1))
                if first { marks[i].a = p } else { marks[i].b = p }
            }
            .onEnded { _ in onEnd() }
    }
}

/// Appareil photo d'iOS, pour la photo de façade.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    @MainActor final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
