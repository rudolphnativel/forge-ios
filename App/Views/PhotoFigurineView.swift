import AIKit
import DesignSystem
import GeometryKit
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// Photo → 3D : le sujet est détouré sur l'iPhone, son volume caché est extrapolé
/// à partir de la silhouette, et les couleurs de la photo sont réduites au nombre de filaments.
struct PhotoFigurineView: View {
    @Environment(\.modelContext) private var context
    @State private var item: PhotosPickerItem?
    @State private var photo: UIImage?
    @State private var subject: SubjectImage?
    @State private var settings = FigurineSettings()
    @State private var filaments = 4
    @State private var part: MultiColorPart?
    @State private var isWorking = false
    @State private var error: String?
    @State private var showExport = false
    @State private var saved = false

    var body: some View {
        VStack(spacing: 0) {
            if let part {
                ZStack(alignment: .top) {
                    MeshPreview(mesh: part.mesh, triangleColors: part.materialIndex.map { part.palette[$0] })
                        .background(Theme.background)
                    HStack {
                        MeasureBadge("h", value: part.mesh.size.z)
                        MeasureBadge("L", value: part.mesh.size.x)
                    }
                    .padding(.top, 8)
                }
                controls
            } else {
                placeholder
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Photo → 3D")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if part != nil {
                ToolbarItem(placement: .topBarLeading) {
                    PhotosPicker(selection: $item, matching: .images) { Label("Autre photo", systemImage: "photo") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(saved ? "Enregistré" : "Enregistrer", systemImage: saved ? "checkmark" : "tray.and.arrow.down") { save() }
                        .disabled(saved)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Exporter", systemImage: "square.and.arrow.up") { showExport = true }
                }
            }
        }
        .onChange(of: item) { Task { await loadPhoto() } }
        .task(id: BuildKey(settings: settings, filaments: filaments, hasSubject: subject != nil)) { await rebuild() }
        .sheet(isPresented: $showExport) {
            if let part {
                ExportPanel(mesh: part.mesh, name: "Figurine", multiColor: part)
                    .presentationDetents([.medium, .large])
            }
        }
        .sensoryFeedback(.success, trigger: part?.mesh.triangles.count ?? 0)
    }

    private struct BuildKey: Equatable {
        var settings: FigurineSettings
        var filaments: Int
        var hasSubject: Bool
    }

    private var placeholder: some View {
        VStack(spacing: 18) {
            Spacer()
            if isWorking {
                ProgressView()
                Text("Détourage et calcul du volume…").foregroundStyle(.secondary)
            } else {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(Theme.accent)
                Text("Une photo, une figurine").font(.title2.bold())
                Text("Choisis la photo d'un objet ou d'un animal vu de profil, en entier, sur un fond simple. La face cachée est calculée à partir de la silhouette.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 30)
                PhotosPicker(selection: $item, matching: .images) {
                    Label("Choisir une photo", systemImage: "photo")
                        .font(.headline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(Theme.warning).padding(.horizontal, 24)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var controls: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                MillimeterSlider("Hauteur", value: $settings.height, in: 30...250, step: 5)
                HStack {
                    Text("Volume").font(.subheadline)
                    Slider(value: $settings.roundness, in: 0.3...1.3, step: 0.05).tint(Theme.accent)
                    Text(settings.roundness < 0.6 ? "plat" : settings.roundness > 1 ? "très rond" : "rond")
                        .font(.subheadline).foregroundStyle(.secondary).frame(width: 70)
                }
                Toggle("Socle pour tenir debout", isOn: $settings.base).tint(Theme.accent)
                Stepper("Filaments : \(filaments)", value: $filaments, in: 1...8)
                if let part {
                    HStack(spacing: 8) {
                        ForEach(part.palette.indices, id: \.self) { i in
                            Circle()
                                .fill(Color(red: part.palette[i].r, green: part.palette[i].g, blue: part.palette[i].b))
                                .frame(width: 26, height: 26)
                                .overlay(Circle().stroke(.black.opacity(0.12)))
                        }
                    }
                }
                Label("Volume extrapolé à partir de la silhouette. Pour une copie fidèle sous tous les angles, scanne l'objet dans Copier.",
                      systemImage: "info.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .frame(height: 300)
        .background(Theme.surface)
    }

    private func loadPhoto() async {
        guard let item else { return }
        isWorking = true
        error = nil
        defer { isWorking = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                  let cg = Self.upright(image) else { throw SubjectExtractionError.unreadableImage }
            photo = image
            subject = try await Task.detached(priority: .userInitiated) {
                try SubjectExtractor.extract(from: cg, resolution: 160)
            }.value
            saved = false
        } catch {
            subject = nil
            part = nil
            self.error = error.localizedDescription
        }
    }

    private func rebuild() async {
        guard let subject else { return }
        let s = settings, n = filaments
        do {
            let result = try await Task.detached(priority: .userInitiated) {
                try ImageVolume.figurine(from: subject, settings: s).quantized(to: n)
            }.value
            withAnimation(Theme.spring) { part = result }
            saved = false
        } catch {
            self.error = error.localizedDescription
            part = nil
        }
    }

    private func save() {
        guard let part else { return }
        context.insert(Project(name: "Figurine", mode: .photo, summary: "\(part.palette.count) couleurs, h \(Measure.mm(part.mesh.size.z, decimals: 0))", mesh: part.mesh))
        saved = true
    }

    /// Image remise à l'endroit (les photos de l'iPhone portent souvent une rotation).
    static func upright(_ image: UIImage) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let maxSide: CGFloat = 1600
        let ratio = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }.cgImage
    }
}
