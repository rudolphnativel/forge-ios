import Foundation

#if os(iOS) && !targetEnvironment(simulator)
import Observation
import RealityKit
import SwiftUI

/// Scan complet d'une pièce sur toutes ses faces, par photogrammétrie guidée (Object Capture).
///
/// On pose la pièce, on tourne autour ; l'iPhone prend les photos tout seul. À la fin d'un tour,
/// on retourne la pièce pour scanner le dessous, puis l'iPhone reconstruit le modèle 3D
/// à l'échelle réelle (le LiDAR donne l'échelle).
@MainActor
@Observable
public final class FullCapture {
    public enum Phase: Equatable {
        case idle
        case preparing
        case ready          // la caméra est prête : viser la pièce
        case detecting      // la boîte autour de la pièce est affichée : la valider
        case capturing      // tour en cours
        case passCompleted  // un tour fini : retourner, refaire un tour ou terminer
        case finishing
        case reconstructing(Double)
        case done(URL)
        case failed(String)
    }

    public private(set) var phase: Phase = .idle
    public private(set) var passCount = 0
    public private(set) var feedback: String?
    /// L'iPhone a signalé un objet sans motif (clair, translucide, uni) : le retourner ne marchera pas bien.
    public private(set) var lacksTexture = false

    @ObservationIgnored public private(set) var session: ObjectCaptureSession?
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var watchers: [Task<Void, Never>] = []

    public static var isSupported: Bool {
        ObjectCaptureSession.isSupported && PhotogrammetrySession.isSupported
    }

    public init() {}

