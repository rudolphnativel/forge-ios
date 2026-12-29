import Foundation
import GeometryKit

#if os(iOS) && !targetEnvironment(simulator)
import ARKit
import CoreImage
import CoreMotion
import Observation
import RealityKit
import SwiftUI
import UIKit

/// Scan libre d'un objet : on tourne comme on veut, le maillage LiDAR se dessine en direct,
/// un dôme de points autour de l'objet s'allume à mesure que chaque angle est vu.
///
/// À chaque nouvel angle, l'iPhone garde une photo et sa carte de profondeur LiDAR.
/// À la fin, la reconstruction d'Apple recalcule l'objet à partir des photos ; la profondeur
/// donne l'échelle réelle et sert à masquer tout ce qui n'est pas l'objet (table, fond).
@MainActor
@Observable
public final class FreeScanner {
    public enum Phase: Equatable {
        case aiming          // toucher l'objet pour le désigner
        case scanning
        case reconstructing(Double)
        case done(URL)
        case failed(String)
    }

    public private(set) var phase: Phase = .aiming
    public private(set) var coverage: ScanCoverage?
    public private(set) var photoCount = 0
    public private(set) var hint = "Touche l'objet sur l'écran"
    /// Rayon de la zone gardée autour de l'objet, en mètres (réglable avant de commencer).
    public var radius: Float = 0.12

    /// Nombre maximal de photos gardées.
    static let maxPhotos = 220

    @ObservationIgnored private weak var view: ARView?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var center: SIMD3<Float>?
    @ObservationIgnored private var dome: AnchorEntity?
    @ObservationIgnored private var dots: [ScanCoverage.Cell: ModelEntity] = [:]
    @ObservationIgnored private var lastPose: simd_float4x4?
    @ObservationIgnored private var lastShotPose: simd_float4x4?
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let context = CIContext()
    /// Maillage LiDAR de l'objet, gardé à la fin du scan : repli si le recalcul des photos échoue.
    @ObservationIgnored private var lidarMesh: Mesh?
    /// Couverture au moment de terminer, pour la note du scan.
    public private(set) var finalCoverage: ScanCoverage?
    /// Le modèle vient du LiDAR seul (moins fin) : le recalcul des photos n'a pas abouti.
    public private(set) var usedLidarOnly = false

    public init() {}

    func attach(_ view: ARView) {
        self.view = view
        run()
    }

