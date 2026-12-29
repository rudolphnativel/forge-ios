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

/// Scan libre d'un objet : on touche l'objet, une boîte mesurée par le LiDAR se pose autour ;
/// on tourne comme on veut, un dôme de points s'allume à mesure que chaque angle est vu, et un
/// filet se tisse sur la pièce seule à partir des profondeurs fusionnées (`DepthFusion`).
///
/// À chaque nouvel angle, l'iPhone garde une photo et sa carte de profondeur LiDAR (écrites hors
/// du fil de l'écran). À la fin, la reconstruction d'Apple recalcule l'objet à partir des photos ;
/// la profondeur donne l'échelle, la boîte projetée dans chaque photo écarte la table et le fond.
/// Tout est gardé dans un brouillon : un calcul raté se relance sans refaire le tour.
@MainActor
@Observable
public final class FreeScanner {
    public enum Phase: Equatable {
        case aiming          // toucher l'objet pour le désigner
        case scanning
        case interrupted     // appel, verrouillage : « Reprendre »
        case reconstructing(Double)
        case done(URL)
        case failed(String)
    }

    public private(set) var phase: Phase = .aiming
    public private(set) var coverage: ScanCoverage?
    public private(set) var photoCount = 0
    public private(set) var hint = "Touche l'objet sur l'écran"
    /// Boîte de l'objet, mesurée au toucher.
    public private(set) var box: ObjectBox?
    /// Couverture au moment de terminer, pour la note du scan.
    public private(set) var finalCoverage: ScanCoverage?
    /// Le modèle vient du LiDAR seul (moins fin) : le recalcul des photos n'a pas abouti.
    public private(set) var usedLidarOnly = false
    /// Garder l'essai complet dans Fichiers › Forge › Essais.
    public var keepTake = false
    /// Dossier de l'essai gardé, une fois copié.
    public private(set) var keptTake: URL?

    /// Nombre maximal de photos gardées.
    static let maxPhotos = 220

    @ObservationIgnored private weak var view: ARView?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var dome: AnchorEntity?
    @ObservationIgnored private var dots: [ScanCoverage.Cell: ModelEntity] = [:]
    @ObservationIgnored private var lastPose: simd_float4x4?
    @ObservationIgnored private var lastShotPose: simd_float4x4?
    @ObservationIgnored private var draft: URL?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var take: ScanTake?
    @ObservationIgnored private var started = Date()
    @ObservationIgnored private var writing = false
    @ObservationIgnored private var lastRefusal = ""
    @ObservationIgnored private var watcher: Watcher?
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private let writer = TakeWriter()
    /// Maillage LiDAR de l'objet, gardé à la fin du scan : repli si le recalcul des photos échoue.
    @ObservationIgnored private var lidarMesh: Mesh?
    /// Le repli est la surface fusionnée (déjà sans table) plutôt que le maillage de la salle.
    @ObservationIgnored private var lidarIsFused = false

    /// Feu vert (trois secondes après le toucher) : verdict, cause et remède.
    public private(set) var seeVerdict: SeeCheck.Verdict?
    public private(set) var seeCause: String?
    /// Surface de la pièce vue par le laser (filet).
    public private(set) var surfaceCoverage: SurfaceCoverage?
    public private(set) var finalSurface: SurfaceCoverage?
    /// Réponse « creuse · pleine · je ne sais pas » (nil tant qu'elle n'est pas donnée).
    public private(set) var hollow: Hollow?

    public enum Hollow: String, CaseIterable, Sendable {
        case hollow = "creuse", solid = "pleine", unknown = "je ne sais pas"
        public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    }

    @ObservationIgnored private var fusion: FusionWorker?
    @ObservationIgnored private var fusing = false
    @ObservationIgnored private var lastFuse = Date.distantPast
    @ObservationIgnored private var seeCheck = SeeCheck()
    @ObservationIgnored private var net: ModelEntity?
    @ObservationIgnored private var gapMarker: ModelEntity?
    @ObservationIgnored private var netAnchor: AnchorEntity?

    public init() {
        ScanDrafts.purgeOld()
    }

    func attach(_ view: ARView) {
        self.view = view
        run(reset: true)
    }

