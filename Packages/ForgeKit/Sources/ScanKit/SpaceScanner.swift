import Foundation
import GeometryKit

#if os(iOS)
import ARKit
import Observation
import RealityKit
import SwiftUI
import UIKit

/// Scan d'un décor entier (pièce, garage, jardin) au LiDAR, avec ses couleurs.
///
/// Le maillage vient d'ARKit ; pendant le scan, des images de la caméra sont gardées
/// (petites, avec la position de l'iPhone) pour colorer chaque sommet à la fin.
/// La pièce rendue est en millimètres, z vers le haut, comme le reste de l'app.
@MainActor
@Observable
public final class SpaceScanner {
    public private(set) var keyframeCount = 0
    public private(set) var triangleCount = 0
    public private(set) var isRunning = false

    @ObservationIgnored private weak var view: ARView?
    @ObservationIgnored private var keyframes: [Keyframe] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastPose: simd_float4x4?

    /// Nombre maximal d'images gardées (environ 150 ko chacune).
    static let maxKeyframes = 160

    struct Keyframe: Sendable {
        var width: Int
        var height: Int
        var rgb: [UInt8]
        /// Monde → caméra (caméra ARKit : x à droite, y en haut, regarde vers -z).
        var worldToCamera: simd_float4x4
        var position: SIMD3<Float>
        var fx: Float, fy: Float, cx: Float, cy: Float
    }

    public init() {}

    func attach(_ view: ARView) {
        self.view = view
        start()
    }

    public func start() {
        guard let view else { return }
        let config = ARWorldTrackingConfiguration()
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        config.environmentTexturing = .none
        view.debugOptions.insert(.showSceneUnderstanding)
        view.session.run(config, options: [.resetTracking, .removeExistingAnchors])
        keyframes.removeAll()
        keyframeCount = 0
        lastPose = nil
        isRunning = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
        view?.session.pause()
    }

    private func tick() {
        guard let frame = view?.session.currentFrame else { return }
        triangleCount = frame.anchors.compactMap { $0 as? ARMeshAnchor }.reduce(0) { $0 + $1.geometry.faces.count }
        guard case .normal = frame.camera.trackingState else { return }
        let pose = frame.camera.transform
        if let last = lastPose {
            let moved = simd_distance(SIMD3(pose.columns.3.x, pose.columns.3.y, pose.columns.3.z),
                                      SIMD3(last.columns.3.x, last.columns.3.y, last.columns.3.z))
            let turned = acos(min(max(simd_dot(-SIMD3(pose.columns.2.x, pose.columns.2.y, pose.columns.2.z),
                                                 -SIMD3(last.columns.2.x, last.columns.2.y, last.columns.2.z)), -1), 1))
            guard moved > 0.2 || turned > 0.25 else { return }
        }
        guard let keyframe = Self.keyframe(from: frame) else { return }
        lastPose = pose
        if keyframes.count >= Self.maxKeyframes {
            // On garde une image sur deux parmi les plus anciennes.
            keyframes = keyframes.enumerated().filter { $0.offset % 2 == 0 || $0.offset >= keyframes.count / 2 }.map(\.element)
        }
        keyframes.append(keyframe)
        keyframeCount = keyframes.count
    }