    private func run() {
        guard let view else { return }
        let config = ARWorldTrackingConfiguration()
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            config.frameSemantics.insert(.sceneDepth)
        }
        config.planeDetection = [.horizontal]
        config.environmentTexturing = .none
        // Le maillage LiDAR en fil de fer : des points reliés par des lignes, en direct.
        view.debugOptions.insert(.showSceneUnderstanding)
        view.session.run(config, options: [.resetTracking, .removeExistingAnchors])
    }

    /// L'utilisateur touche l'objet : on pose le dôme autour, au ras de la table.
    public func designate(at point: CGPoint) {
        guard let view, phase == .aiming else { return }
        guard let hit = view.raycast(from: point, allowing: .estimatedPlane, alignment: .any).first else {
            hint = "Je ne trouve pas de surface ici : vise l'objet de plus près"
            return
        }
        let p = SIMD3(hit.worldTransform.columns.3.x, hit.worldTransform.columns.3.y, hit.worldTransform.columns.3.z)
        // La table : le plan horizontal détecté juste sous le point touché, sinon le point lui-même.
        var tableY = p.y
        if let frame = view.session.currentFrame {
            let below = frame.anchors.compactMap { $0 as? ARPlaneAnchor }
                .filter { $0.alignment == .horizontal }
                .map { $0.transform.columns.3.y }
                .filter { $0 <= p.y + 0.005 && $0 > p.y - 0.4 }
            if let top = below.max() { tableY = top }
        }
        let c = SIMD3(p.x, tableY, p.z)
        center = c
        coverage = ScanCoverage(center: Self.mm(c))
        buildDome(at: c)
        startFolder()
        phase = .scanning
        hint = "Tourne autour de l'objet, à sa hauteur"
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    /// Recommence la désignation (objet mal visé).
    public func restart() {
        timer?.invalidate()
        dome?.removeFromParent()
        dome = nil
        dots = [:]
        center = nil
        coverage = nil
        finalCoverage = nil
        lidarMesh = nil
        usedLidarOnly = false
        photoCount = 0
        lastPose = nil
        lastShotPose = nil
        phase = .aiming
        hint = "Touche l'objet sur l'écran"
        run()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        task?.cancel()
        view?.session.pause()
    }

    // MARK: Dôme

    private func buildDome(at c: SIMD3<Float>) {
        dome?.removeFromParent()
        let anchor = AnchorEntity(world: c)
        let r = Double(radius) * 1000 * 1.6
        dots = [:]
        for point in ScanCoverage.domePoints(center: .zero, radius: r) {
            let dot = ModelEntity(mesh: .generateSphere(radius: 0.004),
                                  materials: [UnlitMaterial(color: UIColor.white.withAlphaComponent(0.55))])
            // Repère GeometryKit (mm, z en haut) → ARKit (m, y en haut).
            dot.position = SIMD3(Float(point.position.x / 1000), Float(point.position.z / 1000), Float(-point.position.y / 1000))
            anchor.addChild(dot)
            dots[point.cell] = dot
        }
        view?.scene.addAnchor(anchor)
        dome = anchor
    }

    private func light(_ cell: ScanCoverage.Cell) {
        guard let dot = dots[cell] else { return }
        dot.model?.materials = [UnlitMaterial(color: UIColor(red: 0.96, green: 0.45, blue: 0.10, alpha: 1))]
        dot.scale = SIMD3(repeating: 1.6)
    }

    // MARK: Prises de vue

    private func tick() {
        guard phase == .scanning, let frame = view?.session.currentFrame, let c = center, var cov = coverage else { return }
        guard case .normal = frame.camera.trackingState else {
            hint = "Bouge plus lentement, l'iPhone se repère"
            return
        }
        let pose = frame.camera.transform
        let position = SIMD3(pose.columns.3.x, pose.columns.3.y, pose.columns.3.z)
        defer { lastPose = pose }
        if let last = lastPose, simd_distance(position, Self.position(last)) > 0.06 {
            hint = "Plus lentement"
            return
        }
        let distance = simd_distance(position, c)
        if distance < radius + 0.08 { hint = "Recule un peu"; return }
        if distance > 0.9 { hint = "Rapproche-toi"; return }
        guard photoCount < Self.maxPhotos else {
            hint = "Assez de photos : termine le scan"
            return
        }
        // La case ne compte que si la photo est vraiment gardée.
        let newCell = cov.record(camera: Self.mm(position))
        var due = newCell
        if !due, let shot = lastShotPose {
            // Une photo de plus quand on a bien bougé, même dans une case déjà vue.
            let moved = simd_distance(position, Self.position(shot))
            let turned = acos(min(max(simd_dot(Self.forward(pose), Self.forward(shot)), -1), 1))
            due = moved > 0.07 || turned > 0.2
        } else if lastShotPose == nil {
            due = true
        }
        if due {
            guard save(frame) else { return }
            lastShotPose = pose
            photoCount += 1
            coverage = cov
            if newCell, let cell = ScanCoverage.cell(camera: Self.mm(position), center: Self.mm(c)) { light(cell) }
        }
        hint = cov.nextHint ?? "C'est bon : tu peux terminer"
    }

    private func startFolder() {
        let base = URL.documentsDirectory.appending(path: "Captures/\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: base.appending(path: "Photos", directoryHint: .isDirectory),
                                                 withIntermediateDirectories: true)
        folder = base
        ForgeLog.write("Scan libre : dossier \(base.lastPathComponent)")
    }

    /// Garde la photo (JPEG), la profondeur LiDAR et le masque de l'objet tirés de la profondeur.
    private func save(_ frame: ARFrame) -> Bool {
        guard let folder, let c = center, let depth = frame.sceneDepth?.depthMap else { return false }
        let index = photoCount
        let photos = folder.appending(path: "Photos", directoryHint: .isDirectory)
        let image = CIImage(cvPixelBuffer: frame.capturedImage)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = context.jpegRepresentation(of: image, colorSpace: space, options: [:]) else { return false }
        let w = CVPixelBufferGetWidth(depth), h = CVPixelBufferGetHeight(depth)
        CVPixelBufferLockBaseAddress(depth, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depth, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(depth) else { return false }
        let row = CVPixelBufferGetBytesPerRow(depth)
        var meters = [Float](repeating: 0, count: w * h)
        var mask = [UInt8](repeating: 0, count: w * h)
        let k = frame.camera.intrinsics
        let imageWidth = Float(CVPixelBufferGetWidth(frame.capturedImage))
        let s = Float(w) / imageWidth
        let fx = k[0][0] * s, fy = k[1][1] * s, cx = k[2][0] * s, cy = k[2][1] * s
        let t = frame.camera.transform
        var inside = 0
        for j in 0..<h {
            let line = base.advanced(by: j * row).assumingMemoryBound(to: Float32.self)
            for i in 0..<w {
                let d = line[i]
                meters[j * w + i] = d
                guard d.isFinite, d > 0 else { continue }
                // Point de la carte de profondeur → monde (caméra ARKit : regarde vers -z, y en haut).
                let pc = SIMD4<Float>((Float(i) - cx) / fx * d, -(Float(j) - cy) / fy * d, -d, 1)
                let pw = t * pc
                let p = SIMD3(pw.x, pw.y, pw.z)
                if p.y > c.y + 0.003, simd_distance(p, c) < radius {
                    mask[j * w + i] = 255
                    inside += 1
                }
            }
        }
        // Presque rien dans la zone : l'objet n'est pas dans le cadre, la photo ne sert pas.
        guard inside > w * h / 100 else {
            hint = "Garde l'objet au centre de l'écran"
            return false
        }
        let name = String(format: "%04d", index)
        do {
            try jpeg.write(to: photos.appending(path: "\(name).jpg"))
            try meters.withUnsafeBytes { try Data($0).write(to: photos.appending(path: "\(name).depth")) }
            try Data(mask).write(to: photos.appending(path: "\(name).mask"))
            // Gravité dans le repère de l'appareil (CoreMotion), en g, pour aider à relier les photos.
            let g = simd_mul(simd_inverse(t), SIMD4<Float>(0, -1, 0, 0))
            let meta = StoredSamples.Meta(depthWidth: w, depthHeight: h, gravity: [Double(g.y), Double(-g.x), Double(g.z)])
            try JSONEncoder().encode(meta).write(to: photos.appending(path: "\(name).json"))
        } catch {
            return false
        }
        return true
    }

    // MARK: Reconstruction

    public func finish() {
        guard let folder, photoCount >= 20 else {
            hint = "Encore quelques photos : tourne autour de l'objet"
            return
        }
        timer?.invalidate()
        if let frame = view?.session.currentFrame, let c = center {
            lidarMesh = Self.lidarMesh(from: frame, center: c, radius: radius)
        }
        finalCoverage = coverage
        view?.session.pause()
        phase = .reconstructing(0)
        let output = folder.appending(path: "piece.usdz")
        let samples = StoredSamples(folder: folder.appending(path: "Photos", directoryHint: .isDirectory), count: photoCount)
        ForgeLog.write("Scan libre : reconstruction de \(photoCount) photos")
        task = Task { [weak self] in
            do {
                var config = PhotogrammetrySession.Configuration()
                config.sampleOrdering = .unordered
                config.featureSensitivity = .high
                config.isObjectMaskingEnabled = true
                let session = try PhotogrammetrySession(input: samples, configuration: config)
                try session.process(requests: [.modelFile(url: output)])
                for try await event in session.outputs {
                    switch event {
                    case .requestProgress(_, let fraction):
                        self?.phase = .reconstructing(fraction)
                    case .requestComplete:
                        self?.phase = .done(output)
                    case .requestError(_, let error):
                        ForgeLog.write("Scan libre : reconstruction en erreur : \(error)")
                        self?.fallBackToLidar(folder: folder, reason: error.localizedDescription)
                    case .processingCancelled:
                        self?.phase = .failed("Reconstruction annulée.")
                    default:
                        break
                    }
                }
                if case .reconstructing = self?.phase { self?.phase = .done(output) }
            } catch {
                ForgeLog.write("Scan libre : reconstruction impossible : \(error)")
                self?.fallBackToLidar(folder: folder, reason: error.localizedDescription)
            }
        }
    }

    /// Le recalcul des photos a échoué : on rend quand même la pièce, tirée du maillage LiDAR.
    private func fallBackToLidar(folder: URL, reason: String) {
        guard let mesh = lidarMesh, mesh.triangles.count >= 50 else {
            phase = .failed("Reconstruction impossible : \(reason)")
            return
        }
        let cleaned = ScanCleanup.removingTable(from: mesh) ?? mesh.placedOnBed()
        let url = folder.appending(path: "piece-lidar.stl")
        do {
            try MeshExporter.binarySTL(cleaned, header: "Forge LiDAR").write(to: url)
            usedLidarOnly = true
            phase = .done(url)
        } catch {
            phase = .failed("Reconstruction impossible : \(reason)")
        }
    }

    /// Triangles du maillage LiDAR dans la zone de l'objet, au-dessus de la table (mm, z en haut).
    static func lidarMesh(from frame: ARFrame, center c: SIMD3<Float>, radius: Float) -> Mesh {
        var mesh = Mesh()
        for case let anchor as ARMeshAnchor in frame.anchors {
            let g = anchor.geometry
            let t = anchor.transform
            let vb = g.vertices
            let vptr = vb.buffer.contents()
            var world: [SIMD3<Float>] = []
            world.reserveCapacity(vb.count)
            for i in 0..<vb.count {
                let v = vptr.advanced(by: vb.offset + vb.stride * i).assumingMemoryBound(to: Float.self)
                let w = t * SIMD4<Float>(v[0], v[1], v[2], 1)
                world.append(SIMD3(w.x, w.y, w.z))
            }
            let f = g.faces
            guard f.indexCountPerPrimitive == 3 else { continue }
            let fptr = f.buffer.contents()
            for i in 0..<f.count {
                var idx: [Int] = [0, 0, 0]
                for k in 0..<3 {
                    let o = (i * 3 + k) * f.bytesPerIndex
                    idx[k] = f.bytesPerIndex == 4 ? Int(fptr.load(fromByteOffset: o, as: UInt32.self))
                                                  : Int(fptr.load(fromByteOffset: o, as: UInt16.self))
                }
                let p = idx.map { world[$0] }
                let centroid: SIMD3<Float> = (p[0] + p[1] + p[2]) / 3
                // On garde un peu de table : elle sert à retrouver le plan et sera retirée.
                guard simd_distance(centroid, c) < radius * 1.1, centroid.y > c.y - 0.01 else { continue }
                let base = mesh.vertices.count
                mesh.vertices += p.map { mm($0) }
                mesh.triangles.append(Triangle(base, base + 1, base + 2))
            }
        }
        return mesh.welded(tolerance: 0.5)
    }

    // MARK: Outils

    /// ARKit (m, y en haut) → GeometryKit (mm, z en haut).
    static func mm(_ p: SIMD3<Float>) -> Vec3 {
        Vec3(Double(p.x) * 1000, Double(-p.z) * 1000, Double(p.y) * 1000)
    }

    static func position(_ m: simd_float4x4) -> SIMD3<Float> { SIMD3(m.columns.3.x, m.columns.3.y, m.columns.3.z) }

    static func forward(_ m: simd_float4x4) -> SIMD3<Float> { -SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z) }
}

