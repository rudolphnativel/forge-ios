import DesignSystem
import GeometryKit
import ScanKit
import SwiftUI

/// Décor pour jeu vidéo : on balaie une pièce, un garage ou un objet avec le LiDAR,
/// puis on exporte un décor coloré et allégé au format .glb.
struct SceneScanView: View {
    @State private var scanner = SpaceScanner()
    @State private var result: PaintedMesh?
    @State private var isBuilding = false
    @State private var budget = 100_000
    @State private var light: PaintedMesh?
    @State private var glbURL: URL?
    /// Personnages posés dans le décor : position au sol (mm, repère du décor).
    @State private var placed: [PlacedCharacter] = []
    @State private var saved: [SavedCharacter] = []
    @State private var choosing = false
    @State private var pending: SavedCharacter?

    struct PlacedCharacter: Identifiable {
        let id = UUID()
        var character: SavedCharacter
        var position: Vec3
    }

    var body: some View {
        Group {
            if let light {
                resultView(light)
            } else {
                scanView
            }
        }
        .navigationTitle(WorkMode.scene.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Key(budget: budget, hasResult: result != nil, placed: placed.map(\.id))) { await export() }
        .sheet(isPresented: $choosing) { chooser.presentationDetents([.medium]) }
    }

    private struct Key: Equatable { var budget: Int; var hasResult: Bool; var placed: [UUID] }

    private var chooser: some View {
        NavigationStack {
            List {
                if saved.isEmpty {
                    Text("Aucun personnage gardé. Scanne une personne ou un animal dans « Personne ou animal », choisis Animer puis « Garder pour un décor ».")
                        .foregroundStyle(.secondary)
                }
                ForEach(saved) { c in
                    Button {
                        pending = c
                        choosing = false
                    } label: {
                        Label("\(c.name) · \(Measure.mm(c.mesh.size.z, decimals: 0))",
                              systemImage: c.body == .human ? "figure.stand" : "pawprint")
                    }
                }
            }
            .navigationTitle("Ajouter un personnage")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// Décor et personnages réunis pour l'aperçu.
    private func previewMesh(_ decor: PaintedMesh) -> PaintedMesh {
        var mesh = decor.mesh
        var colors = decor.triangleColors
        for p in placed {
            let m = Self.standing(p.character.painted, at: p.position)
            mesh.append(m.mesh)
            colors += m.triangleColors
        }
        return PaintedMesh(mesh: mesh, triangleColors: colors)
    }

    /// Personnage posé debout, centré sur le point touché.
    nonisolated static func standing(_ painted: PaintedMesh, at point: Vec3) -> PaintedMesh {
        painted.mapped { m in
            guard let b = m.bounds else { return m }
            return m.translated(by: Vec3(point.x - (b.min.x + b.max.x) / 2, point.y - (b.min.y + b.max.y) / 2, point.z - b.min.z))
        }
    }

    private var scanView: some View {
        ZStack {
            SpaceScanView(scanner: scanner).ignoresSafeArea()
            VStack(spacing: 12) {
                HintBanner(isBuilding ? "Calcul des couleurs du décor…"
                           : "Balaye lentement murs, sol, plafond et objets. Les zones couvertes se dessinent.",
                           systemImage: "camera.viewfinder")
                Spacer()
                Text("\(scanner.keyframeCount) vues · \(scanner.triangleCount.formatted()) triangles")
                    .font(.footnote.monospacedDigit())
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
                PrimaryButton(isBuilding ? "Calcul en cours…" : "Terminer le scan", systemImage: "checkmark.circle") {
                    Task { await finish() }
                }
                .disabled(isBuilding || scanner.triangleCount == 0)
            }
            .padding(16)
        }
    }

    private func resultView(_ mesh: PaintedMesh) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                let shown = previewMesh(mesh)
                MeshPreview(mesh: shown.mesh, triangleColors: shown.triangleColors, onTap: { point, normal in
                    // On pose sur une surface tournée vers le haut (sol, table).
                    guard let c = pending, normal.z > 0.6 else { return }
                    placed.append(PlacedCharacter(character: c, position: point))
                    pending = nil
                })
                .background(Theme.background)
                HStack {
                    MeasureBadge("L", value: mesh.mesh.size.x)
                    MeasureBadge("l", value: mesh.mesh.size.y)
                    MeasureBadge("h", value: mesh.mesh.size.z)
                }
                .padding(.top, 8)
            }
            VStack(alignment: .leading, spacing: 14) {
                Picker("Détail", selection: $budget) {
                    Text("Léger").tag(25_000)
                    Text("Moyen").tag(100_000)
                    Text("Fin").tag(300_000)
                }
                .pickerStyle(.segmented)
                if let pending {
                    HintBanner("Touche le sol du décor pour poser \(pending.name).", systemImage: "hand.tap")
                } else {
                    HStack {
                        GlassButton("Ajouter un personnage", systemImage: "person.crop.square.badge.plus") {
                            saved = CharacterStore.all()
                            choosing = true
                        }
                        if !placed.isEmpty {
                            Button("Retirer", systemImage: "arrow.uturn.backward") { placed.removeLast() }
                                .buttonStyle(.glass)
                        }
                    }
                }
                Text(placed.isEmpty
                     ? "Décor à l'échelle réelle, en mètres, avec ses couleurs. Le fichier .glb s'ouvre dans Unity, Unreal, Godot ou Blender."
                     : "\(placed.count) personnage(s) dans le décor, avec squelette et animations (repos, marche…). Une seule scène .glb pour ton moteur de jeu.")
                    .font(.footnote).foregroundStyle(.secondary)
                if let glbURL {
                    ShareLink(item: glbURL) {
                        Label(placed.isEmpty ? "Exporter le décor (.glb)" : "Exporter la scène (.glb)",
                              systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
                }
                GlassButton("Refaire un scan", systemImage: "arrow.clockwise") {
                    result = nil; light = nil; glbURL = nil; placed = []
                    scanner.start()
                }
            }
            .padding(20)
            .background(Theme.surface)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private func finish() async {
        isBuilding = true
        defer { isBuilding = false }
        guard let painted = await scanner.capture() else { return }
        scanner.stop()
        result = painted
    }

    private func export() async {
        guard let result else { return }
        let budget = self.budget
        let characters = placed.map { ($0.character, $0.position) }
        let out = await Task.detached(priority: .userInitiated) { () -> (PaintedMesh, URL?) in
            let reduced = result.welded(tolerance: 1).simplified(targetTriangles: budget)
            var items = [SceneItem(name: "decor", mesh: reduced.mesh, vertexColors: reduced.vertexColors())]
            for (k, (c, position)) in characters.enumerated() {
                let standing = Self.standing(c.painted, at: position)
                items.append(SceneItem.character(name: "\(c.name.replacingOccurrences(of: " ", with: "_"))_\(k + 1)",
                                                 painted: standing, body: c.body))
            }
            let data = MeshExporter.glbScene(items)
            let file = FileManager.default.temporaryDirectory.appending(path: characters.isEmpty ? "forge-decor.glb" : "forge-scene.glb")
            return (reduced, (try? data.write(to: file)) != nil ? file : nil)
        }.value
        withAnimation(Theme.spring) { light = out.0 }
        glbURL = out.1
    }
}
