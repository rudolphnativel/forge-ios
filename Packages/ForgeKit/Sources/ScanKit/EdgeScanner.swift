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
/// Mode Combler : l'utilisateur fait le tour du bord du trou en touchant l'écran ;
/// chaque toucher donne un point 3D sur la surface (en millimètres, repère du monde AR).
@MainActor
@Observable
public final class EdgeScanner {
    /// Points relevés sur le bord, dans l'ordre (mm).
    public private(set) var edgePoints: [Vec3] = []
    /// Position de la caméra au dernier toucher (mm) : sert à orienter le plan du trou.
    public private(set) var viewerPosition: Vec3?
    /// Couverture estimée du maillage, de 0 à 1.
    public private(set) var coverage: Double = 0
    /// Message court affiché à l'utilisateur.
    public private(set) var hint: String = "Vise la zone à réparer, à 20 ou 30 cm"
    public private(set) var isRunning = false
    /// Ligne d'état technique (LiDAR, suivi, faces) : aide à comprendre un blocage.
    public private(set) var status: String = "démarrage…"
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

    /// Nombre de faces de maillage jugé suffisant pour une petite zone.
    public var targetFaceCount = 1_500

    @ObservationIgnored weak var arView: ARView?
    @ObservationIgnored private var markers: [AnchorEntity] = []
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

    /// À appeler régulièrement (deux fois par seconde) pour mettre à jour la couverture et l'aide.
    public func refresh() {
        guard let view = arView else { status = "caméra non reliée"; return }
        guard let frame = view.session.currentFrame else {
            status = "LiDAR \(LiDAR.isAvailable ? "oui" : "non") · aucune image reçue"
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
        status = "LiDAR \(LiDAR.isAvailable ? "oui" : "non") · \(tracking) · \(meshAnchors.count) zones · \(faces) faces · \(edgePoints.count) points"
        let depth = frame.sceneDepth != nil || frame.smoothedSceneDepth != nil ? "profondeur oui" : "profondeur non"
        let summary = "\(tracking) · \(depth) · \(meshAnchors.count) zones · \(faces / 1000 * 1000)+ faces · \(edgePoints.count) points"
        if summary != lastLoggedStatus {
            lastLoggedStatus = summary
            ForgeLog.write("Combler : \(summary)")
        }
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
            if faces == 0 {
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
    private func depthPoint(at screenPoint: CGPoint, in view: ARView) -> SIMD3<Float>? {
        guard let frame = view.session.currentFrame,
              let depth = (frame.smoothedSceneDepth ?? frame.sceneDepth)?.depthMap,
              view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        let orientation = view.window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
        // Écran (normalisé) → image de la caméra (normalisée).
        let toView = frame.displayTransform(for: orientation, viewportSize: view.bounds.size)
        let normalized = CGPoint(x: screenPoint.x / view.bounds.width, y: screenPoint.y / view.bounds.height)
        let image = normalized.applying(toView.inverted())
        guard (0...1).contains(image.x), (0...1).contains(image.y) else { return nil }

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
        var world: SIMD3<Float>?
        // 1. Le maillage LiDAR (le plus fidèle à la forme réelle).
        if let hit = view.hitTest(screenPoint, query: .nearest, mask: .sceneUnderstanding).first {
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
        markers.append(addMarker(at: p, in: view, color: UIColor(red: 0.95, green: 0.42, blue: 0.11, alpha: 1)))
        return true
    }

    public func undoLastPoint() {
        guard !edgePoints.isEmpty else { return }
        edgePoints.removeLast()
        if let m = markers.popLast() { arView?.scene.removeAnchor(m) }
    }

    public func clearPoints() {
        edgePoints.removeAll()
        for m in markers { arView?.scene.removeAnchor(m) }
        markers.removeAll()
    }

    /// Contour du trou à partir des points relevés.
    public func holeOutline() -> HoleOutline? {
        HoleOutline.fromEdgePoints(edgePoints, viewer: viewerPosition)
    }

    public func clearMeasure() {
        measurePoints.removeAll()
        for m in measureMarkers { arView?.scene.removeAnchor(m) }
        measureMarkers.removeAll()
    }

    private func addMarker(at p: SIMD3<Float>, in view: ARView, color: UIColor) -> AnchorEntity {
        let anchor = AnchorEntity(world: p)
        let sphere = ModelEntity(mesh: .generateSphere(radius: 0.004), materials: [SimpleMaterial(color: color, isMetallic: false)])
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