    /// Démarre une capture dans un nouveau dossier (Documents/Captures/<identifiant>).
    public func start() {
        guard Self.isSupported else {
            phase = .failed("Le scan complet demande un iPhone Pro avec LiDAR.")
            return
        }
        do {
            let base = URL.documentsDirectory.appending(path: "Captures/\(UUID().uuidString)", directoryHint: .isDirectory)
            let images = base.appending(path: "Images", directoryHint: .isDirectory)
            let checkpoints = base.appending(path: "Checkpoints", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: checkpoints, withIntermediateDirectories: true)
            folder = base
            passCount = 0
            lacksTexture = false
            feedback = nil

            var config = ObjectCaptureSession.Configuration()
            config.checkpointDirectory = checkpoints
            config.isOverCaptureEnabled = true
            let s = ObjectCaptureSession()
            session = s
            phase = .preparing
            ForgeLog.write("Copier : démarrage d'Object Capture")
            // On écoute AVANT de démarrer : sinon le passage à « prêt » peut arriver
            // avant l'abonnement et l'écran reste bloqué sans bouton.
            watch(s)
            s.start(imagesDirectory: images, configuration: config)
            handle(s.state)
            // Filet de sécurité : on relit l'état de la session régulièrement.
            watchers.append(Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard let self, let current = self.session else { return }
                    self.sync(with: current.state)
                    self.sessionStateText = self.describeState()
                }
            })
        } catch {
            phase = .failed("Impossible de préparer le dossier du scan : \(error.localizedDescription)")
        }
    }

    private func watch(_ s: ObjectCaptureSession) {
        watchers.forEach { $0.cancel() }
        watchers = [
            Task { [weak self] in
                for await state in s.stateUpdates {
                    self?.handle(state)
                }
            },
            Task { [weak self] in
                for await completed in s.userCompletedScanPassUpdates where completed {
                    self?.passCount += 1
                    self?.phase = .passCompleted
                }
            },
            Task { [weak self] in
                for await set in s.feedbackUpdates {
                    let text = Self.describe(set)
                    if text != self?.feedback { ForgeLog.write("Copier : conseil → \(text ?? "aucun") \(set)") }
                    if set.contains(.objectNotFlippable) { self?.lacksTexture = true }
                    self?.feedback = text
                }
            },
        ]
    }

    /// Remet la phase d'accord avec l'état réel de la session, si un changement a été manqué.
    private func sync(with state: ObjectCaptureSession.CaptureState) {
        switch (state, phase) {
        case (.ready, .preparing), (.detecting, .preparing), (.detecting, .ready),
             (.capturing, .preparing), (.capturing, .ready), (.capturing, .detecting):
            handle(state)
        case (.failed, _) where !isFailed:
            handle(state)
        default: break
        }
    }

    private var isFailed: Bool { if case .failed = phase { return true } else { return false } }

    /// État lisible de la session, pour comprendre un blocage (mis à jour deux fois par seconde).
    public private(set) var sessionStateText = "démarrage…"

    private func describeState() -> String {
        guard let s = session else { return "pas de session" }
        return Self.name(of: s.state)
    }

    static func name(of state: ObjectCaptureSession.CaptureState) -> String {
        switch state {
        case .initializing: return "initialisation"
        case .ready: return "prête"
        case .detecting: return "détection"
        case .capturing: return "capture"
        case .finishing: return "fin"
        case .completed: return "terminée"
        case .failed(let e): return "échec : \(e.localizedDescription)"
        @unknown default: return "inconnu"
        }
    }

    private func handle(_ state: ObjectCaptureSession.CaptureState) {
        ForgeLog.write("Copier : état de la session → \(Self.name(of: state))")
        switch state {
        case .initializing: phase = .preparing
        case .ready: phase = .ready
        case .detecting: phase = .detecting
        case .capturing: if phase != .passCompleted { phase = .capturing }
        case .finishing: phase = .finishing
        case .completed: Task { await reconstruct() }
        case .failed(let error): phase = .failed(error.localizedDescription)
        @unknown default: break
        }
    }

    // MARK: Actions de l'utilisateur

    /// Bouton principal : « Continuer » selon l'étape.
    public func advance() {
        guard let s = session else { return }
        switch phase {
        case .ready:
            let ok = s.startDetecting()
            ForgeLog.write("Copier : détection demandée → \(ok ? "acceptée" : "refusée")")
            if ok { phase = .detecting } else { feedback = "Vise la pièce de plus près, bien éclairée" }
        case .detecting:
            ForgeLog.write("Copier : début du tour")
            s.startCapturing()
            phase = .capturing
        default: break
        }
    }

    /// Lance la détection même si l'état « prêt » n'a pas été signalé.
    public func forceDetect() {
        guard let s = session else { return }
        let ok = s.startDetecting()
        ForgeLog.write("Copier : détection forcée → \(ok ? "acceptée" : "refusée") (état \(Self.name(of: s.state)))")
        if ok { phase = .detecting } else { feedback = "La caméra n'est pas encore prête, réessaie dans une seconde" }
    }

    /// La pièce a été retournée : nouveau tour pour scanner l'autre face.
    public func flipped() {
        session?.beginNewScanPassAfterFlip()
        phase = .ready
    }

    /// Nouveau tour sans retourner (par exemple plus haut ou plus bas).
    public func anotherPass() {
        session?.beginNewScanPass()
        phase = .capturing
    }

    /// Fin des photos : l'iPhone passe à la reconstruction.
    public func finish() {
        session?.finish()
        phase = .finishing
    }

    public func cancel() {
        session?.cancel()
        watchers.forEach { $0.cancel() }
        phase = .idle
    }

    // MARK: Reconstruction

    private func reconstruct() async {
        guard let base = folder else { return }
        phase = .reconstructing(0)
        let images = base.appending(path: "Images", directoryHint: .isDirectory)
        let output = base.appending(path: "piece.usdz")
        do {
            var config = PhotogrammetrySession.Configuration()
            config.checkpointDirectory = base.appending(path: "Checkpoints", directoryHint: .isDirectory)
            // Les photos d'Object Capture se suivent : l'ordre aide à les relier.
            config.sampleOrdering = .sequential
            // Objet clair ou sans motif (plastique, pièce peinte unie) : chercher plus de points.
            config.featureSensitivity = .high
            let ps = try PhotogrammetrySession(input: images, configuration: config)
            try ps.process(requests: [.modelFile(url: output)])
            for try await event in ps.outputs {
                switch event {
                case .requestProgress(_, let fraction):
                    phase = .reconstructing(fraction)
                case .requestComplete:
                    phase = .done(output)
                case .requestError(_, let error):
                    ForgeLog.write("Copier : reconstruction en erreur : \(error)")
                    phase = .failed("Reconstruction impossible : \(error.localizedDescription)")
                case .processingCancelled:
                    phase = .failed("Reconstruction annulée.")
                default:
                    break
                }
            }
            if case .reconstructing = phase { phase = .done(output) }
        } catch {
            phase = .failed("Reconstruction impossible : \(error.localizedDescription)")
        }
    }

    // MARK: Conseils

    static func describe(_ set: Set<ObjectCaptureSession.Feedback>) -> String? {
        if set.contains(.objectTooClose) { return "Recule un peu" }
        if set.contains(.objectTooFar) { return "Rapproche-toi" }
        if set.contains(.movingTooFast) { return "Plus lentement" }
        if set.contains(.environmentTooDark) { return "Il faut plus de lumière" }
        if set.contains(.environmentLowLight) { return "Un peu plus de lumière aiderait" }
        if set.contains(.objectNotDetected) { return "Je ne vois pas l'objet : rapproche-toi, fond à motif dessous" }
        if set.contains(.objectNotFlippable) { return "Objet sans motif : un peu de talc ou de spray mat aidera" }
        if set.contains(.outOfFieldOfView) { return "Garde la pièce dans le cadre" }
        return nil
    }
}
#elseif os(iOS)
/// Simulateur : pas de caméra, donc pas de scan complet.
public enum FullCapture {
    public static var isSupported: Bool { false }
}
#endif
