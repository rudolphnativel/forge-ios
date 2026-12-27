import DesignSystem
import GeometryKit
import ScanKit
import SwiftUI

/// Scan du trou : caméra AR plein écran, on touche le bord point par point.
struct ScanEdgeView: View {
    let mode: WorkMode
    @Binding var path: NavigationPath

    @State private var scanner = EdgeScanner()
    @State private var instruction = ""
    @State private var lastTapOK = true
    @State private var tapCount = 0
    @State private var error: String?

    var body: some View {
        ZStack {
            ScanARView(scanner: scanner) { ok in
                lastTapOK = ok
                tapCount += 1
            }
            .ignoresSafeArea()

            VStack(spacing: 12) {
                HStack(alignment: .top) {
                    HintBanner(scanner.hint)
                        .animation(Theme.spring, value: scanner.hint)
                    Spacer()
                    CoverageRing(progress: scanner.coverage)
                }
                Text(scanner.status)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.black.opacity(0.45), in: .capsule)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if scanner.isMeasuring {
                    if let d = scanner.measuredDistance {
                        MeasureBadge("Distance", value: d, tolerance: 2)
                    } else {
                        HintBanner("Mesure : touche deux points", systemImage: "ruler")
                    }
                }
                Spacer()
                if mode == .repair {
                    TextField("Ta consigne : « bouche à ras, bien serré »", text: $instruction, axis: .vertical)
                        .lineLimit(1...3)
                        .padding(14)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                }
                controls
            }
            .padding(16)
        }
        .navigationTitle(mode.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(scanner.isMeasuring ? "Fin de la mesure" : "Mesurer", systemImage: scanner.isMeasuring ? "checkmark" : "ruler") {
                    scanner.toggleMeasuring()
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Saisir les cotes", systemImage: "keyboard") { path.append(Route.manualPlug) }
            }
        }
        .task {
            while !Task.isCancelled {
                scanner.refresh()
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
        .onAppear { ActiveScan.scanner = scanner }
        .sensoryFeedback(trigger: tapCount) { _, _ in lastTapOK ? .impact(weight: .medium) : .error }
        .alert("Impossible de créer la pièce", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button("Annuler le point", systemImage: "arrow.uturn.backward") { scanner.undoLastPoint() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .disabled(scanner.edgePoints.isEmpty)
                Button("Tout effacer", systemImage: "trash") { scanner.clearPoints() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .disabled(scanner.edgePoints.isEmpty)
                Button {
                    finish()
                } label: {
                    Label("Créer la pièce (\(scanner.edgePoints.count))", systemImage: "cube")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .controlSize(.large)
                .disabled(scanner.edgePoints.count < 5)
            }
        }
    }

    private func finish() {
        guard let outline = scanner.holeOutline() else {
            error = "Il faut au moins 5 points autour du bord."
            return
        }
        guard !outline.contour.isSelfIntersecting else {
            error = GeometryError.contourSelfIntersecting.localizedDescription
            return
        }
        path.append(Route.atelier(AtelierSource(
            mode: mode,
            contour: outline.contour,
            planarityError: outline.planarityError,
            plane: outline.plane,
            instruction: instruction
        )))
    }
}

/// Scan en cours, gardé actif pendant le réglage pour l'aperçu de la pièce dans le trou.
@MainActor
enum ActiveScan {
    static weak var scanner: EdgeScanner?
}
