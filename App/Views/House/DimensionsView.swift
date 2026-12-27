import DesignSystem
import GeometryKit
import SwiftUI

/// Vérifier les cotes (F-30) : une cote par écran, gros chiffres, valeur scannée pré-remplie.
struct DimensionsView: View {
    @Binding var building: Building
    let onChange: () -> Void
    @State private var index = 0
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let dims = building.dimensions
        VStack(spacing: 20) {
            Text("\(building.confirmedCount) cotes sur \(dims.count) vérifiées")
                .font(.subheadline).foregroundStyle(.secondary)
            if dims.indices.contains(index) {
                let d = dims[index]
                Text(d.label).font(.title3.bold()).multilineTextAlignment(.center)
                Text("Scanné : \(meters(d.scanned))").foregroundStyle(.secondary)
                TextField("en mètres", text: $text)
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundStyle(d.isMeasured ? Color.primary : Color.secondary)
                    .multilineTextAlignment(.center)
                    .keyboardType(.decimalPad)
                    .focused($focused)
                Text("Tape la mesure du mètre ou du télémètre, en mètres (ex. 2,45).")
                    .font(.footnote).foregroundStyle(.secondary)
                if d.isSuspicious {
                    Label("Écart de \(Int((d.gap / 10).rounded())) cm avec le scan : vérifie la mesure.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.accent)
                }
                HStack {
                    Button("Précédente") { move(-1) }.buttonStyle(.glass).disabled(index == 0)
                    Spacer()
                    Button("Garder le scan") { keep(d) }.buttonStyle(.glass)
                }
                PrimaryButton(index == dims.count - 1 ? "Valider" : "Valider et suivante", systemImage: "checkmark") { confirm(d) }
            }
            Spacer()
        }
        .padding(20)
        .navigationTitle("Cotes")
        .onAppear { load() }
    }

    private func meters(_ mm: Double) -> String {
        String(format: "%.2f m", mm / 1000).replacingOccurrences(of: ".", with: ",")
    }

    private func load() {
        let dims = building.dimensions
        guard dims.indices.contains(index) else { return }
        text = String(format: "%.2f", dims[index].value / 1000).replacingOccurrences(of: ".", with: ",")
    }

    private func move(_ step: Int) {
        index = min(max(index + step, 0), building.dimensions.count - 1)
        load()
    }

    private func keep(_ d: HouseDimension) {
        building.confirm(d.id, value: d.value)
        onChange()
        move(1)
    }

    private func confirm(_ d: HouseDimension) {
        let normalized = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let m = Double(normalized), m > 0 else { return }
        // Au-dessus de 50, on suppose des centimètres ou des millimètres.
        let mm = m > 1000 ? m : (m > 50 ? m * 10 : m * 1000)
        building.confirm(d.id, value: mm)
        onChange()
        let updated = building.dimensions.first { $0.id == d.id }
        if updated?.isSuspicious == true { return }   // on laisse l'alerte à l'écran
        move(1)
    }
}
