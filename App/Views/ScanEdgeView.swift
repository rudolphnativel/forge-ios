import DesignSystem
import GeometryKit
import ScanKit
import SwiftUI

/// Scan du trou : caméra AR plein écran. Le bord visé est proposé ; on le garde, on tire ses points, ou on le touche point par point.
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
            .overlay { aim }
            .overlay { loupe }
            .ignoresSafeArea()

            VStack(spacing: 12) {
                HStack(alignment: .top) {
                    HintBanner(scanner.hint)
                        .animation(Theme.spring, value: scanner.hint)
                    Spacer()
                    CoverageRing(progress: scanner.coverage)
                }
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
                if let text = scanner.outlineText {
                    VStack(spacing: 2) {
                        Text(text).font(.headline)
                        Text("Forme seulement : mesure une cote avant d'imprimer")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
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
        .onAppear {
            scanner.assistsEdge = true
            ActiveScan.scanner = scanner
        }
        .sensoryFeedback(.success, trigger: scanner.hasProposal) { _, found in found }
        .sensoryFeedback(.selection, trigger: scanner.loupe?.isSnapped) { _, snapped in snapped == true }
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
                if scanner.hasProposal {
                    mainButton("Garder ce bord", systemImage: "checkmark") { scanner.acceptProposal() }
                } else {
                    mainButton(scanner.hasAcceptedOutline ? "Créer la pièce" : "Créer la pièce (\(scanner.edgePoints.count))",
                               systemImage: "cube", action: finish)
                        .disabled(scanner.edgePoints.count < 5)
                }
            }
        }
    }

    private func mainButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.accent)
        .controlSize(.large)
    }

    /// Repère au centre de l'écran : c'est là que le trou est cherché.
    @ViewBuilder private var aim: some View {
        if scanner.edgePoints.isEmpty, !scanner.isMeasuring {
            Image(systemName: "plus")
                .font(.title2.weight(.light))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Loupe posée au-dessus du doigt pendant qu'on tire un point.
    @ViewBuilder private var loupe: some View {
        if let l = scanner.loupe {
            let size = 130.0, zoom = size / l.span
            GeometryReader { screen in
                Image(decorative: l.image, scale: 1)
                    .resizable()
                    .overlay {
                        Circle()
                            .fill(Theme.accent)
                            .stroke(.white, lineWidth: 2)
                            .frame(width: 14, height: 14)
                            .offset(x: l.offset.width * zoom, y: l.offset.height * zoom)
                    }
                    .frame(width: size, height: size)
                    .clipShape(.circle)
                    .overlay { Circle().stroke(l.isSnapped ? Theme.accent : .white, lineWidth: 4) }
                    .shadow(radius: 8)
                    .position(x: min(max(l.finger.x, size / 2 + 8), screen.size.width - size / 2 - 8),
                              // Près du haut de l'écran, la loupe passe sous le doigt.
                              y: l.finger.y > size * 2 ? l.finger.y - size : l.finger.y + size)
            }
            .allowsHitTesting(false)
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
            shapeOnly: true,
            instruction: instruction
        )))
    }
}

/// Scan en cours, gardé actif pendant le réglage pour l'aperçu de la pièce dans le trou.
@MainActor
enum ActiveScan {
    static weak var scanner: EdgeScanner?
}
