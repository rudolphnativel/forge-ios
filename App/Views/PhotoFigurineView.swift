import AIKit
import ScanKit
import DesignSystem
import GeometryKit
import PhotosUI
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Photo → 3D : le sujet est détouré sur l'iPhone, son volume caché est extrapolé
/// à partir de la silhouette, et les couleurs de la photo sont réduites au nombre de filaments.
struct PhotoFigurineView: View {
    @Binding var path: NavigationPath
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
    @State private var method: Method = TripoSRFiles.isInstalled ? .ai : .silhouette
    @State private var photoImage: CGImage?
    @State private var aiRaw: PaintedMesh?
    @State private var aiTask: Task<Void, Never>?
    @State private var aiProgress = AIProgress()
    @State private var turnsX = 0
    @State private var turnsZ = 0
    @State private var store = TripoSRModelStore()
    @State private var showImporter = false
    @State private var showLiDAR = false
    @State private var measuredHeight: Double?

    enum Method: String, CaseIterable, Identifiable {
        case silhouette = "Silhouette"
        case ai = "IA fidèle"
        var id: String { rawValue }
    }

    /// Avancement de l'IA, modifiable depuis une tâche de fond.
    @MainActor @Observable final class AIProgress {
        var value: Double?
    }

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
        .task(id: BuildKey(settings: settings, filaments: filaments, hasSubject: subject != nil, method: method,
                           aiCount: aiRaw?.mesh.triangles.count ?? 0, turnsX: turnsX, turnsZ: turnsZ)) { await rebuild() }
        .onChange(of: method) { startAIIfPossible() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            // L'iPhone manque de mémoire : on arrête proprement plutôt que de planter.
            guard aiTask != nil else { return }
            aiTask?.cancel()
            aiTask = nil
            aiProgress.value = nil
            Task { await TripoSREngine.shared.unload() }
            error = "L'iPhone manque de mémoire pour l'IA en ce moment. Réessaie dans un instant, ou utilise la méthode Silhouette."
            method = .silhouette
        }
        .onChange(of: store.state) { startAIIfPossible() }
        .fullScreenCover(isPresented: $showLiDAR) {
            LiDARPhotoView { image, depth in Task { await useLiDARPhoto(image, depth) } }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.package, .folder, .item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { store.importFiles(urls) }
        }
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
        var method: Method
        var aiCount: Int
        var turnsX: Int
        var turnsZ: Int
    }

    private var placeholder: some View {
        VStack(spacing: 18) {
            Spacer()
            if let p = aiProgress.value {
                ProgressView(value: p).tint(Theme.accent).padding(.horizontal, 40)
                Text(p < 0.1 ? "Chargement de l'IA en mémoire…" : p < 0.2 ? "L'IA regarde la photo…" : "L'IA construit le volume… \(Int(p * 100)) %")
                    .foregroundStyle(.secondary)
                Text(p < 0.1 ? "Quelques secondes. Garde l'app ouverte."
                             : "Garde l'app ouverte.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 30)
                Button("Annuler", role: .cancel) { aiTask?.cancel(); aiTask = nil; aiProgress.value = nil; method = .silhouette }
                    .buttonStyle(.glass)
            } else if isWorking {
                ProgressView()
                Text("Détourage et calcul du volume…").foregroundStyle(.secondary)
            } else if subject != nil, method == .ai {
                methodPicker.padding(.horizontal, 24)
                aiModelCard.padding(.horizontal, 24)
            } else {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(Theme.accent)
                Text("Une photo, une figurine").font(.title2.bold())
                Text("Choisis la photo d'un objet ou d'un animal vu de trois quarts, en entier, sur un fond simple. La face cachée est calculée pour toi.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 30)
                if LiDAR.isAvailable {
                    Button {
                        showLiDAR = true
                    } label: {
                        Label("Photo + LiDAR", systemImage: "camera.metering.matrix")
                            .font(.headline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
                    Text("Relief et taille réelle mesurés par le LiDAR").font(.footnote).foregroundStyle(.secondary)
                }
                PhotosPicker(selection: $item, matching: .images) {
                    Label("Choisir une photo", systemImage: "photo")
                        .font(.headline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glass)
                methodPicker.padding(.horizontal, 24).padding(.top, 8)
                if method == .ai, store.state != .ready { aiModelCard.padding(.horizontal, 24) }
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
                methodPicker
                if method == .ai, store.state != .ready { aiModelCard }
                MillimeterSlider("Hauteur", value: $settings.height, in: 30...250, step: 5)
                if let measuredHeight {
                    HStack {
                        Label("Taille réelle mesurée : \(Measure.mm(measuredHeight, decimals: 0))", systemImage: "ruler")
                            .font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Button("Taille réelle") { settings.height = min(max(measuredHeight, 30), 250) }
                            .font(.footnote)
                            .disabled(measuredHeight > 250)
                    }
                }
                if method == .ai {
                    HStack {
                        Button("Relever", systemImage: "rotate.3d") { turnsX = (turnsX + 1) % 4 }
                        Button("Tourner", systemImage: "arrow.clockwise") { turnsZ = (turnsZ + 1) % 4 }
                    }
                    .buttonStyle(.glass)
                } else {
                HStack {
                    Text("Volume").font(.subheadline)
                    Slider(value: $settings.roundness, in: 0.3...1.3, step: 0.05).tint(Theme.accent)
                    Text(settings.roundness < 0.6 ? "plat" : settings.roundness > 1 ? "très rond" : "rond")
                        .font(.subheadline).foregroundStyle(.secondary).frame(width: 70)
                }
                Toggle("Socle pour tenir debout", isOn: $settings.base).tint(Theme.accent)
                }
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
                if method == .ai, let raw = aiRaw {
                    GlassButton("Animer ce modèle", systemImage: "figure.walk.motion") {
                        let painted = Self.oriented(raw, turnsX: turnsX, turnsZ: turnsZ, height: 400)
                        if let url = try? CharacterStore.temporary(painted, name: "Animal", body: .fourLegged) {
                            path.append(Route.bodyModel(url))
                        }
                    }
                }
                if method == .ai {
                    Label("Face cachée imaginée par l'IA sur l'iPhone. Pour une copie exacte, scanne l'objet dans Copier.",
                          systemImage: "info.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                    attribution
                } else {
                    Label("Volume extrapolé à partir de la silhouette. Pour une copie fidèle sous tous les angles, scanne l'objet dans Copier.",
                          systemImage: "info.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .frame(height: 300)
        .background(Theme.surface)
    }

    private var methodPicker: some View {
        Picker("Méthode", selection: $method) {
            ForEach(Method.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private var attribution: some View {
        Text("IA TripoSR (Stability AI et Tripo AI, licence MIT), sur l'iPhone")
            .font(.caption2).foregroundStyle(.secondary)
    }

    /// Téléchargement ou import du modèle d'IA (800 Mo, une seule fois).
    private var aiModelCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Modèle d'IA à installer", systemImage: "cpu").font(.headline)
            switch store.state {
            case .downloading(let p):
                ProgressView(value: p).tint(Theme.accent)
                HStack {
                    Text("\(Int(p * 100)) % de 840 Mo").font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Button("Annuler") { store.cancel() }.font(.footnote)
                }
            case .compiling:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Préparation du modèle pour ton iPhone…").font(.footnote).foregroundStyle(.secondary)
                }
            default:
                Text("Une seule fois : 840 Mo, en Wi-Fi de préférence. Ensuite tout se fait sur l'iPhone, sans connexion.")
                    .font(.footnote).foregroundStyle(.secondary)
                if case .failed(let message) = store.state {
                    Text(message).font(.footnote).foregroundStyle(Theme.warning)
                }
                HStack {
                    Button("Télécharger", systemImage: "arrow.down.circle") { store.download() }
                        .buttonStyle(.glassProminent).tint(Theme.accent)
                    Button("Depuis Fichiers", systemImage: "folder") { showImporter = true }
                        .buttonStyle(.glass)
                }
            }
            attribution
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    private func startAIIfPossible() {
        guard method == .ai, store.state == .ready, aiRaw == nil, aiTask == nil, let cg = photoImage else { return }
        error = nil
        aiProgress.value = 0
        let progressBox = aiProgress
        aiTask = Task {
            defer { aiTask = nil; progressBox.value = nil }
            do {
                let pixels = try await Task.detached(priority: .userInitiated) {
                    try SubjectExtractor.networkInput(from: cg)
                }.value
                try Task.checkCancellation()
                let painted = try await TripoSREngine.shared.reconstruct(pixels: pixels, settings: NeuralFieldSettings()) { p in
                    Task { @MainActor in if progressBox.value != nil { progressBox.value = p } }
                }
                try Task.checkCancellation()
                turnsX = 0
                turnsZ = 0
                aiRaw = painted
            } catch is CancellationError {
            } catch {
                self.error = error.localizedDescription
                method = .silhouette
            }
        }
    }

    /// Pièce de l'IA tournée comme demandé, à la hauteur voulue, posée sur le plateau.
    nonisolated static func oriented(_ raw: PaintedMesh, turnsX: Int, turnsZ: Int, height: Double) -> PaintedMesh {
        raw.mapped { mesh in
            var m = mesh
            for _ in 0..<turnsX { m = m.mapped { Vec3($0.x, -$0.z, $0.y) } }
            for _ in 0..<turnsZ { m = m.mapped { Vec3(-$0.y, $0.x, $0.z) } }
            let h = max(m.size.z, 1e-6)
            return m.scaled(by: height / h).placedOnBed()
        }
    }

    /// Photo prise avec la profondeur du LiDAR : relief de la face visible et taille réelle.
    private func useLiDARPhoto(_ cg: CGImage, _ depth: DepthMap) async {
        isWorking = true
        error = nil
        defer { isWorking = false }
        do {
            photo = UIImage(cgImage: cg)
            photoImage = cg
            aiTask?.cancel()
            aiTask = nil
            aiRaw = nil
            let extracted = try await Task.detached(priority: .userInitiated) {
                try SubjectExtractor.extract(from: cg, depth: depth, resolution: 160)
            }.value
            measuredHeight = extracted.realHeight
            if let h = extracted.realHeight, h >= 30, h <= 250 { settings.height = h }
            subject = extracted
            saved = false
            startAIIfPossible()
        } catch {
            subject = nil
            part = nil
            self.error = error.localizedDescription
        }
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
            photoImage = cg
            measuredHeight = nil
            aiTask?.cancel()
            aiTask = nil
            aiRaw = nil
            subject = try await Task.detached(priority: .userInitiated) {
                try SubjectExtractor.extract(from: cg, resolution: 160)
            }.value
            saved = false
            startAIIfPossible()
        } catch {
            subject = nil
            part = nil
            self.error = error.localizedDescription
        }
    }

    private func rebuild() async {
        guard let subject else { return }
        let s = settings, n = filaments
        if method == .ai {
            guard let raw = aiRaw else { part = nil; return }
            let tx = turnsX, tz = turnsZ
            let result = await Task.detached(priority: .userInitiated) {
                Self.oriented(raw, turnsX: tx, turnsZ: tz, height: s.height).quantized(to: n)
            }.value
            withAnimation(Theme.spring) { part = result }
            saved = false
            return
        }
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
        context.insert(Project(name: "Figurine", mode: .photo, summary: "\(method == .ai ? "IA, " : "")\(part.palette.count) couleurs, h \(Measure.mm(part.mesh.size.z, decimals: 0))", mesh: part.mesh))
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
