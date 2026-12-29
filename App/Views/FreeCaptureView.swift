#if !targetEnvironment(simulator)
import DesignSystem
import GeometryKit
import ScanKit
import SwiftUI

/// Scan libre d'un objet : maillage LiDAR en direct, dôme des angles vus, recalcul sur l'iPhone.
struct FreeCaptureView: View {
    let mode: WorkMode
    @Binding var path: NavigationPath
    @State private var scanner = FreeScanner()
    @State private var askFinish = false
    @AppStorage("scan.garderEssai") private var keepTake = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch scanner.phase {
            case .reconstructing(let fraction):
                progress(fraction)
            case .done(let url):
                ContentUnavailableView {
                    Label("Objet scanné", systemImage: "checkmark.seal.fill")
                } description: {
                    VStack(spacing: 8) {
                        Text(scanner.usedLidarOnly
                             ? "Les photos n'ont pas suffi : le modèle vient du LiDAR seul, moins fin mais à l'échelle réelle."
                             : "Le modèle 3D est prêt, à l'échelle réelle.")
                        if let kept = scanner.keptTake {
                            Text("Essai gardé dans Fichiers › Forge › Essais › \(kept.lastPathComponent)").font(.footnote)
                        }
                        if let c = scanner.finalCoverage {
                            Text("Note du scan : \(c.score) / 100").font(.headline)
                            ForEach(c.weaknesses, id: \.self) { w in
                                Label(w, systemImage: "exclamationmark.circle").font(.footnote)
                            }
                        }
                    }
                } actions: {
                    Button("Ouvrir dans \(mode.title)", systemImage: mode.systemImage) {
                        path.append(Route.capturedModel(mode, url))
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
                }
                .background(Theme.background.ignoresSafeArea())
            case .failed(let message):
                ContentUnavailableView {
                    Label("Le scan n'a pas abouti", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Relancer le calcul", systemImage: "arrow.clockwise") { scanner.retry() }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.accent)
                    Button("Refaire le scan", systemImage: "camera.viewfinder") { scanner.restart() }
                        .buttonStyle(.glass)
                }
            default:
                camera
            }
        }
        .onDisappear { scanner.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { scanner.pause(reason: "app en arrière-plan") }
        }
        .onAppear { scanner.keepTake = keepTake }
        .onChange(of: keepTake) { _, v in scanner.keepTake = v }
        .confirmationDialog("Il manque encore des vues", isPresented: $askFinish, titleVisibility: .visible) {
            Button("Continuer le tour", role: .cancel) {}
            Button("Terminer quand même") { scanner.finish() }
        } message: {
            Text(scanner.missing.joined(separator: "\n"))
        }
    }

    private var camera: some View {
        ZStack {
            FreeScanView(scanner: scanner)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                HintBanner(scanner.hint, systemImage: "circle.dotted.circle")
                    .animation(Theme.spring, value: scanner.hint)
                if let coverage = scanner.coverage {
                    coverageCard(coverage)
                }
                Spacer()
                controls
            }
            .padding(16)
        }
    }

    private func coverageCard(_ c: ScanCoverage) -> some View {
        HStack(spacing: 14) {
            ProgressView(value: c.fraction)
                .tint(Theme.accent)
            Text("\(Int(c.fraction * 100)) %")
                .font(.headline.monospacedDigit())
            Label(c.hasTopView ? "Dessus vu" : "Dessus à voir",
                  systemImage: c.hasTopView ? "checkmark.circle.fill" : "arrow.down.circle")
                .font(.caption)
                .foregroundStyle(c.hasTopView ? Theme.accent : .secondary)
            Text("\(scanner.photoCount) photos")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }

    @ViewBuilder private var controls: some View {
        switch scanner.phase {
        case .aiming:
            VStack(alignment: .leading, spacing: 8) {
                Text("Touche l'objet à l'écran : le LiDAR le mesure et pose une boîte autour.")
                    .font(.subheadline)
                Toggle("Garder cet essai (dans Fichiers)", isOn: $keepTake)
                    .tint(Theme.accent)
                    .font(.footnote)
            }
            .padding(14)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
        case .scanning:
            HStack(spacing: 12) {
                GlassButton("Reprendre", systemImage: "arrow.counterclockwise") { scanner.restart() }
                PrimaryButton("Terminer", systemImage: "cube") {
                    if scanner.coverage?.isEnough == true, scanner.canFinish {
                        scanner.finish()
                    } else {
                        askFinish = true
                    }
                }
            }
        case .interrupted:
            PrimaryButton("Reprendre le tour", systemImage: "play.circle") { scanner.resume() }
        default:
            EmptyView()
        }
    }

    private func progress(_ fraction: Double) -> some View {
        VStack(spacing: 18) {
            ProgressView(value: fraction)
                .tint(Theme.accent)
                .frame(maxWidth: 260)
            Text("Recalcul 3D sur l'iPhone…").font(.headline)
            Text("\(Int(fraction * 100)) % · garde l'app ouverte, cela prend quelques minutes.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }
}
#endif
