import Foundation
import GeometryKit

#if os(iOS)
import ARKit
import Observation
import RealityKit
import SwiftUI
import UIKit

/// Disponibilité du LiDAR sur l'appareil.
public enum LiDAR {
    public static var isAvailable: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
        #endif
    }
}

/// Session de scan : maillage LiDAR en direct, relevé des points touchés à l'écran.
///
/// Mode Combler : le bord du trou visé est proposé tout seul (voir EdgeAssist.swift) ; sinon
/// l'utilisateur en fait le tour en touchant l'écran, et chaque toucher donne un point 3D
/// sur la surface (en millimètres, repère du monde AR).
@MainActor
@Observable
public final class EdgeScanner {
    /// Points relevés sur le bord, dans l'ordre (mm).
    public internal(set) var edgePoints: [Vec3] = []
    /// Position de la caméra au dernier toucher (mm) : sert à orienter le plan du trou.
    public internal(set) var viewerPosition: Vec3?
    /// Couverture estimée du maillage, de 0 à 1.
    public private(set) var coverage: Double = 0
    /// Message court affiché à l'utilisateur.
    public private(set) var hint: String = "Vise la zone à réparer, à 20 ou 30 cm"
    public private(set) var isRunning = false
    /// Mode mesure : deux touchers donnent une distance au lieu de points de bord.
    public private(set) var isMeasuring = false

    public func toggleMeasuring() {
        isMeasuring.toggle()
        if !isMeasuring { clearMeasure() }
    }
    /// Points de la mesure en cours (0 à 2), en mm.
    public private(set) var measurePoints: [Vec3] = []
    /// Distance entre les deux points de mesure (mm).
    public var measuredDistance: Double? {
        measurePoints.count == 2 ? measurePoints[0].distance(to: measurePoints[1]) : nil
    }
    @ObservationIgnored private var measureMarkers: [AnchorEntity] = []

    /// Bord proposé, points aimantés et points à tirer (F-81). À activer par l'écran qui sait les montrer.
    public var assistsEdge = false
    /// Contour trouvé tout seul, pas encore gardé.
    var proposal: HoleProposal?
    /// Contour proposé que l'utilisateur a gardé ; `edgePoints` en montre les points à tirer.
    var accepted: HoleProposal?
    /// Loupe à montrer pendant qu'on tire un point.
    public internal(set) var loupe: EdgeLoupe?
    @ObservationIgnored var acceptedHistory: [HoleProposal] = []
    @ObservationIgnored var filter = ProposalFilter()
    @ObservationIgnored var isSearching = false
    @ObservationIgnored var dragged: Int?
    @ObservationIgnored var lastDrag: Double = 0
    @ObservationIgnored var outlineAnchor: AnchorEntity?
    @ObservationIgnored var outlineEntity: ModelEntity?

    /// Nombre de faces de maillage jugé suffisant pour une petite zone.
    public var targetFaceCount = 1_500

    @ObservationIgnored weak var arView: ARView?
    @ObservationIgnored var markers: [AnchorEntity] = []
    @ObservationIgnored private var watcher: SessionWatcher?
    /// Erreur ou interruption signalée par ARKit (caméra prise par une autre app, etc.).
    @ObservationIgnored private var sessionProblem: String?
    @ObservationIgnored private var lastLoggedStatus = ""

    public init() {}

    // MARK: Session

    func attach(_ view: ARView) {
        arView = view
        start()
    }

