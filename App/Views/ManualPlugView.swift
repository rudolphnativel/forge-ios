import DesignSystem
import GeometryKit
import SwiftUI

/// Saisie des cotes au pied à coulisse : la voie la plus précise pour un trou simple.
struct ManualPlugView: View {
    @Binding var path: NavigationPath

    enum HoleShape: String, CaseIterable, Identifiable {
        case round = "Rond", oval = "Ovale", rectangle = "Rectangle"
        var id: String { rawValue }
    }

    @State private var shape: HoleShape = .round
    @State private var width = 20.0
    @State private var height = 12.0
    @State private var corner = 2.0

    var body: some View {
        Form {
            Section {
                Picker("Forme du trou", selection: $shape) {
                    ForEach(HoleShape.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("Mesure le trou au pied à coulisse : le bouchon est calculé avec un jeu réglable à l'étape suivante.")
            }

            Section { ImprintGuide() }

            Section("Cotes du trou") {
                field(shape == .round ? "Diamètre" : "Largeur", value: $width)
                if shape != .round { field("Hauteur", value: $height) }
                if shape == .rectangle { field("Rayon des coins", value: $corner) }
            }

            Section {
                Button {
                    path.append(Route.atelier(AtelierSource(mode: .fill, contour: contour, planarityError: nil)))
                } label: {
                    Label("Créer le bouchon", systemImage: "cube").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .disabled(width < 3)
            }
            .listRowBackground(Color.clear)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Cotes du trou")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var contour: Contour {
        switch shape {
        case .round: .circle(diameter: width, segments: PlugBuilder.resolution)
        case .oval: .ellipse(width: width, height: height, segments: PlugBuilder.resolution)
        case .rectangle: .roundedRectangle(width: width, height: height, cornerRadius: corner)
        }
    }

    private func field(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
            Text("mm").foregroundStyle(.secondary)
        }
    }
}
