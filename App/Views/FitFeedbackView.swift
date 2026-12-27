import DesignSystem
import GeometryKit
import SwiftData
import StoreKit
import SwiftUI

/// « Ça rentre ? » (F-17) : après impression, on dit comment la pièce s'emboîte et Forge
/// crée la version corrigée, sans jamais écraser la précédente. Corriger ne coûte rien.
struct FitFeedbackView: View {
    let project: Project
    @Environment(\.dismiss) private var dismiss
    @State private var result: FitAdjustment?
    @State private var error: String?
    @State private var showExport = false
    @State private var newMesh: Mesh?
    @State private var showRub = false
    @Environment(\.requestReview) private var requestReview
    /// L'avis n'est demandé qu'après un « Pile », et au plus une fois tous les 60 jours (F-45).
    @AppStorage("dernierAvisDemande") private var lastReviewAsked: Double = 0

    private let mainChoices: [FitFeedback] = [.tooTight, .perfect, .tooLoose]
    private let otherChoices: [FitFeedback] = [.clipLoose, .brokeLayers, .brokeElsewhere]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Tu as imprimé la version \(project.currentVersion.number). Comment entre-t-elle ?")
                        .font(.title3.bold())

                    if let r = result {
                        outcome(r)
                    } else {
                        HStack(spacing: 10) {
                            ForEach(mainChoices, id: \.self) { f in
                                Button { choose(f) } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: icon(f)).font(.title)
                                        Text(f.label).font(.headline)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 88)
                                }
                                .buttonStyle(.glass)
                                .tint(f == .perfect ? Theme.success : Theme.accent)
                            }
                        }
                        Button { showRub = true } label: {
                            Label("Ça frotte à un endroit : montre où", systemImage: "pencil.tip")
                                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        }
                        .buttonStyle(.glass)
                        Text("Autre souci").font(.headline).padding(.top, 6)
                        ForEach(otherChoices, id: \.self) { f in
                            Button { choose(f) } label: {
                                Label(f.label, systemImage: icon(f))
                                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                            }
                            .buttonStyle(.glass)
                        }
                    }
                    if let e = error {
                        Label(e, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                    }
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Ça rentre ?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .sheet(isPresented: $showRub) {
                if let c = project.contour {
                    RubSpotView(contour: c) { spot in relieve(at: spot) }
                }
            }
            .sheet(isPresented: $showExport) {
                if let m = newMesh {
                    ExportPanel(mesh: m, name: project.fileName,
                                recipe: project.plugSettings.map { Recipe.code(version: project.currentVersion.number, clearance: $0.clearance) }).presentationDetents([.medium, .large])
                }
            }
        }
    }

    @ViewBuilder private func outcome(_ r: FitAdjustment) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Label(r.message, systemImage: r.needsMeasurement ? "ruler" : "checkmark.circle.fill")
                    .foregroundStyle(r.needsMeasurement ? Theme.warning : Theme.success)
                if let advice = r.printAdvice {
                    Label(advice, systemImage: "printer").font(.subheadline).foregroundStyle(.secondary)
                }
                if newMesh != nil {
                    Text("Version \(project.currentVersion.number) enregistrée. L'ancienne reste dans l'historique.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        if project.versions.last?.feedback == .perfect {
            ShareLink(item: shareText,
                      subject: Text("Une pièce faite avec Forge"),
                      preview: SharePreview(project.name)) {
                Label("Partager cette réussite", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.glass)
        }
        if newMesh != nil {
            PrimaryButton("Exporter la version \(project.currentVersion.number)", systemImage: "square.and.arrow.up") { showExport = true }
        }
        if r.needsMeasurement {
            Text("Ouvre la saisie au pied à coulisse depuis « Fabriquer » › Combler, avec la cote mesurée.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func icon(_ f: FitFeedback) -> String {
        switch f {
        case .tooTight: "arrow.down.right.and.arrow.up.left"
        case .perfect: "checkmark.circle"
        case .tooLoose: "arrow.up.left.and.arrow.down.right"
        case .clipLoose: "paperclip"
        case .brokeLayers: "square.stack.3d.up.slash"
        case .brokeElsewhere: "bolt.trianglebadge.exclamationmark"
        }
    }

    /// Le feutre (F-18) : retrait local de 0,1 mm là où ça frotte, sur 5 mm autour.
    private func relieve(at spot: Vec2) {
        guard let contour = project.contour, let settings = project.plugSettings else { return }
        let relieved = contour.relieved(near: spot, radius: 5, amount: 0.1)
        do {
            let plug = try PlugBuilder.build(hole: relieved, settings: settings, smoothing: project.smoothing ?? 0)
            let printable = PlugBuilder.printable(plug)
            project.updateContour(relieved)
            project.addVersion(reason: "Ça frotte : 0,1 mm retiré à un endroit", settings: settings, feedback: nil, mesh: printable)
            newMesh = printable
            error = nil
            withAnimation(Theme.spring) {
                result = FitAdjustment(settings: settings, message: "0,1 mm retiré seulement là où ça frotte. Le reste ne bouge pas.", needsMeasurement: false)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Texte partagé : le nom du projet, la version et le jeu qui a marché. Aucune photo, aucun scan.
    private var shareText: String {
        let jeu = project.plugSettings.map { Measure.mm($0.clearance) } ?? "–"
        return "\(project.name) : imprimée avec Forge, elle rentre pile du premier coup à la version \(project.currentVersion.number) (jeu \(jeu))."
    }

    private func askForReviewIfDue() {
        let now = Date().timeIntervalSince1970
        guard now - lastReviewAsked > 60 * 24 * 3600 else { return }
        lastReviewAsked = now
        Task {
            try? await Task.sleep(for: .seconds(2))
            requestReview()
        }
    }

    private func choose(_ f: FitFeedback) {
        guard let contour = project.contour, let settings = project.plugSettings else { return }
        let history = project.versions.compactMap(\.feedback)
        let adjustment = FitAdjuster.adjust(settings, feedback: f, history: history)
        OnlineService.shared.count(mode: project.mode.rawValue, result: f.rawValue)

        if f == .perfect {
            // Mon atelier retient l'écart entre le jeu de départ et celui qui a marché.
            let first = project.versions.first?.settings?.clearance ?? settings.clearance
            var w = Workshop.current
            let material = PrintMaterial(rawValue: project.material ?? "") ?? w.material
            w.recordSuccess(correction: settings.clearance - first, material: material)
            Workshop.current = w
            project.addVersion(reason: "Pile : réglages validés", settings: settings, feedback: f, mesh: project.mesh)
            withAnimation(Theme.spring) { result = adjustment }
            askForReviewIfDue()
            return
        }
        guard adjustment.settings != settings else {
            withAnimation(Theme.spring) { result = adjustment }
            return
        }
        do {
            let plug = try PlugBuilder.build(hole: contour, settings: adjustment.settings, smoothing: project.smoothing ?? 0)
            let printable = PlugBuilder.printable(plug)
            project.addVersion(reason: "\(f.label) : \(adjustment.message)", settings: adjustment.settings, feedback: f, mesh: printable)
            newMesh = printable
            error = nil
            withAnimation(Theme.spring) { result = adjustment }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
