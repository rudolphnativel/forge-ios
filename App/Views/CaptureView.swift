import DesignSystem
import RealityKit
import ScanKit
import SwiftUI

/// Scan complet d'une pièce (toutes faces), puis ouverture dans Miroir ou Copier.
struct CaptureView: View {
    let mode: WorkMode
    @Binding var path: NavigationPath

    #if !targetEnvironment(simulator)
    @State private var capture = FullCapture()
    #endif

    var body: some View {
        #if targetEnvironment(simulator)
        ContentUnavailableView("Scan indisponible", systemImage: "camera.metering.unknown",
                               description: Text("Le scan complet fonctionne uniquement sur un iPhone Pro."))
        #else
        content
            .navigationTitle("Scan complet")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(isBusy)
            .onAppear { if capture.phase == .idle { capture.start() } }
            .onDisappear { if isBusy { capture.cancel() } }
            .sensoryFeedback(.success, trigger: capture.passCount)
        #endif
    }

    #if !targetEnvironment(simulator)
    private var isBusy: Bool {
        if case .reconstructing = capture.phase { return true }
        return capture.phase == .finishing
    }

    @ViewBuilder private var content: some View {
        switch capture.phase {
        case .reconstructing(let fraction):
            progress(fraction)
        case .finishing:
            progress(0)
        case .done(let url):
            ContentUnavailableView {
                Label("Pièce scannée", systemImage: "checkmark.seal.fill")
            } description: {
                Text("Le modèle 3D est prêt, à l'échelle réelle.")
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
                Button("Recommencer", systemImage: "arrow.clockwise") { capture.start() }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
            }
        default:
            camera
        }
    }

    private var camera: some View {
        ZStack {
            if let session = capture.session {
                ObjectCaptureView(session: session)
                    .ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }
            VStack(spacing: 12) {
                HintBanner(hint, systemImage: "camera.viewfinder")
                    .animation(Theme.spring, value: hint)
                Spacer()
                controls
            }
            .padding(16)
        }
        .sheet(isPresented: Binding(get: { capture.phase == .passCompleted }, set: { _ in })) {
            passSheet
                .presentationDetents([.medium])
                .interactiveDismissDisabled()
        }
    }

    private var hint: String {
        if let f = capture.feedback { return f }
        switch capture.phase {
        case .preparing: return "Préparation de la caméra…"
        case .ready: return "Pose la pièce sur une table dégagée et vise-la"
        case .detecting: return "Ajuste la boîte autour de la pièce, puis valide"
        case .capturing: return "Tourne lentement autour de la pièce"
        default: return "…"
        }
    }

    @ViewBuilder private var controls: some View {
        switch capture.phase {
        case .ready:
            PrimaryButton("Détecter la pièce", systemImage: "viewfinder") { capture.advance() }
        case .detecting:
            PrimaryButton("Commencer le tour", systemImage: "record.circle") { capture.advance() }
        case .capturing:
            GlassButton("Terminer maintenant", systemImage: "stop.circle") { capture.finish() }
        default:
            EmptyView()
        }
    }

    private var passSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(capture.passCount == 1 ? "Premier tour terminé" : "Tour \(capture.passCount) terminé")
                .font(.title2.bold())
            Text("Pour une pièce complète, retourne-la pour scanner le dessous. Trois tours suffisent en général.")
                .foregroundStyle(.secondary)
            PrimaryButton("J'ai retourné la pièce", systemImage: "arrow.triangle.2.circlepath") { capture.flipped() }
            GlassButton("Encore un tour sans retourner", systemImage: "arrow.clockwise") { capture.anotherPass() }
            GlassButton("Terminer et créer le modèle 3D", systemImage: "cube") { capture.finish() }
        }
        .padding(24)
    }

    private func progress(_ fraction: Double) -> some View {
        VStack(spacing: 18) {
            ProgressView(value: fraction)
                .tint(Theme.accent)
                .frame(maxWidth: 260)
            Text("Reconstruction 3D sur l'iPhone…").font(.headline)
            Text("\(Int(fraction * 100)) % · garde l'app ouverte, cela prend quelques minutes.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }
    #endif
}
