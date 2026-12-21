import DesignSystem
import GeometryKit
import ScanKit
import SwiftUI

/// Relevé du contour de l'emplacement vide (mode Miroir) : on touche son bord, point par point.
struct OpeningScanView: View {
    /// Contour de l'emplacement et formes repérées dedans (trous, vis, fentes).
    let onDone: (HoleOutline, [DetectedFeature]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var scanner = EdgeScanner()
    @State private var taps = 0

    var body: some View {
        ZStack {
            ScanARView(scanner: scanner) { _ in taps += 1 }
                .ignoresSafeArea()
            VStack(spacing: 12) {
                HStack(alignment: .top) {
                    HintBanner(scanner.edgePoints.count < 6
                               ? "Touche le bord de l'emplacement vide, tout autour (\(scanner.edgePoints.count) points)"
                               : "Vise l'emplacement de face, puis valide : je cherche les trous et les vis",
                               systemImage: "scope")
                    Spacer()
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .controlSize(.large)
                }
                Spacer()
                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        Button("Annuler le point", systemImage: "arrow.uturn.backward") { scanner.undoLastPoint() }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glass)
                            .controlSize(.large)
                            .disabled(scanner.edgePoints.isEmpty)
                        Button {
                            if let outline = scanner.holeOutline() {
                                #if targetEnvironment(simulator)
                                let features: [DetectedFeature] = []
                                #else
                                let features = FixtureDetector.detect(in: scanner, plane: outline.plane, opening: outline.contour)
                                #endif
                                onDone(outline, features)
                                dismiss()
                            }
                        } label: {
                            Label("Valider le contour (\(scanner.edgePoints.count))", systemImage: "checkmark")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.accent)
                        .controlSize(.large)
                        .disabled(scanner.edgePoints.count < 6)
                    }
                }
            }
            .padding(16)
        }
        .task {
            while !Task.isCancelled {
                scanner.refresh()
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: taps)
    }
}