/// Photos du scan libre relues depuis le disque une par une, pour ne pas tout garder en mémoire.
struct StoredSamples: Sequence, Sendable {
    struct Meta: Codable, Sendable {
        var depthWidth: Int
        var depthHeight: Int
        var gravity: [Double]
    }

    let folder: URL
    let count: Int

    func makeIterator() -> AnyIterator<PhotogrammetrySample> {
        var index = 0
        let folder = self.folder, count = self.count
        return AnyIterator {
            while index < count {
                defer { index += 1 }
                if let sample = Self.load(folder: folder, index: index) { return sample }
            }
            return nil
        }
    }

    static func load(folder: URL, index: Int) -> PhotogrammetrySample? {
        let name = String(format: "%04d", index)
        guard let image = CIImage(contentsOf: folder.appending(path: "\(name).jpg")),
              let metaData = try? Data(contentsOf: folder.appending(path: "\(name).json")),
              let meta = try? JSONDecoder().decode(Meta.self, from: metaData),
              let depthData = try? Data(contentsOf: folder.appending(path: "\(name).depth")),
              let maskData = try? Data(contentsOf: folder.appending(path: "\(name).mask")) else { return nil }
        let width = Int(image.extent.width), height = Int(image.extent.height)
        guard let rgba = pixelBuffer(width: width, height: height, format: kCVPixelFormatType_32BGRA) else { return nil }
        CIContext().render(image, to: rgba)
        var sample = PhotogrammetrySample(id: index, image: rgba)

        let dw = meta.depthWidth, dh = meta.depthHeight
        if depthData.count == dw * dh * 4, let depth = pixelBuffer(width: dw, height: dh, format: kCVPixelFormatType_DepthFloat32) {
            CVPixelBufferLockBaseAddress(depth, [])
            if let base = CVPixelBufferGetBaseAddress(depth) {
                let row = CVPixelBufferGetBytesPerRow(depth)
                depthData.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
                    guard let from = src.baseAddress else { return }
                    let bytes: Int = dw * 4
                    for j in 0..<dh {
                        memcpy(base.advanced(by: j * row), from.advanced(by: j * bytes), bytes)
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(depth, [])
            sample.depthDataMap = depth
        }

        // Masque à la taille de la photo (agrandi depuis la carte de profondeur).
        if maskData.count == dw * dh, let mask = pixelBuffer(width: width, height: height, format: kCVPixelFormatType_OneComponent8) {
            CVPixelBufferLockBaseAddress(mask, [])
            if let base = CVPixelBufferGetBaseAddress(mask) {
                let row = CVPixelBufferGetBytesPerRow(mask)
                let m: [UInt8] = Array(maskData)
                let lastRow: Int = dh - 1, lastColumn: Int = dw - 1
                for y in 0..<height {
                    let line: UnsafeMutablePointer<UInt8> = base.advanced(by: y * row).assumingMemoryBound(to: UInt8.self)
                    let sy: Int = Swift.min(y * dh / height, lastRow)
                    let start: Int = sy * dw
                    for x in 0..<width {
                        let sx: Int = Swift.min(x * dw / width, lastColumn)
                        line[x] = m[start + sx]
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(mask, [])
            sample.objectMask = mask
        }

        if meta.gravity.count == 3 {
            sample.gravity = CMAcceleration(x: meta.gravity[0], y: meta.gravity[1], z: meta.gravity[2])
        }
        return sample
    }

    static func pixelBuffer(width: Int, height: Int, format: OSType) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, format, attrs, &buffer)
        return buffer
    }
}

/// Vue caméra du scan libre : maillage LiDAR en direct et dôme de points autour de l'objet.
public struct FreeScanView: UIViewRepresentable {
    let scanner: FreeScanner
    public init(scanner: FreeScanner) { self.scanner = scanner }

    public func makeCoordinator() -> Coordinator { Coordinator(scanner: scanner) }

    public func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        view.renderOptions.insert(.disableMotionBlur)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        view.addGestureRecognizer(tap)
        scanner.attach(view)
        return view
    }

    public func updateUIView(_ uiView: ARView, context: Context) {}

    public static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        uiView.session.pause()
    }

    @MainActor
    public final class Coordinator: NSObject {
        let scanner: FreeScanner
        init(scanner: FreeScanner) { self.scanner = scanner }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view else { return }
            scanner.designate(at: gesture.location(in: view))
        }
    }
}
#endif
