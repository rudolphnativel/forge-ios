import Foundation
import GeometryKit

#if os(iOS)
import ARKit
import CoreImage
import RealityKit
import UIKit

/// Loupe affichée au-dessus du doigt pendant qu'on tire un point.
public struct EdgeLoupe {
    /// Image de la caméra autour du doigt, qui couvre `span` points d'écran.
    public let image: CGImage
    public let finger: CGPoint
    public let span: Double
    /// Écart entre le doigt et le point posé, en points d'écran.
    public let offset: CGSize
    /// Vrai si le point s'est posé sur l'arête.
    public let isSnapped: Bool
}

/// Bord du trou proposé (F-81) : contour trouvé tout seul, points aimantés sur l'arête, points à tirer.
extension EdgeScanner {
    static let loupeSpan = 48.0
    private static let imageContext = CIContext()

    // MARK: Contour proposé

    /// Forme du contour proposé ou gardé : « Rond, environ 30 mm ».
    public var outlineText: String? {
        guard let shape = (accepted ?? proposal)?.shape, let size = (accepted ?? proposal)?.contour.size else { return nil }
        func mm(_ v: Double) -> String { String(Int(v.rounded())) }
        switch shape {
        case .circle(let d): return "Rond, environ \(mm(d)) mm"
        case .oblong(let w, let h): return "Oblong, environ \(mm(w)) × \(mm(h)) mm"
        case .rectangle(let w, let h): return "Rectangle, environ \(mm(w)) × \(mm(h)) mm"
        case .free: return "Forme libre, environ \(mm(size.x)) × \(mm(size.y)) mm"
        }
    }

    public var hasProposal: Bool { proposal != nil }
    /// Vrai quand le contour proposé a été gardé : on peut tirer ses points.
    public var hasAcceptedOutline: Bool { accepted != nil }

    /// Cherche le trou visé au centre de l'écran, hors du fil principal.
    func searchHole() {
        guard assistsEdge, edgePoints.isEmpty, !isMeasuring else {
            if proposal != nil { setProposal(nil) }
            filter = ProposalFilter()
            return
        }
        guard !isSearching, let view = arView, let frame = view.session.currentFrame,
              let map = Self.depthMap(of: frame),
              let aim = imagePoint(for: CGPoint(x: view.bounds.midX, y: view.bounds.midY), in: view, frame: frame) else { return }
        let camera = frame.camera.transform
        let x = aim.x * Double(map.width), y = aim.y * Double(map.height)
        isSearching = true
        Task { [weak self] in
            let found = await Task.detached(priority: .userInitiated) {
                HoleFinder.find(in: map, at: x, y)?.mapped(point: { Self.world($0, camera) }, direction: { Self.turned($0, camera) })
            }.value
            guard let self else { return }
            self.isSearching = false
            guard self.edgePoints.isEmpty, !self.isMeasuring else { return }
            let wasShown = self.filter.shown != nil
            self.filter.update(found)
            self.setProposal(self.filter.shown)
            if !wasShown, self.filter.shown != nil {
                ForgeLog.write("Combler : bord proposé : \(self.outlineText ?? "")")
            }
        }
    }

    private func setProposal(_ p: HoleProposal?) {
        guard p != proposal else { return }
        proposal = p
        drawOutline(p)
    }

    /// Garde le contour proposé : ses points deviennent les points du bord.
    public func acceptProposal() {
        guard let p = proposal, let view = arView else { return }
        proposal = nil
        accepted = p
        acceptedHistory = []
        viewerPosition = Self.millimeters(view.cameraTransform.translation)
        syncAccepted()
        ForgeLog.write("Combler : bord proposé gardé")
    }

    /// Remet les points et le trait à la place du contour gardé.
    func syncAccepted() {
        guard let p = accepted, let view = arView else { return }
        edgePoints = p.handlePoints
        if markers.count != edgePoints.count {
            for m in markers { view.scene.removeAnchor(m) }
            markers = edgePoints.map { addMarker(at: Self.meters($0), in: view, color: Self.orange) }
        } else {
            for (m, q) in zip(markers, edgePoints) { m.setPosition(Self.meters(q), relativeTo: nil) }
        }
        drawOutline(p)
    }

    // MARK: Points tirés