    public func start() {
        guard let view = arView, LiDAR.isAvailable else {
            hint = "Cet iPhone n'a pas de LiDAR"
            return
        }
        sessionProblem = nil
        let w = SessionWatcher { [weak self] message in self?.sessionProblem = message }
        watcher = w
        view.session.delegate = w
        let config = ARWorldTrackingConfiguration()
        config.sceneReconstruction = .mesh
        config.environmentTexturing = .none
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            config.frameSemantics.insert(.sceneDepth)
        }
        view.environment.sceneUnderstanding.options.insert(.collision)
        view.environment.sceneUnderstanding.options.insert(.occlusion)
        view.debugOptions.insert(.showSceneUnderstanding)
        view.session.run(config, options: [.resetTracking, .removeExistingAnchors])
        isRunning = true
        ForgeLog.write("Combler : session LiDAR lancée")
    }

    /// Session AR en cours, partagée avec l'aperçu de la pièce dans le trou.
    public var arSession: ARSession? { isRunning ? arView?.session : nil }

    public func pause() {
        arView?.session.pause()
        isRunning = false
    }

    /// L'état technique va dans le journal, pas à l'écran ; une ligne seulement quand il change.
    private func log(_ summary: String) {
        guard summary != lastLoggedStatus else { return }
        lastLoggedStatus = summary
        ForgeLog.write("Combler : \(summary)")
    }

    /// À appeler régulièrement (deux fois par seconde) pour mettre à jour la couverture et l'aide.
    public func refresh() {
        guard let view = arView else { return }
        guard let frame = view.session.currentFrame else {
            log("LiDAR \(LiDAR.isAvailable ? "oui" : "non") · aucune image reçue")
            if isRunning == false { start() }
            return
        }
        let meshAnchors = frame.anchors.compactMap { $0 as? ARMeshAnchor }
        let faces = meshAnchors.reduce(0) { $0 + $1.geometry.faces.count }
        let tracking: String
        switch frame.camera.trackingState {
        case .normal: tracking = "suivi normal"
        case .limited: tracking = "suivi limité"
        case .notAvailable: tracking = "suivi absent"
        }
        let depth = frame.sceneDepth != nil || frame.smoothedSceneDepth != nil ? "profondeur oui" : "profondeur non"
        let summary = "\(tracking) · \(depth) · \(meshAnchors.count) zones · \(faces / 1000 * 1000)+ faces · \(edgePoints.count) points"
        log(summary)
        if let problem = sessionProblem {
            hint = problem
            return
        }
        coverage = min(Double(faces) / Double(targetFaceCount), 1)
        switch frame.camera.trackingState {
        case .limited(.excessiveMotion): hint = "Bouge plus lentement"
        case .limited(.insufficientFeatures): hint = "Plus de lumière, ou une surface moins lisse"
        case .limited: hint = "Balaye doucement la zone"
        case .notAvailable: hint = "Initialisation de la caméra…"
        case .normal:
            searchHole()
            if accepted != nil {
                hint = "Le trait suit le bord ? Sinon, tire un point"
            } else if proposal != nil {
                hint = "Bord trouvé. Garde-le, ou touche le bord toi-même"
            } else if assistsEdge, faces > 0, edgePoints.isEmpty {
                hint = "Vise le trou de face, ou touche son bord point par point"
            } else if faces == 0 {
                hint = "Balaye doucement la zone : un maillage coloré doit apparaître"
            } else if edgePoints.isEmpty {
                hint = "Touche le bord du trou, point par point"
            } else if edgePoints.count < 6 {
                hint = "Continue le tour du bord (\(edgePoints.count) points)"
            } else {
                hint = "Tour terminé ? Touche « Créer la pièce »"
            }
        }
    }

    // MARK: Relevé des points

    /// Point 3D (mètres, repère du monde) sous un point de l'écran, lu dans la carte de profondeur LiDAR.
    func depthPoint(at screenPoint: CGPoint, in view: ARView) -> SIMD3<Float>? {
        guard let frame = view.session.currentFrame,
              let depth = (frame.smoothedSceneDepth ?? frame.sceneDepth)?.depthMap,
              let image = imagePoint(for: screenPoint, in: view, frame: frame) else { return nil }

        CVPixelBufferLockBaseAddress(depth, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depth, .readOnly) }
        let w = CVPixelBufferGetWidth(depth), h = CVPixelBufferGetHeight(depth)
        guard let base = CVPixelBufferGetBaseAddress(depth) else { return nil }
        let row = CVPixelBufferGetBytesPerRow(depth)
        let px = min(max(Int(image.x * CGFloat(w)), 0), w - 1)
        let py = min(max(Int(image.y * CGFloat(h)), 0), h - 1)
        let d = base.advanced(by: py * row + px * 4).assumingMemoryBound(to: Float32.self).pointee
        guard d.isFinite, d > 0.05, d < 5 else { return nil }

        // Projection inverse avec les paramètres de la caméra (donnés pour l'image en couleur).
        let k = frame.camera.intrinsics
        let res = frame.camera.imageResolution
        let u = Float(image.x) * Float(res.width), v = Float(image.y) * Float(res.height)
        let x = (u - k[2][0]) / k[0][0] * d
        let y = (v - k[2][1]) / k[1][1] * d
        let camera = SIMD4<Float>(x, -y, -d, 1)
        let world = frame.camera.transform * camera
        return SIMD3(world.x, world.y, world.z)
    }

    /// Relève le point de surface sous le doigt. Renvoie vrai si un point a été trouvé.
    @discardableResult
    public func addPoint(at screenPoint: CGPoint) -> Bool {
        guard let view = arView else { return false }
        ForgeLog.write("Combler : toucher reçu")
        // Contour déjà gardé : on tire ses points, on n'en ajoute pas.
        if accepted != nil, !isMeasuring { return false }
        var world: SIMD3<Float>?
        // 0. L'arête du trou, si le doigt est à moins de 1 cm.
        if assistsEdge, !isMeasuring, let edge = snappedPoint(at: screenPoint) {
            world = Self.meters(edge)
        // 1. Le maillage LiDAR (le plus fidèle à la forme réelle).
        } else if let hit = view.hitTest(screenPoint, query: .nearest, mask: .sceneUnderstanding).first {
            world = hit.position
        // 2. Sinon, la carte de profondeur LiDAR sous le doigt (marche même sans maillage).
        } else if let p = depthPoint(at: screenPoint, in: view) {
            world = p
        // 3. À défaut, une surface estimée par ARKit.
        } else if let ray = view.raycast(from: screenPoint, allowing: .estimatedPlane, alignment: .any).first {
            let c = ray.worldTransform.columns.3
            world = SIMD3(c.x, c.y, c.z)
        }
        guard let p = world else {
            ForgeLog.write("Combler : toucher sans surface trouvée")
            return false
        }
        if isMeasuring {
            if measurePoints.count == 2 { clearMeasure() }
            measurePoints.append(Self.millimeters(p))
            measureMarkers.append(addMarker(at: p, in: view, color: UIColor(red: 0.1, green: 0.45, blue: 0.95, alpha: 1)))
            return true
        }
        edgePoints.append(Self.millimeters(p))
        let cam = view.cameraTransform.translation
        viewerPosition = Self.millimeters(cam)
        markers.append(addMarker(at: p, in: view, color: Self.orange))
        if proposal != nil { proposal = nil; drawOutline(nil) }
        return true
    }

    public func undoLastPoint() {
        if accepted != nil {
            // Contour gardé : on annule le dernier point tiré, puis le contour lui-même.
            if let previous = acceptedHistory.popLast() {
                accepted = previous
                syncAccepted()
            } else {
                clearPoints()
            }
            return
        }
        guard !edgePoints.isEmpty else { return }
        edgePoints.removeLast()
        if let m = markers.popLast() { arView?.scene.removeAnchor(m) }
    }

    public func clearPoints() {
        edgePoints.removeAll()
        for m in markers { arView?.scene.removeAnchor(m) }
        markers.removeAll()
        accepted = nil
        acceptedHistory = []
        proposal = nil
        filter = ProposalFilter()
        drawOutline(nil)
    }

    /// Contour du trou à partir des points relevés.
    public func holeOutline() -> HoleOutline? {
        if let p = accepted {
            return HoleOutline(plane: p.plane, contour: p.contour.counterClockwise, planarityError: p.uncertainty)
        }
        return HoleOutline.fromEdgePoints(edgePoints, viewer: viewerPosition)
    }

    public func clearMeasure() {
        measurePoints.removeAll()
        for m in measureMarkers { arView?.scene.removeAnchor(m) }
        measureMarkers.removeAll()
    }

    func addMarker(at p: SIMD3<Float>, in view: ARView, color: UIColor) -> AnchorEntity {
        let anchor = AnchorEntity(world: p)
        let sphere = assistsEdge
            ? ModelEntity(mesh: .generateSphere(radius: 0.0025), materials: [Self.overlayMaterial(color)])
            : ModelEntity(mesh: .generateSphere(radius: 0.004), materials: [SimpleMaterial(color: color, isMetallic: false)])
        anchor.addChild(sphere)
        view.scene.addAnchor(anchor)
        return anchor
    }

    // MARK: Maillage

    /// Maillage LiDAR complet de la scène, en millimètres, sommets fusionnés.
    public func sceneMesh() -> Mesh {
        guard let anchors = arView?.session.currentFrame?.anchors.compactMap({ $0 as? ARMeshAnchor }) else { return Mesh() }
        var mesh = Mesh()
        for a in anchors { mesh.append(Self.mesh(from: a)) }
        return mesh.welded(tolerance: 0.5)
    }

    /// Partie du maillage autour des points relevés (rayon en mm), pour un export léger.
    public func meshAroundEdge(radius: Double = 60) -> Mesh {
        guard !edgePoints.isEmpty else { return Mesh() }
        let center = edgePoints.reduce(Vec3.zero, +) / Double(edgePoints.count)
        let full = sceneMesh()
        var out = Mesh(vertices: full.vertices, triangles: full.triangles.filter {
            full.vertices[$0.a].distance(to: center) < radius
        })
        out = out.welded(tolerance: 0.01)
        return out
    }

    static func mesh(from anchor: ARMeshAnchor) -> Mesh {
        let g = anchor.geometry
        let t = anchor.transform
        var m = Mesh()
        let vb = g.vertices
        let vptr = vb.buffer.contents()
        m.vertices.reserveCapacity(vb.count)
        for i in 0..<vb.count {
            let raw = vptr.advanced(by: vb.offset + vb.stride * i).assumingMemoryBound(to: Float.self)
            let local = SIMD4<Float>(raw[0], raw[1], raw[2], 1)
            let w = t * local
            m.vertices.append(millimeters(SIMD3(w.x, w.y, w.z)))
        }
        let f = g.faces
        let fptr = f.buffer.contents()
        let perFace = f.indexCountPerPrimitive
        guard perFace == 3 else { return m }
        m.triangles.reserveCapacity(f.count)
        for i in 0..<f.count {
            var idx = [Int](repeating: 0, count: 3)
            for k in 0..<3 {
                let offset = (i * 3 + k) * f.bytesPerIndex
                if f.bytesPerIndex == 4 {
                    idx[k] = Int(fptr.load(fromByteOffset: offset, as: UInt32.self))
                } else {
                    idx[k] = Int(fptr.load(fromByteOffset: offset, as: UInt16.self))
                }
            }
            m.triangles.append(Triangle(idx[0], idx[1], idx[2]))
        }
        return m
    }

    /// Reçoit les erreurs et interruptions de la session ARKit.
    final class SessionWatcher: NSObject, ARSessionDelegate, @unchecked Sendable {
        let report: @MainActor @Sendable (String?) -> Void

        init(report: @escaping @MainActor @Sendable (String?) -> Void) { self.report = report }

        nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
            let text = error.localizedDescription
            ForgeLog.write("Combler : erreur ARKit : \(text)")
            let report = self.report
            Task { @MainActor in report("La caméra s'est arrêtée : \(text)") }
        }

        nonisolated func sessionWasInterrupted(_ session: ARSession) {
            ForgeLog.write("Combler : session interrompue")
            let report = self.report
            Task { @MainActor in report("Caméra interrompue. Reviens sur Forge.") }
        }

        nonisolated func sessionInterruptionEnded(_ session: ARSession) {
            ForgeLog.write("Combler : fin d'interruption")
            let report = self.report
            Task { @MainActor in report(nil) }
        }
    }

    static func millimeters(_ p: SIMD3<Float>) -> Vec3 {
        Vec3(Double(p.x) * 1000, Double(p.y) * 1000, Double(p.z) * 1000)
    }
}