    private func run(reset: Bool) {
        guard let view else { return }
        let w = Watcher { [weak self] event in self?.sessionEvent(event) }
        watcher = w
        view.session.delegate = w
        let config = ARWorldTrackingConfiguration()
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            config.frameSemantics.insert(.sceneDepth)
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
            config.frameSemantics.insert(.smoothedSceneDepth)
        }
        config.environmentTexturing = .none
        // Le filet affiché est celui de la pièce seule (fusion des profondeurs), pas celui de la salle.
        view.debugOptions.remove(.showSceneUnderstanding)
        view.session.run(config, options: reset ? [.resetTracking, .removeExistingAnchors] : [])
        if motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive {
            motion.deviceMotionUpdateInterval = 1.0 / 30
            motion.startDeviceMotionUpdates()
        }
    }

    // MARK: Désigner l'objet

    /// L'utilisateur touche l'objet : la profondeur du LiDAR donne le point, le plan de la table
    /// et l'objet ; une boîte se pose autour, à sa taille.
    public func designate(at screenPoint: CGPoint) {
        guard let view, phase == .aiming, let frame = view.session.currentFrame else { return }
        guard ScanDrafts.hasRoom else {
            hint = "Il faut au moins 1 Go libre sur l'iPhone : fais de la place dans Réglages › Scans"
            return
        }
        guard let depth = Self.depthFrame(from: frame),
              let tapped = Self.depthPoint(at: screenPoint, in: view, frame: frame, depth: depth) else {
            hint = "Je ne mesure rien à cet endroit : vise l'objet de plus près (30 à 50 cm)"
            ForgeLog.write("Scan libre : toucher sans profondeur")
            return
        }
        let cloud = depth.points(step: 2)
        let valid = Double(cloud.count) / Double(max(depth.depth.count / 4, 1))
        guard let floor = PlaneFit.robust(cloud.filter { $0.z < tapped.z + 30 }, tolerance: 6) else {
            hint = valid < 0.5 ? "La table est trop sombre ou brillante : glisse une feuille de journal dessous"
                               : "Je ne trouve pas la table : recule un peu pour la voir autour de l'objet"
            ForgeLog.write("Scan libre : pas de table trouvée (part mesurée \(Int(valid * 100)) %)")
            return
        }
        guard let found = ObjectBox.find(points: cloud, floor: floor, tapped: tapped) else {
            hint = valid < 0.5 ? "Je vois mal l'objet : glisse une feuille de journal dessous, un peu de talc s'il est transparent"
                               : "Je ne trouve pas d'objet ici : touche-le en plein milieu"
            ForgeLog.write("Scan libre : pas d'objet au toucher (part mesurée \(Int(valid * 100)) %)")
            return
        }
        do {
            draft = try ScanDrafts.newDraft()
        } catch {
            hint = "Impossible de préparer le dossier du scan"
            return
        }
        box = found
        coverage = ScanCoverage(center: found.base)
        take = ScanTake(appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?",
                        device: UIDevice.current.model, box: found)
        started = Date()
        buildDome(for: found)
        fusion = FusionWorker(box: found)
        seeCheck = SeeCheck()
        seeVerdict = nil
        seeCause = nil
        surfaceCoverage = nil
        phase = .scanning
        let s = found.size
        hint = "Objet de \(Int(s.x.rounded())) × \(Int(s.y.rounded())) × \(Int(s.z.rounded())) mm : tourne autour, à sa hauteur"
        ForgeLog.write("Scan libre : boîte \(Int(s.x)) × \(Int(s.y)) × \(Int(s.z)) mm, dossier \(draft?.lastPathComponent ?? "?")")
        startTimer()
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    /// Recommence la désignation (objet mal visé). Le brouillon commencé est effacé.
    public func restart() {
        timer?.invalidate()
        task?.cancel()
        if let draft { try? FileManager.default.removeItem(at: draft) }
        dome?.removeFromParent()
        dome = nil
        dots = [:]
        draft = nil
        box = nil
        take = nil
        coverage = nil
        finalCoverage = nil
        lidarMesh = nil
        lidarIsFused = false
        usedLidarOnly = false
        fusion = nil
        fusing = false
        lastFuse = .distantPast
        seeVerdict = nil
        seeCause = nil
        surfaceCoverage = nil
        finalSurface = nil
        hollow = nil
        netAnchor?.removeFromParent()
        netAnchor = nil
        net = nil
        gapMarker = nil
        keptTake = nil
        photoCount = 0
        lastPose = nil
        lastShotPose = nil
        phase = .aiming
        hint = "Touche l'objet sur l'écran"
        run(reset: true)
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        motion.stopDeviceMotionUpdates()
        view?.session.pause()
    }

    // MARK: Interruptions

    enum SessionEvent: Sendable { case interrupted, resumed, failed(String) }

    private func sessionEvent(_ event: SessionEvent) {
        switch event {
        case .interrupted: pause(reason: "caméra interrompue")
        case .resumed: if phase == .interrupted { hint = "Touche « Reprendre » pour continuer le tour" }
        case .failed(let text):
            ForgeLog.write("Scan libre : erreur ARKit : \(text)")
            pause(reason: text)
        }
    }

    /// Appel, verrouillage, app en arrière-plan : on garde tout et on attend « Reprendre ».
    public func pause(reason: String) {
        guard phase == .scanning else { return }
        timer?.invalidate()
        phase = .interrupted
        hint = "Scan en pause : \(photoCount) photos gardées"
        ForgeLog.write("Scan libre : pause (\(reason)), \(photoCount) photos")
        saveTake()
    }

    public func resume() {
        guard phase == .interrupted else { return }
        run(reset: false)
        lastPose = nil
        phase = .scanning
        hint = "Reprends le tour là où tu t'étais arrêté"
        ForgeLog.write("Scan libre : reprise")
        startTimer()
    }

    // MARK: Dôme et boîte

    private func buildDome(for box: ObjectBox) {
        dome?.removeFromParent()
        let anchor = AnchorEntity(world: Self.ark(box.base))
        let radius = max(box.halfU, box.halfV, box.height) * 1.5 + 40
        dots = [:]
        for point in ScanCoverage.domePoints(center: .zero, radius: radius) {
            let dot = ModelEntity(mesh: .generateSphere(radius: 0.006),
                                  materials: [UnlitMaterial(color: UIColor.white.withAlphaComponent(0.7))])
            dot.position = Self.arkVector(point.position) / 1000
            anchor.addChild(dot)
            dots[point.cell] = dot
        }
        // La boîte de l'objet, en verre orangé, posée sur la table.
        let u: SIMD3<Float> = simd_normalize(Self.arkVector(box.floor.u))
        let n: SIMD3<Float> = simd_normalize(Self.arkVector(box.floor.normal))
        let z: SIMD3<Float> = simd_normalize(simd_cross(u, n))
        let size = SIMD3<Float>(Float(box.halfU * 2 / 1000), Float(box.height / 1000), Float(box.halfV * 2 / 1000))
        let shell = ModelEntity(mesh: .generateBox(size: size, cornerRadius: 0.004),
                                materials: [UnlitMaterial(color: UIColor(red: 0.96, green: 0.45, blue: 0.10, alpha: 0.12))])
        shell.orientation = simd_quatf(simd_float3x3(columns: (u, n, z)))
        shell.position = n * Float(box.height / 2000)
        anchor.addChild(shell)
        view?.scene.addAnchor(anchor)
        dome = anchor
    }

    private func light(_ cell: ScanCoverage.Cell) {
        guard let dot = dots[cell] else { return }
        dot.model?.materials = [UnlitMaterial(color: UIColor(red: 0.96, green: 0.45, blue: 0.10, alpha: 1))]
        dot.scale = SIMD3(repeating: 1.5)
    }

    // MARK: Prises de vue

    private func refuse(_ reason: String, hint text: String) {
        hint = text
        if reason != lastRefusal {
            ForgeLog.write("Scan libre : prise refusée (\(reason))")
            lastRefusal = reason
        }
    }

    private func tick() {
        guard phase == .scanning, let frame = view?.session.currentFrame, let box, var cov = coverage else { return }
        guard case .normal = frame.camera.trackingState else {
            refuse("suivi limité", hint: "Bouge plus lentement, l'iPhone se repère")
            return
        }
        if ProcessInfo.processInfo.thermalState == .critical {
            refuse("chauffe", hint: "L'iPhone chauffe : termine le scan ou fais une pause")
            return
        }
        let pose = frame.camera.transform
        let position = Self.position(pose)
        defer { lastPose = pose }
        if let last = lastPose, simd_distance(position, Self.position(last)) > 0.06 {
            refuse("trop rapide", hint: "Plus lentement")
            return
        }
        let depth = Self.depthFrame(from: frame)
        if let depth { feed(depth, box: box) }
        let camera = Self.mm(position)
        let center = box.base + box.floor.normal * (box.height / 2)
        let distance = camera.distance(to: center)
        let reach = max(box.halfU, box.halfV, box.height)
        if distance < reach + 120 { refuse("trop près", hint: "Recule un peu"); return }
        if distance > 900 { refuse("trop loin", hint: "Rapproche-toi"); return }
        guard photoCount < Self.maxPhotos else {
            hint = "Assez de photos : termine le scan"
            return
        }
        // Une prise sautée si la précédente n'est pas encore écrite.
        guard !writing else { return }
        let newCell = cov.record(camera: camera)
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
            guard capture(frame, depth: depth, box: box) else { return }
            lastShotPose = pose
            photoCount += 1
            coverage = cov
            if newCell, let cell = ScanCoverage.cell(camera: camera, center: box.base) { light(cell) }
        }
        hint = surfaceHint ?? cov.nextHint ?? "C'est bon : tu peux terminer"
    }

    /// Ce que le filet dit qu'il manque : le dessus, l'intérieur, la plus grande zone jamais vue.
    private var surfaceHint: String? {
        guard let s = surfaceCoverage, let box else { return nil }
        if !s.topSeen && photoCount >= 8 {
            return hollow == .hollow ? "Passe au-dessus à 30 cm et regarde dedans"
                                     : "Passe au-dessus de la pièce, à 30 cm"
        }
        return s.gapHint(objectCenter: box.base + box.floor.normal * (box.height / 2))
    }

    /// Réponse à « Ta pièce est creuse · pleine · je ne sais pas ».
    public func setHollow(_ answer: Hollow) {
        hollow = answer
        take?.hollow = answer.rawValue
        ForgeLog.write("Scan libre : pièce dite \(answer.rawValue)")
    }

    // MARK: Filet et feu vert

    /// Confie la profondeur au feu vert (trois premières secondes) et à la fusion (deux fois par seconde).
    private func feed(_ depth: DepthFrame, box: ObjectBox) {
        if seeVerdict == nil {
            seeCheck.add(depth, box: box)
            if Date().timeIntervalSince(started) >= 3, seeCheck.frames >= 4 {
                let verdict = seeCheck.verdict
                seeVerdict = verdict
                seeCause = seeCheck.cause
                take?.seeVerdict = verdict.rawValue
                take?.seeMeasures = seeCheck.measures
                let m = seeCheck.measures.sorted { $0.key < $1.key }.map { "\($0.key) \(String(format: "%.2f", $0.value))" }
                ForgeLog.write("Scan libre : feu vert « \(verdict.title) » (\(m.joined(separator: ", ")))")
            }
        }
        guard let fusion, !fusing, Date().timeIntervalSince(lastFuse) >= 0.5 else { return }
        fusing = true
        lastFuse = Date()
        Task { [weak self] in
            let result = await fusion.add(depth)
            guard let self else { return }
            self.fusing = false
            guard self.phase == .scanning else { return }
            self.surfaceCoverage = result.coverage
            self.drawNet(result.mesh, views: result.views, gap: result.coverage.largestGapArea >= 600 ? result.coverage.largestGapCenter : nil)
        }
    }

    /// Dessine le filet de la pièce : traits rouges où le laser n'a rien vu, gris vu une fois, orange bien vu.
    private func drawNet(_ mesh: Mesh, views: [Int], gap: Vec3?) {
        guard let view else { return }
        if netAnchor == nil {
            let anchor = AnchorEntity(world: .zero)
            view.scene.addAnchor(anchor)
            netAnchor = anchor
        }
        guard let netAnchor else { return }
        if let resource = Self.netResource(mesh, views: views) {
            if let net {
                net.model = ModelComponent(mesh: resource, materials: Self.netMaterials)
            } else {
                let entity = ModelEntity(mesh: resource, materials: Self.netMaterials)
                netAnchor.addChild(entity)
                net = entity
            }
        }
        if let gap {
            if gapMarker == nil {
                let marker = ModelEntity(mesh: .generateSphere(radius: 0.008),
                                         materials: [UnlitMaterial(color: UIColor.systemRed.withAlphaComponent(0.9))])
                netAnchor.addChild(marker)
                gapMarker = marker
            }
            gapMarker?.position = Self.ark(gap)
            gapMarker?.isEnabled = true
        } else {
            gapMarker?.isEnabled = false
        }
    }

    static let netMaterials: [any RealityKit.Material] = {
        func lines(_ color: UIColor) -> UnlitMaterial {
            var m = UnlitMaterial(color: color)
            m.triangleFillMode = .lines
            return m
        }
        return [lines(UIColor.systemRed.withAlphaComponent(0.8)),
                lines(UIColor(white: 0.85, alpha: 0.8)),
                lines(UIColor(red: 0.96, green: 0.45, blue: 0.10, alpha: 1))]
    }()

    /// Maillage RealityKit du filet (m, y en haut), une matière par nombre de vues.
    static func netResource(_ mesh: Mesh, views: [Int]) -> MeshResource? {
        guard !mesh.triangles.isEmpty, views.count == mesh.triangles.count else { return nil }
        var positions: [SIMD3<Float>] = []
        positions.reserveCapacity(mesh.vertices.count)
        for v in mesh.vertices { positions.append(ark(v)) }
        var indices: [UInt32] = []
        indices.reserveCapacity(mesh.triangles.count * 3)
        var parts: [UInt32] = []
        parts.reserveCapacity(mesh.triangles.count)
        for (n, t) in mesh.triangles.enumerated() {
            indices.append(UInt32(t.a))
            indices.append(UInt32(t.b))
            indices.append(UInt32(t.c))
            let v = views[n]
            parts.append(v == 0 ? 0 : (v == 1 ? 1 : 2))
        }
        var descriptor = MeshDescriptor(name: "filet")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.primitives = .triangles(indices)
        descriptor.materials = .perFace(parts)
        return try? MeshResource.generate(from: [descriptor])
    }

    /// Prépare la prise (copies légères) et la confie à l'écrivain, hors du fil de l'écran.
    private func capture(_ frame: ARFrame, depth: DepthFrame?, box: ObjectBox) -> Bool {
        guard let draft, let depth else {
            refuse("pas de profondeur", hint: "Je ne mesure rien : rapproche-toi")
            return false
        }
        // L'objet doit être dans le cadre : assez de points mesurés dans la boîte.
        var inside = 0
        for j in stride(from: 0, to: depth.camera.height, by: 4) {
            for i in stride(from: 0, to: depth.camera.width, by: 4) {
                if let p = depth.point(i, j), box.contains(p, above: 2) { inside += 1 }
            }
        }
        guard inside >= 20 else {
            refuse("objet hors du cadre", hint: "Garde l'objet au centre de l'écran")
            return false
        }
        let res = frame.camera.imageResolution
        let cam = Self.camera(of: frame, width: Int(res.width), height: Int(res.height))
        let down = Vec3(0, 0, -1)
        var shot = ScanTake.Shot(index: photoCount, time: Date().timeIntervalSince(started), camera: cam,
                                 depthWidth: depth.camera.width, depthHeight: depth.camera.height, tracking: "normal",
                                 gravityARKit: [down.dot(cam.right), down.dot(cam.up), down.dot(cam.back)],
                                 message: hint)
        if let g = motion.deviceMotion?.gravity { shot.gravityMotion = [g.x, g.y, g.z] }
        take?.shots.append(shot)
        writing = true
        let photos = draft.appending(path: "Photos", directoryHint: .isDirectory)
        let job = TakeWriter.Job(image: PixelBufferBox(frame.capturedImage), depth: depth.depth, confidence: depth.confidence,
                                 folder: photos, name: shot.baseName)
        let writer = self.writer
        let count = photoCount + 1
        Task { [weak self] in
            let ok = await writer.write(job)
            guard let self else { return }
            self.writing = false
            if !ok { ForgeLog.write("Scan libre : écriture de la prise \(job.name) ratée") }
            if count % 20 == 0 { self.saveTake() }
        }
        return true
    }

    private func saveTake() {
        guard let take, let draft else { return }
        try? take.write(to: draft.appending(path: "Photos", directoryHint: .isDirectory))
    }

    // MARK: Fin

    /// Ce qui manque encore (vide si le scan est assez complet).
    public var missing: [String] {
        var list = coverage?.weaknesses ?? ["Rien n'a encore été vu"]
        if let s = surfaceCoverage {
            if !s.topSeen && !list.contains(where: { $0.contains("dessus") }) { list.append("Le dessus n'a pas été vu par le laser") }
            if s.largestGapArea >= 600 { list.append("Une zone de la pièce n'a jamais été vue (point rouge)") }
        }
        if photoCount < 20 { list.insert("Encore quelques photos (\(photoCount) sur 20 au moins)", at: 0) }
        return list
    }

    public var canFinish: Bool { photoCount >= 20 }

    /// Termine le tour et lance le calcul.
    public func finish() {
        guard draft != nil, canFinish else {
            hint = "Encore quelques photos : tourne autour de l'objet"
            return
        }
        timer?.invalidate()
        var roomMesh: Mesh?
        if let frame = view?.session.currentFrame, let box {
            roomMesh = Self.lidarMesh(from: frame, box: box)
        }
        finalCoverage = coverage
        view?.session.pause()
        motion.stopDeviceMotionUpdates()
        saveTake()
        phase = .reconstructing(0)
        let fusion = self.fusion
        task = Task { [weak self] in
            // Le modèle « laser seul » : la surface fusionnée, ou à défaut le maillage de la salle rogné.
            let fused = await fusion?.final()
            guard let self else { return }
            if let fused, fused.mesh.triangles.count >= 50 {
                self.lidarMesh = fused.mesh
                self.lidarIsFused = true
                self.finalSurface = fused.coverage
            } else {
                self.lidarMesh = roomMesh
                self.lidarIsFused = false
                self.finalSurface = self.surfaceCoverage
            }
            ForgeLog.write("Scan libre : fin du tour, \(self.photoCount) photos, note \(self.coverage?.score ?? 0), surface vue \(self.finalSurface?.score ?? 0) %")
            self.reconstruct()
        }
    }

    /// Relance le calcul sur les photos gardées, sans refaire le tour.
    public func retry() {
        guard draft != nil else { return }
        ForgeLog.write("Scan libre : relance du calcul")
        reconstruct()
    }

    private func reconstruct() {
        guard let draft, let take else { return }
        phase = .reconstructing(0)
        let output = draft.appending(path: "piece.usdz")
        let photos = draft.appending(path: "Photos", directoryHint: .isDirectory)
        let samples = StoredSamples(folder: photos, take: take)
        let keep = keepTake
        task = Task { [weak self] in
            // Attendre la dernière écriture.
            while self?.writing == true { try? await Task.sleep(for: .milliseconds(100)) }
            if keep, self?.keptTake == nil, let kept = try? ScanDrafts.keepTake(from: photos) { self?.keptTake = kept }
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
                        self?.succeeded(output)
                    case .requestError(_, let error):
                        ForgeLog.write("Scan libre : reconstruction en erreur : \(error)")
                        self?.fallBackToLidar(reason: error.localizedDescription)
                    case .processingCancelled:
                        self?.phase = .failed("Calcul interrompu. Tes photos sont gardées : « Relancer » le reprend.")
                    default:
                        break
                    }
                }
                if case .reconstructing = self?.phase { self?.succeeded(output) }
            } catch {
                ForgeLog.write("Scan libre : reconstruction impossible : \(error)")
                self?.fallBackToLidar(reason: error.localizedDescription)
            }
        }
    }

    private func succeeded(_ url: URL) {
        phase = .done(url)
        if let draft { ScanDrafts.dropPhotos(of: draft) }
    }

    /// Le recalcul des photos a échoué : on rend quand même la pièce, tirée du maillage LiDAR.
    private func fallBackToLidar(reason: String) {
        let message = "Le calcul n'a pas abouti (\(reason)). Tes photos sont gardées : « Relancer » le reprend."
        guard let draft, let mesh = lidarMesh, mesh.triangles.count >= 50 else {
            phase = .failed(message)
            return
        }
        let cleaned = lidarIsFused ? mesh.placedOnBed() : (ScanCleanup.removingTable(from: mesh) ?? mesh.placedOnBed())
        let url = draft.appending(path: "piece-lidar.stl")
        do {
            try MeshExporter.binarySTL(cleaned, header: "Forge LiDAR").write(to: url)
            usedLidarOnly = true
            phase = .done(url)
        } catch {
            phase = .failed(message)
        }
    }

    /// Triangles du maillage LiDAR dans la boîte de l'objet (mm, z en haut), avec un peu de table.
    static func lidarMesh(from frame: ARFrame, box: ObjectBox) -> Mesh {
        var wide = box
        wide.halfU += 10
        wide.halfV += 10
        var mesh = Mesh()
        for case let anchor as ARMeshAnchor in frame.anchors {
            let g = anchor.geometry
            let t = anchor.transform
            let vb = g.vertices
            let vptr = vb.buffer.contents()
            var world: [Vec3] = []
            world.reserveCapacity(vb.count)
            for i in 0..<vb.count {
                let v = vptr.advanced(by: vb.offset + vb.stride * i).assumingMemoryBound(to: Float.self)
                let w = t * SIMD4<Float>(v[0], v[1], v[2], 1)
                world.append(mm(SIMD3(w.x, w.y, w.z)))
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
                let a = world[idx[0]], b = world[idx[1]], c = world[idx[2]]
                let centroid: Vec3 = (a + b + c) / 3
                guard wide.contains(centroid, above: -8) else { continue }
                let base = mesh.vertices.count
                mesh.vertices += [a, b, c]
                mesh.triangles.append(Triangle(base, base + 1, base + 2))
            }
        }
        return mesh.welded(tolerance: 0.5)
    }

    // MARK: Outils

    /// Carte de profondeur du LiDAR (avec confiance) et sa caméra, en repère GeometryKit.
    static func depthFrame(from frame: ARFrame) -> DepthFrame? {
        guard let data = frame.smoothedSceneDepth ?? frame.sceneDepth else { return nil }
        let map = data.depthMap
        let w = CVPixelBufferGetWidth(map), h = CVPixelBufferGetHeight(map)
        var depth = [Float](repeating: 0, count: w * h)
        CVPixelBufferLockBaseAddress(map, .readOnly)
        if let base = CVPixelBufferGetBaseAddress(map) {
            let row = CVPixelBufferGetBytesPerRow(map)
            for j in 0..<h {
                let line: UnsafeMutablePointer<Float32> = base.advanced(by: j * row).assumingMemoryBound(to: Float32.self)
                for i in 0..<w { depth[j * w + i] = line[i] }
            }
        }
        CVPixelBufferUnlockBaseAddress(map, .readOnly)
        var confidence: [UInt8]?
        if let conf = data.confidenceMap, CVPixelBufferGetWidth(conf) == w, CVPixelBufferGetHeight(conf) == h {
            var c = [UInt8](repeating: 0, count: w * h)
            CVPixelBufferLockBaseAddress(conf, .readOnly)
            if let base = CVPixelBufferGetBaseAddress(conf) {
                let row = CVPixelBufferGetBytesPerRow(conf)
                for j in 0..<h {
                    let line: UnsafeMutablePointer<UInt8> = base.advanced(by: j * row).assumingMemoryBound(to: UInt8.self)
                    for i in 0..<w { c[j * w + i] = line[i] }
                }
            }
            CVPixelBufferUnlockBaseAddress(conf, .readOnly)
            confidence = c
        }
        let res = frame.camera.imageResolution
        let cam = camera(of: frame, width: Int(res.width), height: Int(res.height)).resized(width: w, height: h)
        return DepthFrame(camera: cam, depth: depth, confidence: confidence)
    }

    /// Point (mm, z en haut) mesuré par le LiDAR sous le doigt : moyenne des mesures autour.
    static func depthPoint(at screenPoint: CGPoint, in view: ARView, frame: ARFrame, depth: DepthFrame) -> Vec3? {
        guard view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        let orientation = view.window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
        let toView = frame.displayTransform(for: orientation, viewportSize: view.bounds.size)
        let normalized = CGPoint(x: screenPoint.x / view.bounds.width, y: screenPoint.y / view.bounds.height)
        let image = normalized.applying(toView.inverted())
        guard (0...1).contains(image.x), (0...1).contains(image.y) else { return nil }
        let w = depth.camera.width, h = depth.camera.height
        let px = min(max(Int(image.x * CGFloat(w)), 0), w - 1)
        let py = min(max(Int(image.y * CGFloat(h)), 0), h - 1)
        var points: [Vec3] = []
        for j in max(py - 2, 0)...min(py + 2, h - 1) {
            for i in max(px - 2, 0)...min(px + 2, w - 1) {
                if let p = depth.point(i, j) { points.append(p) }
            }
        }
        guard !points.isEmpty else { return nil }
        return points.reduce(Vec3.zero, +) / Double(points.count)
    }

    /// Caméra d'une image ARKit, en repère GeometryKit (mm, z en haut).
    static func camera(of frame: ARFrame, width: Int, height: Int) -> PinholeCamera {
        let t = frame.camera.transform
        let k = frame.camera.intrinsics
        func axis(_ c: SIMD4<Float>) -> Vec3 { Vec3(Double(c.x), Double(-c.z), Double(c.y)) }
        return PinholeCamera(position: mm(position(t)), right: axis(t.columns.0), up: axis(t.columns.1), back: axis(t.columns.2),
                             fx: Double(k[0][0]), fy: Double(k[1][1]), cx: Double(k[2][0]), cy: Double(k[2][1]),
                             width: width, height: height)
    }

    /// ARKit (m, y en haut) → GeometryKit (mm, z en haut).
    static func mm(_ p: SIMD3<Float>) -> Vec3 {
        Vec3(Double(p.x) * 1000, Double(-p.z) * 1000, Double(p.y) * 1000)
    }

    /// GeometryKit (mm, z en haut) → ARKit (m, y en haut).
    static func ark(_ p: Vec3) -> SIMD3<Float> {
        SIMD3(Float(p.x / 1000), Float(p.z / 1000), Float(-p.y / 1000))
    }

    /// Direction GeometryKit → ARKit (sans changement d'échelle).
    static func arkVector(_ v: Vec3) -> SIMD3<Float> {
        SIMD3(Float(v.x), Float(v.z), Float(-v.y))
    }

    static func position(_ m: simd_float4x4) -> SIMD3<Float> { SIMD3(m.columns.3.x, m.columns.3.y, m.columns.3.z) }

    static func forward(_ m: simd_float4x4) -> SIMD3<Float> { -SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z) }

    /// Reçoit les interruptions et erreurs de la session ARKit.
    final class Watcher: NSObject, ARSessionDelegate, @unchecked Sendable {
        let report: @MainActor @Sendable (SessionEvent) -> Void
        init(report: @escaping @MainActor @Sendable (SessionEvent) -> Void) { self.report = report }

        nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
            let text = error.localizedDescription
            let report = self.report
            Task { @MainActor in report(.failed(text)) }
        }

        nonisolated func sessionWasInterrupted(_ session: ARSession) {
            let report = self.report
            Task { @MainActor in report(.interrupted) }
        }

        nonisolated func sessionInterruptionEnded(_ session: ARSession) {
            let report = self.report
            Task { @MainActor in report(.resumed) }
        }
    }
}

