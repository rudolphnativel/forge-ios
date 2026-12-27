import DesignSystem
import GeometryKit
import SwiftUI

/// Mon atelier (F-16) : l'imprimante, la matière, le jeu appris et la plaque test.
struct WorkshopView: View {
    @State private var workshop = Workshop.current
    @State private var showPlate = false

    var body: some View {
        Form {
            Section("Mon imprimante") {
                TextField("Nom (par exemple Bambu Lab A1)", text: $workshop.printer)
                    .submitLabel(.done)
            }
            Section {
                Picker("Matière habituelle", selection: $workshop.material) {
                    ForEach(PrintMaterial.allCases) { Text($0.rawValue).tag($0) }
                }
                Text(workshop.material.advice).font(.subheadline).foregroundStyle(.secondary)
            } header: {
                Text("Matière")
            }
            Section {
                LabeledContent("Jeu de départ", value: Measure.mm(workshop.startingClearance(for: workshop.material), decimals: 2))
                let n = workshop.successes[workshop.material.rawValue]?.count ?? 0
                LabeledContent("Pièces réussies retenues", value: "\(n)")
                Picker("Résultat de la plaque test", selection: plateBinding) {
                    Text("Pas encore faite").tag(Double?.none)
                    ForEach(TestPlate.clearances, id: \.self) { c in
                        Text("\(Int((c * 10).rounded())) plot(s) : \(Measure.mm(c, decimals: 1))").tag(Double?.some(c))
                    }
                }
            } header: {
                Text("Jeu appris pour \(workshop.material.rawValue)")
            } footer: {
                Text("Chaque « Pile » dans « Ça rentre ? » affine ce jeu. La plaque test donne le point de départ le plus sûr.")
            }
            Section {
                Button("Voir et imprimer la plaque test", systemImage: "square.grid.2x2") { showPlate = true }
            } footer: {
                Text(TestPlate.instructions)
            }
        }
        .navigationTitle("Mon atelier")
        .onChange(of: workshop) { _, new in Workshop.current = new }
        .sheet(isPresented: $showPlate) { TestPlateView() }
    }

    private var plateBinding: Binding<Double?> {
        Binding(
            get: { workshop.testPlateClearance[workshop.material.rawValue] },
            set: { workshop.testPlateClearance[workshop.material.rawValue] = $0 }
        )
    }
}

/// Aperçu et export de la plaque test d'ajustement.
struct TestPlateView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showExport = false
    private let plate = TestPlate.build()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                MeshPreview(mesh: plate, autoRotate: true)
                Text(TestPlate.instructions).font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 20)
                PrimaryButton("Exporter la plaque test", systemImage: "square.and.arrow.up") { showExport = true }
                    .padding(.horizontal, 20).padding(.bottom, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Plaque test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .sheet(isPresented: $showExport) {
                ExportPanel(mesh: plate, name: "plaque-test-jeu").presentationDetents([.medium, .large])
            }
        }
    }
}