    /// Commence à tirer le point du bord le plus proche du doigt. Faux s'il n'y en a pas sous le doigt.
    func beginDrag(at finger: CGPoint) -> Bool {
        guard assistsEdge, !isMeasuring, let view = arView else { return false }
        var best: (index: Int, distance: CGFloat)?
        for (i, p) in edgePoints.enumerated() {
            guard let s = view.project(Self.meters(p)) else { continue }
            let d = hypot(s.x - finger.x, s.y - finger.y)
            if d < 40, d < best?.distance ?? .infinity { best = (i, d) }
        }
        guard let best else { return false }
        dragged = best.index
        lastDrag = 0
        if let accepted { acceptedHistory.append(accepted) }
        drag(to: finger)
        return true
    }

    /// Déplace le point tiré ; il s'aimante sur l'arête proche du doigt.
    func drag(to finger: CGPoint, isLast: Bool = false) {
        guard let k = dragged, edgePoints.indices.contains(k), let view = arView, let frame = view.session.currentFrame else { return }
        // Trente fois par seconde suffisent, sauf pour la position finale.
        let now = CACurrentMediaTime()
        guard isLast || now - lastDrag > 1.0 / 30 else { return }
        lastDrag = now

        let snapped = snappedPoint(at: finger, plane: accepted?.plane)
        var target = snapped
        if target == nil, let plane = accepted?.plane, let ray = view.ray(through: finger) {
            let o = Self.millimeters(ray.origin)
            let d = Vec3(Double(ray.direction.x), Double(ray.direction.y), Double(ray.direction.z))
            let slope = d.dot(plane.normal)
            let t = abs(slope) > 0.05 ? (plane.origin - o).dot(plane.normal) / slope : 0
            if t > 0, t < 5000 { target = o + d * t }
        } else if target == nil, let p = depthPoint(at: finger, in: view) {
            target = Self.millimeters(p)
        }
        if let target {
            if var p = accepted {
                p.moveHandle(k, to: p.plane.project(target))
                accepted = p
                syncAccepted()
            } else {
                edgePoints[k] = target
                if markers.indices.contains(k) { markers[k].setPosition(Self.meters(target), relativeTo: nil) }
            }
        }
        loupe = makeLoupe(at: finger, frame: frame, in: view, point: edgePoints[k], isSnapped: snapped != nil)
    }

    func endDrag(at finger: CGPoint?) {
        if let finger { drag(to: finger, isLast: true) }
        dragged = nil
        loupe = nil
    }

    /// Point de l'arête (mm, repère du monde) le plus proche d'un point de l'écran.
    func snappedPoint(at screenPoint: CGPoint, plane: Plane? = nil) -> Vec3? {
        guard let view = arView, let frame = view.session.currentFrame, let map = Self.depthMap(of: frame),
              let p = imagePoint(for: screenPoint, in: view, frame: frame) else { return nil }
        let camera = frame.camera.transform
        let back = camera.inverse
        let local = plane.map { Plane(origin: Self.world($0.origin, back), normal: Self.turned($0.normal, back)) }
        return HoleFinder.snap(in: map, at: p.x * Double(map.width), p.y * Double(map.height), plane: local)
            .map { Self.world($0, camera) }
    }

    private func makeLoupe(at finger: CGPoint, frame: ARFrame, in view: ARView, point: Vec3, isSnapped: Bool) -> EdgeLoupe? {
        guard let c = imagePoint(for: finger, in: view, frame: frame),
              let below = imagePoint(for: CGPoint(x: finger.x, y: finger.y + 10), in: view, frame: frame) else { return nil }
        let image = CIImage(cvPixelBuffer: frame.capturedImage)
        let w = image.extent.width, h = image.extent.height
        let scale = hypot((below.x - c.x) * w, (below.y - c.y) * h) / 10
        let side = Self.loupeSpan * scale
        // Core Image compte les lignes depuis le bas. L'app est en portrait : l'image du capteur est tournée.
        let area = CGRect(x: c.x * w - side / 2, y: (1 - c.y) * h - side / 2, width: side, height: side)
        let turned = image.clampedToExtent().cropped(to: area).oriented(.right)
        guard side > 1, let cg = Self.imageContext.createCGImage(turned, from: turned.extent) else { return nil }
        let s = view.project(Self.meters(point)) ?? finger
        return EdgeLoupe(image: cg, finger: finger, span: Self.loupeSpan,
                         offset: CGSize(width: s.x - finger.x, height: s.y - finger.y), isSnapped: isSnapped)
    }

