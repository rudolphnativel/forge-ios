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
    /// Conseils de préparation, montrés avant le premier tour d'un objet.
    @State private var showTips = true
    /// Scan libre (maillage LiDAR en direct) plutôt que le scan guidé d'Apple.
    @State private var free = false

    var body: some View {
        #if targetEnvironment(simulator)
        ContentUnavailableView("Scan indisponible", systemImage: "camera.metering.unknown",
                               description: Text("Le scan complet fonctionne uniquement sur un iPhone Pro."))
        #else
        Group {
            if free {
                FreeCaptureView(mode: mode, path: $path)
            } else {
                content
            }
        }
            .navigationTitle(free ? "Scan libre" : "Scan complet")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(isBusy)
            // Pour un objet, on choisit d'abord le scan (libre ou guidé) dans la fiche de conseils.
            .onAppear { if mode == .body, capture.phase == .idle { capture.start() } }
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
                Label("Objet scanné", systemImage: "checkmark.seal.fill")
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
        .sheet(isPresented: Binding(get: { mode != .body && showTips && capture.passCount == 0 }, set: { showTips = $0 })) {
            tipsSheet
                .presentationDetents([.large])
                .interactiveDismissDisabled()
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
        case .ready: return mode == .body ? "Vise la personne ou l'animal, en entier" : "Pose l'objet sur une table dégagée et vise-le"
        case .detecting: return mode == .body ? "Ajuste la boîte autour du sujet, puis valide" : "Ajuste la boîte autour de l'objet, puis valide"
        case .capturing: return mode == .body ? "Tourne lentement autour, le sujet ne bouge pas" : "Tourne lentement autour de l'objet"
        default: return "…"
        }
    }

    @ViewBuilder private var controls: some View {
        switch capture.phase {
        case .ready:
            PrimaryButton("Détecter l'objet", systemImage: "viewfinder") { capture.advance() }
        case .detecting:
            PrimaryButton("Commencer le tour", systemImage: "record.circle") { capture.advance() }
        case .capturing:
            GlassButton("Terminer maintenant", systemImage: "stop.circle") { capture.finish() }
        case .preparing:
            // Si l'état « prêt » n'est pas arrivé, on laisse quand même lancer la détection.
            PrimaryButton("Détecter l'objet", systemImage: "viewfinder") { capture.forceDetect() }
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
                GlassButton("Encore un tour sans retourner", systemImage: "arrow.clockwise") { capture.anotherPass() }
            } else if capture.passCount == 1 {
                // Le premier tour est fait à hauteur de l'objet : le dessus et l'intérieur n'ont pas été vus.
                Text("Maintenant, un tour plus haut : penche l'iPhone vers le bas pour bien voir le dessus et l'intérieur (un bol, une boîte, un trou).")
                    .foregroundStyle(.secondary)
                PrimaryButton("Tour par le dessus", systemImage: "arrow.up.and.down.circle") { capture.anotherPass() }
                flipButton
            } else {
                Text("Pour un objet complet, retourne-le pour scanner le dessous. Trois tours suffisent en général.")
                    .foregroundStyle(.secondary)
                flipButton
                GlassButton("Encore un tour sans retourner", systemImage: "arrow.clockwise") { capture.anotherPass() }
            }
            GlassButton("Terminer et créer le modèle 3D", systemImage: "cube") { capture.finish() }
        }
        .padding(24)
    }

    @ViewBuilder private var flipButton: some View {
        if capture.lacksTexture {
            Text("L'objet a peu de motif : une fois retourné, l'iPhone risque de ne pas le reconnaître. Un peu de talc ou de spray mat règle ça.")
                .font(.footnote)
                .foregroundStyle(Theme.accent)
        }
        GlassButton("J'ai retourné l'objet", systemImage: "arrow.triangle.2.circlepath") { capture.flipped() }
    }

    /// Ce qui fait réussir ou rater un scan, à lire avant de commencer.
    private var tipsSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Pour un bon scan").font(.title2.bold())
                tip("sun.max", "Bonne lumière, sans ombre forte ni reflet.")
                tip("square.grid.3x3", "Pose l'objet sur un fond avec du motif : une feuille de journal, une planche. Pas sur une surface noire ou brillante.")
                tip("drop", "Objet transparent, translucide, brillant ou tout uni : passe un peu de talc, de shampoing sec ou de spray mat. Ça s'essuie après.")
                tip("arrow.triangle.2.circlepath", "Fais un tour à hauteur de l'objet, puis un tour par le dessus pour voir l'intérieur.")
                tip("tortoise", "Bouge lentement, l'iPhone à 30 à 50 cm.")
                PrimaryButton("Scan libre", systemImage: "circle.dotted.circle") {
                    showTips = false
                    free = true
                }
                .padding(.top, 6)
                Text("Tu tournes comme tu veux, tu vois le maillage se dessiner et les angles qui manquent.")
                    .font(.footnote).foregroundStyle(.secondary)
                GlassButton("Scan guidé", systemImage: "camera.viewfinder") {
                    showTips = false
                    if capture.phase == .idle { capture.start() }
                }
                Text("L'iPhone te guide sur un tour, puis un tour par le dessus.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(24)
        }
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.accent)
        }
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
