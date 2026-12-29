#if !targetEnvironment(simulator)
import DesignSystem
import GeometryKit
import ScanKit
import SwiftUI

/// Scan libre d'un objet : filet de la pièce en direct, feu vert, dôme des angles vus, recalcul sur l'iPhone.
struct FreeCaptureView: View {
    let mode: WorkMode
    @Binding var path: NavigationPath
    @State private var scanner = FreeScanner()
    @State private var askFinish = false
    @State private var seeDismissed = false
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
                        if let s = scanner.finalSurface {
                            Text("Surface vue par le laser : \(s.score) %").font(.subheadline)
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
        .onChange(of: scanner.seeVerdict) { _, v in if v == nil { seeDismissed = false } }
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
                if scanner.phase == .scanning {
                    if let verdict = scanner.seeVerdict, !seeDismissed {
                        seeCard(verdict)
                    } else if scanner.hollow == nil, scanner.seeVerdict != nil {
                        hollowCard
                    }
                }
                Spacer()
                controls
            }
            .padding(16)
        }
    }

    private func coverageCard(_ c: ScanCoverage) -> some View {
        // La part vue se compte sur la surface de la pièce dès que le filet existe.
        let fraction = scanner.surfaceCoverage.map { Double($0.score) / 100 } ?? c.fraction
        let top = scanner.surfaceCoverage?.topSeen ?? c.hasTopView
        return HStack(spacing: 14) {
            ProgressView(value: fraction)
                .tint(Theme.accent)
            Text("\(Int(fraction * 100)) %")
                .font(.headline.monospacedDigit())
            Label(top ? "Dessus vu" : "Dessus à voir",
                  systemImage: top ? "checkmark.circle.fill" : "arrow.down.circle")
                .font(.caption)
                .foregroundStyle(top ? Theme.accent : .secondary)
            Text("\(scanner.photoCount) photos")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }

    /// Feu vert : « Je la vois bien / mal / pas », la cause et le remède. Jamais bloquant.
    private func seeCard(_ verdict: SeeCheck.Verdict) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(verdict.title, systemImage: verdict == .good ? "checkmark.circle.fill"
                                             : (verdict == .poor ? "exclamationmark.circle.fill" : "eye.slash.fill"))
                .font(.headline)
                .foregroundStyle(verdict == .good ? Color.green : (verdict == .poor ? Theme.accent : Color.red))
            if let cause = scanner.seeCause { Text(cause).font(.subheadline) }
            if let remedy = verdict.remedy { Text(remedy).font(.footnote).foregroundStyle(.secondary) }
            HStack {
                if verdict != .good {
                    Button("Refaire le toucher", systemImage: "hand.tap") {
                        seeDismissed = false
                        scanner.restart()
                    }
                    .buttonStyle(.glass)
                }
                Button(verdict == .good ? "OK" : "Continuer quand même") { seeDismissed = true }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
            }
            .font(.footnote)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .task(id: verdict) {
            // Le bon verdict s'efface seul.
            guard verdict == .good else { return }
            try? await Task.sleep(for: .seconds(3))
            seeDismissed = true
        }
    }

    /// « Ta pièce est creuse · pleine · je ne sais pas » : d'un toucher.
    private var hollowCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ta pièce est…").font(.subheadline)
            HStack(spacing: 8) {
                ForEach(FreeScanner.Hollow.allCases, id: \.self) { answer in
                    Button(answer.title) { scanner.setHollow(answer) }
                        .buttonStyle(.glass)
                        .font(.footnote)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    @ViewBuilder private var controls: some View {
        switch scanner.phase {
        case .aiming:
            VStack(alignment: .leading, spacing: 8) {
                Text("Touche l'objet à l'écran : le LiDAR le mesure et pose une boîte autour.")
                    .font(.subheadline)
                Text("Pendant le tour : passe au-dessus à 30 cm, et regarde dedans si elle est creuse.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
