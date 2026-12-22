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
        .task(id: Key(budget: budget, hasResult: result != nil)) { await export() }
    }

    private struct Key: Equatable { var budget: Int; var hasResult: Bool }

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
                MeshPreview(mesh: mesh.mesh, triangleColors: mesh.triangleColors).background(Theme.background)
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
                Text("Décor à l'échelle réelle, en mètres, avec ses couleurs. Le fichier .glb s'ouvre dans Unity, Unreal, Godot ou Blender.")
                    .font(.footnote).foregroundStyle(.secondary)
                if let glbURL {
                    ShareLink(item: glbURL) {
                        Label("Exporter le décor (.glb)", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
                }
                GlassButton("Refaire un scan", systemImage: "arrow.clockwise") {
                    result = nil; light = nil; glbURL = nil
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
        let out = await Task.detached(priority: .userInitiated) { () -> (PaintedMesh, URL?) in
            let reduced = result.welded(tolerance: 1).simplified(targetTriangles: budget)
            let data = MeshExporter.glb(reduced.mesh, vertexColors: reduced.vertexColors(), name: "decor")
            let file = FileManager.default.temporaryDirectory.appending(path: "forge-decor.glb")
            return (reduced, (try? data.write(to: file)) != nil ? file : nil)
        }.value
        withAnimation(Theme.spring) { light = out.0 }
        glbURL = out.1
    }
}