    /// Petite image RVB (256 px de large) tirée de l'image YCbCr de la caméra.
    static func keyframe(from frame: ARFrame) -> Keyframe? {
        let buffer = frame.capturedImage
        guard CVPixelBufferGetPlaneCount(buffer) >= 2 else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let fullW = CVPixelBufferGetWidthOfPlane(buffer, 0), fullH = CVPixelBufferGetHeightOfPlane(buffer, 0)
        guard let yBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 0),
              let cBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 1) else { return nil }
        let yRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0), cRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
        let w = 256, h = max(fullH * w / fullW, 1)
        var rgb = [UInt8](repeating: 0, count: w * h * 3)
        for j in 0..<h {
            let sy = min(j * fullH / h, fullH - 1)
            for i in 0..<w {
                let sx = min(i * fullW / w, fullW - 1)
                let y = Float(yBase.load(fromByteOffset: sy * yRow + sx, as: UInt8.self))
                let c = (sy / 2) * cRow + (sx / 2) * 2
                let cb = Float(cBase.load(fromByteOffset: c, as: UInt8.self)) - 128
                let cr = Float(cBase.load(fromByteOffset: c + 1, as: UInt8.self)) - 128
                let p = (j * w + i) * 3
                rgb[p] = UInt8(min(max(y + 1.402 * cr, 0), 255))
                rgb[p + 1] = UInt8(min(max(y - 0.344136 * cb - 0.714136 * cr, 0), 255))
                rgb[p + 2] = UInt8(min(max(y + 1.772 * cb, 0), 255))
            }
        }
        let k = frame.camera.intrinsics
        let s = Float(w) / Float(fullW)
        let t = frame.camera.transform
        return Keyframe(width: w, height: h, rgb: rgb, worldToCamera: t.inverse,
                        position: SIMD3(t.columns.3.x, t.columns.3.y, t.columns.3.z),
                        fx: k[0][0] * s, fy: k[1][1] * s, cx: k[2][0] * s, cy: k[2][1] * s)
    }

    /// Décor scanné, coloré. Le calcul lourd est fait hors du fil principal.
    public func capture() async -> PaintedMesh? {
        guard let frame = view?.session.currentFrame else { return nil }
        var vertices: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var triangles: [Triangle] = []
        for case let anchor as ARMeshAnchor in frame.anchors {
            let g = anchor.geometry
            let base = vertices.count
            let t = anchor.transform
            let vb = g.vertices, nb = g.normals
            let vptr = vb.buffer.contents(), nptr = nb.buffer.contents()
            for i in 0..<vb.count {
                let v = vptr.advanced(by: vb.offset + vb.stride * i).assumingMemoryBound(to: Float.self)
                let n = nptr.advanced(by: nb.offset + nb.stride * i).assumingMemoryBound(to: Float.self)
                let w = t * SIMD4<Float>(v[0], v[1], v[2], 1)
                let wn = t * SIMD4<Float>(n[0], n[1], n[2], 0)
                vertices.append(SIMD3(w.x, w.y, w.z))
                normals.append(simd_normalize(SIMD3(wn.x, wn.y, wn.z)))
            }
            let f = g.faces
            guard f.indexCountPerPrimitive == 3 else { continue }
            let fptr = f.buffer.contents()
            for i in 0..<f.count {
                var idx = [0, 0, 0]
                for k in 0..<3 {
                    let o = (i * 3 + k) * f.bytesPerIndex
                    idx[k] = f.bytesPerIndex == 4 ? Int(fptr.load(fromByteOffset: o, as: UInt32.self))
                                                  : Int(fptr.load(fromByteOffset: o, as: UInt16.self))
                }
                triangles.append(Triangle(base + idx[0], base + idx[1], base + idx[2]))
            }
        }
        guard !triangles.isEmpty else { return nil }
        let frames = keyframes
        return await Task.detached(priority: .userInitiated) {
            Self.colorize(vertices: vertices, normals: normals, triangles: triangles, keyframes: frames)
        }.value
    }

    nonisolated static func colorize(vertices: [SIMD3<Float>], normals: [SIMD3<Float>], triangles: [Triangle],
                                     keyframes: [Keyframe]) -> PaintedMesh {
        var colors = [RGB](repeating: .gray, count: vertices.count)
        for (i, p) in vertices.enumerated() {
            var best: (score: Float, color: RGB)?
            for k in keyframes {
                let toCam = k.position - p
                let dist = simd_length(toCam)
                guard dist > 0.05 else { continue }
                let facing = simd_dot(normals[i], toCam / dist)
                guard facing > 0.2 else { continue }
                let c = k.worldToCamera * SIMD4<Float>(p.x, p.y, p.z, 1)
                guard c.z < -0.05 else { continue }
                let u = k.cx + k.fx * (c.x / -c.z)
                let v = k.cy - k.fy * (c.y / -c.z)
                guard u >= 0, v >= 0, u < Float(k.width - 1), v < Float(k.height - 1) else { continue }
                // Plutôt de face, plutôt près, plutôt au centre de l'image.
                let du = abs(u / Float(k.width) - 0.5), dv = abs(v / Float(k.height) - 0.5)
                let score = facing / dist * (1.2 - du - dv)
                if best == nil || score > best!.score {
                    let q = (Int(v) * k.width + Int(u)) * 3
                    best = (score, RGB(Double(k.rgb[q]) / 255, Double(k.rgb[q + 1]) / 255, Double(k.rgb[q + 2]) / 255))
                }
            }
            if let best { colors[i] = best.color }
        }
        // Mètres, y vers le haut → millimètres, z vers le haut.
        let mesh = Mesh(vertices: vertices.map { Vec3(Double($0.x) * 1000, Double(-$0.z) * 1000, Double($0.y) * 1000) },
                        triangles: triangles)
        let triangleColors = triangles.map { t -> RGB in
            let a = colors[t.a], b = colors[t.b], c = colors[t.c]
            return RGB((a.r + b.r + c.r) / 3, (a.g + b.g + c.g) / 3, (a.b + b.b + c.b) / 3)
        }
        return PaintedMesh(mesh: mesh, triangleColors: triangleColors)
    }
}

#if !targetEnvironment(simulator)
/// Vue caméra du scan de décor : le maillage se dessine en direct.
public struct SpaceScanView: UIViewRepresentable {
    let scanner: SpaceScanner
    public init(scanner: SpaceScanner) { self.scanner = scanner }

    public func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        view.renderOptions.insert(.disableMotionBlur)
        scanner.attach(view)
        return view
    }

    public func updateUIView(_ uiView: ARView, context: Context) {}

    public static func dismantleUIView(_ uiView: ARView, coordinator: ()) {
        uiView.session.pause()
    }
}
#else
public struct SpaceScanView: View {
    public init(scanner: SpaceScanner) {}
    public var body: some View {
        ContentUnavailableView("Scan indisponible", systemImage: "camera.metering.unknown",
                               description: Text("Le scan de décor fonctionne uniquement sur un iPhone Pro."))
    }
}
#endif
#endif