#if !targetEnvironment(simulator)
/// Vue caméra AR du scan : maillage qui se dessine en direct, toucher pour relever un point.
public struct ScanARView: UIViewRepresentable {
    let scanner: EdgeScanner
    let onTap: (Bool) -> Void

    public init(scanner: EdgeScanner, onTap: @escaping (Bool) -> Void = { _ in }) {
        self.scanner = scanner
        self.onTap = onTap
    }

    public func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        view.renderOptions.insert(.disableMotionBlur)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)
        scanner.attach(view)
        return view
    }

    public func updateUIView(_ uiView: ARView, context: Context) {}

    public static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        uiView.session.pause()
    }

    public func makeCoordinator() -> Coordinator { Coordinator(scanner: scanner, onTap: onTap) }

    @MainActor
    public final class Coordinator: NSObject {
        let scanner: EdgeScanner
        let onTap: (Bool) -> Void

        init(scanner: EdgeScanner, onTap: @escaping (Bool) -> Void) {
            self.scanner = scanner
            self.onTap = onTap
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view else { return }
            onTap(scanner.addPoint(at: gesture.location(in: view)))
        }

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            let finger = gesture.location(in: view)
            switch gesture.state {
            case .began:
                // Le geste démarre après quelques points de mouvement : on repart de l'endroit touché.
                let moved = gesture.translation(in: view)
                if scanner.beginDrag(at: CGPoint(x: finger.x - moved.x, y: finger.y - moved.y)) { scanner.drag(to: finger) }
            case .changed: scanner.drag(to: finger)
            case .ended: scanner.endDrag(at: finger)
            case .cancelled, .failed: scanner.endDrag(at: nil)
            default: break
            }
        }
    }
}
#else
/// Le simulateur n'a ni caméra ni LiDAR : on affiche un message.
public struct ScanARView: View {
    public init(scanner: EdgeScanner, onTap: @escaping (Bool) -> Void = { _ in }) {}
    public var body: some View {
        ContentUnavailableView("Scan indisponible", systemImage: "camera.metering.unknown",
                               description: Text("Le scan LiDAR fonctionne uniquement sur un iPhone Pro."))
    }
}
#endif
#endif