/// Fusion des profondeurs, hors du fil de l'écran.
actor FusionWorker {
    struct Result: Sendable {
        var mesh: Mesh
        var views: [Int]
        var coverage: SurfaceCoverage
    }

    private var fusion: DepthFusion

    init(box: ObjectBox) { fusion = DepthFusion(box: box) }

    /// Ajoute une carte de profondeur et rend le filet à jour.
    func add(_ frame: DepthFrame) -> Result {
        fusion.integrate(frame)
        let (mesh, views) = fusion.surfaceWithViews()
        return Result(mesh: mesh, views: views, coverage: fusion.coverage())
    }

    /// Surface finale de la pièce (petits morceaux détachés retirés).
    func final() -> Result {
        let mesh = fusion.surface().keepingLargeComponents(minimumShare: 0.05)
        return Result(mesh: mesh, views: [], coverage: fusion.coverage())
    }
}

/// Image de la caméra confiée à l'écrivain (une seule à la fois).
struct PixelBufferBox: @unchecked Sendable {
    let buffer: CVPixelBuffer
    init(_ buffer: CVPixelBuffer) { self.buffer = buffer }
}

/// Écrit les prises sur le disque, hors du fil de l'écran.
actor TakeWriter {
    struct Job: Sendable {
        var image: PixelBufferBox
        var depth: [Float]
        var confidence: [UInt8]?
        var folder: URL
        var name: String
    }

    private let context = CIContext()

    func write(_ job: Job) -> Bool {
        let image = CIImage(cvPixelBuffer: job.image.buffer)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = context.jpegRepresentation(of: image, colorSpace: space, options: [:]) else { return false }
        do {
            try jpeg.write(to: job.folder.appending(path: "\(job.name).jpg"))
            try ScanTake.writeDepth(job.depth, to: job.folder.appending(path: "\(job.name).depth"))
            if let c = job.confidence { try Data(c).write(to: job.folder.appending(path: "\(job.name).conf")) }
            return true
        } catch {
            return false
        }
    }
}

