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
                    path.append(mode == .body ? Route.bodyModel(url) : Route.capturedModel(mode, url))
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
                Text("Session : \(capture.sessionStateText)")
                    .font(.caption2)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.black.opacity(0.45), in: .capsule)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
        case .ready: return mode == .body ? "Vise la personne ou l'animal, en entier" : "Pose la pièce sur une table dégagée et vise-la"
        case .detecting: return mode == .body ? "Ajuste la boîte autour du sujet, puis valide" : "Ajuste la boîte autour de la pièce, puis valide"
        case .capturing: return mode == .body ? "Tourne lentement autour, le sujet ne bouge pas" : "Tourne lentement autour de la pièce"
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
        case .preparing:
            // Si l'état « prêt » n'est pas arrivé, on laisse quand même lancer la détection.
            PrimaryButton("Détecter la pièce", systemImage: "viewfinder") { capture.forceDetect() }
        default:
            EmptyView()
        }
    }

    private var passSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(capture.passCount == 1 ? "Premier tour terminé" : "Tour \(capture.passCount) terminé")
                .font(.title2.bold())
            if mode == .body {
                Text("Fais un deuxième tour un peu plus bas pour bien voir les jambes et le dessous des bras.")
                    .foregroundStyle(.secondary)
            } else {
                Text("Pour une pièce complète, retourne-la pour scanner le dessous. Trois tours suffisent en général.")
                    .foregroundStyle(.secondary)
                PrimaryButton("J'ai retourné la pièce", systemImage: "arrow.triangle.2.circlepath") { capture.flipped() }
            }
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
