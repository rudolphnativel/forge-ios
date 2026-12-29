import DesignSystem
import GeometryKit
import SwiftUI

/// Maquette imprimable (F-32) : un morceau par niveau et un toit amovible, à l'échelle choisie.
struct HouseModelSheet: View {
    let building: Building
    @State private var scale = 100.0
    @State private var part = 0   // 0…n-1 : niveaux ; n : toit
    @State private var showExport = false
    @State private var refused = false

    private var mesh: Mesh {
        let levels = building.levels
        return part < levels.count ? building.model(level: levels[part], scale: scale) : building.roof(scale: scale)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                MeshPreview(mesh: mesh, autoRotate: true).frame(height: 280)
                Picker("Échelle", selection: $scale) {
                    Text("1/50").tag(50.0); Text("1/100").tag(100.0); Text("1/200").tag(200.0)
                }
                .pickerStyle(.segmented)
                Picker("Morceau", selection: $part) {
                    ForEach(Array(building.levels.enumerated()), id: \.offset) { i, l in Text(Building.levelName(l)).tag(i) }
                    Text("Toit").tag(building.levels.count)
                }
                .pickerStyle(.menu)
                let s = mesh.size
                HStack {
                    MeasureBadge("Long.", value: s.x)
                    MeasureBadge("Larg.", value: s.y)
                    MeasureBadge("Haut.", value: s.z)
                }
                if building.wallsThickened(scale: scale) {
                    Label("Murs épaissis à 1,2 mm pour que l'imprimante les dessine.", systemImage: "info.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if max(s.x, s.y) > 250 {
                    Label("Plus grand qu'un plateau courant (25 cm) : choisis une échelle plus petite.", systemImage: "exclamationmark.triangle")
                        .font(.footnote).foregroundStyle(Theme.accent)
                }
                Text("Imprime chaque niveau à part et empile-les ; le toit s'imprime à plat. Portes et fenêtres sont percées dans les murs.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Spacer()
                PrimaryButton("Exporter ce morceau", systemImage: "square.and.arrow.up") {
                    Task { if await HouseExportLock.unlock() { showExport = true } else { refused = true } }
                }
            }
            .padding(20)
            .navigationTitle("Maquette")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Export annulé", isPresented: $refused) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Il faut Face ID ou le code de l'iPhone pour exporter un document de ta maison.")
            }
            .sheet(isPresented: $showExport) {
                ExportPanel(mesh: mesh, name: "\(building.name) 1-\(Int(scale))").presentationDetents([.medium, .large])
            }
        }
    }
}