/// Photos du scan libre relues depuis le disque une par une, pour ne pas tout garder en mémoire.
/// Le masque de l'objet est la boîte projetée dans la photo.
struct StoredSamples: Sequence, Sendable {
    let folder: URL
    let take: ScanTake

    func makeIterator() -> AnyIterator<PhotogrammetrySample> {
        var index = 0
        let folder = self.folder, take = self.take
        let shots = take.acceptedShots
        return AnyIterator {
            while index < shots.count {
                defer { index += 1 }
                if let sample = Self.load(folder: folder, take: take, shot: shots[index]) { return sample }
            }
            return nil
        }
    }

    static func load(folder: URL, take: ScanTake, shot: ScanTake.Shot) -> PhotogrammetrySample? {
        let name = shot.baseName
        guard let image = CIImage(contentsOf: folder.appending(path: "\(name).jpg")) else { return nil }
        let width = Int(image.extent.width), height = Int(image.extent.height)
        guard let rgba = pixelBuffer(width: width, height: height, format: kCVPixelFormatType_32BGRA) else { return nil }
        CIContext().render(image, to: rgba)
        var sample = PhotogrammetrySample(id: shot.index, image: rgba)

        let dw = shot.depthWidth, dh = shot.depthHeight
        if let depthValues = try? ScanTake.readDepth(from: folder.appending(path: "\(name).depth"), count: dw * dh),
           let depth = pixelBuffer(width: dw, height: dh, format: kCVPixelFormatType_DepthFloat32) {
            CVPixelBufferLockBaseAddress(depth, [])
            if let base = CVPixelBufferGetBaseAddress(depth) {
                let row = CVPixelBufferGetBytesPerRow(depth)
                for j in 0..<dh {
                    let line: UnsafeMutablePointer<Float32> = base.advanced(by: j * row).assumingMemoryBound(to: Float32.self)
                    let start: Int = j * dw
                    for i in 0..<dw { line[i] = depthValues[start + i] }
                }
            }
            CVPixelBufferUnlockBaseAddress(depth, [])
            sample.depthDataMap = depth
        }

        // Masque : la boîte de l'objet projetée dans la photo, à la taille de la photo.
        if let box = take.box {
            var cam = shot.camera
            if cam.width != width || cam.height != height { cam = cam.resized(width: width, height: height) }
            let values = BoxMask.mask(of: box, in: cam)
            if let mask = pixelBuffer(width: width, height: height, format: kCVPixelFormatType_OneComponent8) {
                CVPixelBufferLockBaseAddress(mask, [])
                if let base = CVPixelBufferGetBaseAddress(mask) {
                    let row = CVPixelBufferGetBytesPerRow(mask)
                    for y in 0..<height {
                        let line: UnsafeMutablePointer<UInt8> = base.advanced(by: y * row).assumingMemoryBound(to: UInt8.self)
                        let start: Int = y * width
                        for x in 0..<width { line[x] = values[start + x] }
                    }
                }
                CVPixelBufferUnlockBaseAddress(mask, [])
                sample.objectMask = mask
            }
        }

        // Gravité : celle de CoreMotion seulement (repère de l'appareil), jamais devinée.
        if let g = shot.gravityMotion, g.count == 3 {
            sample.gravity = CMAcceleration(x: g[0], y: g[1], z: g[2])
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

/// Vue caméra du scan libre : maillage LiDAR en direct, boîte et dôme de points autour de l'objet.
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