    // MARK: Trait du contour

    /// Dessine le contour sur la surface, visible même si le maillage LiDAR passe devant.
    func drawOutline(_ p: HoleProposal?) {
        guard let view = arView else { return }
        guard let p, let mesh = Self.ribbon(p) else {
            if let a = outlineAnchor { view.scene.removeAnchor(a) }
            outlineAnchor = nil
            outlineEntity = nil
            return
        }
        if let entity = outlineEntity {
            entity.model?.mesh = mesh
            return
        }
        let entity = ModelEntity(mesh: mesh, materials: [Self.overlayMaterial(Self.orange)])
        let anchor = AnchorEntity(world: .zero)
        anchor.addChild(entity)
        view.scene.addAnchor(anchor)
        outlineAnchor = anchor
        outlineEntity = entity
    }

    private static func ribbon(_ p: HoleProposal) -> MeshResource? {
        let inner = p.contour.offset(by: -0.7).points, outer = p.contour.offset(by: 0.7).points
        let n = inner.count
        guard n >= 3, outer.count == n else { return nil }
        var positions: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for i in 0..<n {
            positions.append(meters(p.plane.lift(inner[i], height: 0.5)))
            positions.append(meters(p.plane.lift(outer[i], height: 0.5)))
            let a = UInt32(2 * i), b = a + 1, c = UInt32(2 * ((i + 1) % n)), d = c + 1
            // Deux faces, pour rester visible des deux côtés.
            indices += [a, b, c, c, b, d, a, c, b, c, d, b]
        }
        var descriptor = MeshDescriptor(name: "bord")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.primitives = .triangles(indices)
        return try? MeshResource.generate(from: [descriptor])
    }

    static func overlayMaterial(_ color: UIColor) -> UnlitMaterial {
        var m = UnlitMaterial(color: color)
        m.readsDepth = false
        return m
    }

    // MARK: Repères

    /// Point de l'écran → point de l'image de la caméra, de 0 à 1.
    func imagePoint(for screenPoint: CGPoint, in view: ARView, frame: ARFrame) -> CGPoint? {
        guard view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        let orientation = view.window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
        let toView = frame.displayTransform(for: orientation, viewportSize: view.bounds.size)
        let normalized = CGPoint(x: screenPoint.x / view.bounds.width, y: screenPoint.y / view.bounds.height)
        let image = normalized.applying(toView.inverted())
        return (0...1).contains(image.x) && (0...1).contains(image.y) ? image : nil
    }

    static func depthMap(of frame: ARFrame) -> DepthMap? {
        guard let buffer = (frame.smoothedSceneDepth ?? frame.sceneDepth)?.depthMap else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        var values: [Float] = []
        values.reserveCapacity(w * h)
        for j in 0..<h {
            let line = UnsafeBufferPointer(start: base.advanced(by: j * row).assumingMemoryBound(to: Float32.self), count: w)
            values.append(contentsOf: line.lazy.map { $0 * 1000 })
        }
        let k = frame.camera.intrinsics, res = frame.camera.imageResolution
        let sx = Double(w) / res.width, sy = Double(h) / res.height
        return DepthMap(width: w, height: h, values: values,
                        fx: Double(k[0][0]) * sx, fy: Double(k[1][1]) * sy, cx: Double(k[2][0]) * sx, cy: Double(k[2][1]) * sy)
    }

    /// Direction (sans translation) dans un autre repère.
    nonisolated static func turned(_ v: Vec3, _ t: simd_float4x4) -> Vec3 {
        let r = t * SIMD4<Float>(Float(v.x), Float(v.y), Float(v.z), 0)
        return Vec3(Double(r.x), Double(r.y), Double(r.z))
    }

    /// Point en millimètres dans un autre repère (la transformation d'ARKit est en mètres).
    nonisolated static func world(_ p: Vec3, _ t: simd_float4x4) -> Vec3 {
        let o = t.columns.3
        return turned(p, t) + Vec3(Double(o.x), Double(o.y), Double(o.z)) * 1000
    }

    static func meters(_ p: Vec3) -> SIMD3<Float> {
        SIMD3(Float(p.x / 1000), Float(p.y / 1000), Float(p.z / 1000))
    }

    static let orange = UIColor(red: 0.95, green: 0.42, blue: 0.11, alpha: 1)
}
#endif
