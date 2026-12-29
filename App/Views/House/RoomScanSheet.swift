import DesignSystem
import GeometryKit
import ScanKit
import SwiftUI
import simd
#if canImport(RoomPlan)
import RoomPlan
#endif

/// Relevé d'un niveau avec RoomPlan (F-85, F-87) : une seule session pour toutes les salles du niveau,
/// donc chaque salle à sa vraie place ; le relevé brut d'Apple est gardé pour la 3D.
enum RoomScanner {
    static var isSupported: Bool {
        #if canImport(RoomPlan)
        RoomCaptureSession.isSupported
        #else
        false
        #endif
    }

    #if canImport(RoomPlan)
    /// Vue de dessus : x = x d'ARKit, y = −z d'ARKit, en millimètres.
    static func plan(_ v: simd_float3) -> Vec2 { Vec2(Double(v.x) * 1000, -Double(v.z) * 1000) }

    /// Point local d'une surface ou d'un objet, ramené dans le repère du relevé.
    static func world(_ p: simd_float3, _ t: simd_float4x4) -> simd_float3 {
        let w = t * simd_float4(p.x, p.y, p.z, 1)
        return simd_float3(w.x, w.y, w.z)
    }

    /// Salle GeometryKit (mm) tirée d'une salle relevée : contour du sol relevé (un L reste un L),
    /// sinon enveloppe des murs ; portes, fenêtres, passages et éléments fixes reconnus.
    static func room(from captured: CapturedRoom, level: Int, recordID: UUID?) -> Room? {
        var ends: [Vec2] = []
        var height = 0.0
        for w in captured.walls {
            let t = w.transform
            let center = simd_float3(t.columns.3.x, t.columns.3.y, t.columns.3.z)
            let axis = simd_normalize(simd_float3(t.columns.0.x, t.columns.0.y, t.columns.0.z))
            let half = w.dimensions.x / 2
            ends.append(plan(center - axis * half))
            ends.append(plan(center + axis * half))
            height = max(height, Double(w.dimensions.y) * 1000)
        }
        let hull = Building.convexHull(ends)
        var outline = hull
        var source = Room.OutlineSource.convexHull
        // Contour du sol relevé : gardé s'il a une surface plausible face à l'enveloppe des murs.
        if let floor = captured.floors.max(by: { $0.dimensions.x * $0.dimensions.y < $1.dimensions.x * $1.dimensions.y }) {
            let corners = floor.polygonCorners.map { plan(world($0, floor.transform)) }
            let poly = Contour(corners).counterClockwise
            if corners.count >= 3, hull.area > 0, poly.area > 0.5 * hull.area, poly.area < 1.1 * hull.area {
                outline = poly
                source = .floorPolygon
            }
        }
        guard outline.count >= 3, outline.area > 500_000 else { return nil }
        var room = Room(name: Building.suggestedName(area: outline.area), level: level, outline: outline,
                        height: height > 0 ? height : 2500)
        room.outlineSource = source
        room.scanRecordID = recordID
        let floorY = captured.walls.map { $0.transform.columns.3.y - $0.dimensions.y / 2 }.min() ?? 0
        func add(_ surfaces: [CapturedRoom.Surface], _ kind: Opening.Kind) {
            for s in surfaces {
                let t = s.transform
                let c = simd_float3(t.columns.3.x, t.columns.3.y, t.columns.3.z)
                let sill = Double(c.y - s.dimensions.y / 2 - floorY) * 1000
                if let o = Building.opening(kind, center: plan(c), width: Double(s.dimensions.x) * 1000,
                                            height: Double(s.dimensions.y) * 1000, sill: kind == .window ? max(sill, 0) : 0,
                                            in: room.outline) {
                    room.openings.append(o)
                }
            }
        }
        add(captured.doors, .door)
        add(captured.windows, .window)
        add(captured.openings, .passage)
        room.fixtures = captured.objects.compactMap { fixture(from: $0, floorY: floorY) }
        return room
    }

    /// Élément fixe reconnu par Apple, gris et « Vérifie-le » tant qu'il n'est pas confirmé (F-91).
    static func fixture(from o: CapturedRoom.Object, floorY: Float) -> Fixture? {
        let kind: Fixture.Kind
        switch o.category {
        case .fireplace: kind = .chimneyBreast
        case .stairs: kind = .stairs
        case .storage:
            // Seuls les meubles hauts comptent : ils cachent un mur.
            guard o.dimensions.y >= 1.5 else { return nil }
            kind = .tallFurniture
        default: return nil
        }
        let t = o.transform
        let c = simd_float3(t.columns.3.x, t.columns.3.y, t.columns.3.z)
        let axis = simd_float3(t.columns.0.x, t.columns.0.y, t.columns.0.z)
        let angle = atan2(-Double(axis.z), Double(axis.x)) * 180 / .pi
        return Fixture(kind: kind, center: plan(c), rotation: angle,
                       width: Double(o.dimensions.x) * 1000, depth: Double(o.dimensions.z) * 1000,
                       height: Double(o.dimensions.y) * 1000,
                       bottom: max(0, Double(c.y - o.dimensions.y / 2 - floorY) * 1000),
                       recognized: true, confirmed: false)
    }
    #endif
}

/// Ce que rend le relevé d'un niveau : les salles, au fil de l'eau, puis le relevé brut fini.
struct LevelScanResult {
    var record: RoomScanRecord
    var rooms: [Room]
}

/// Relevé d'un niveau (E-03) : « Salle finie », puis « Salle suivante » ou « Terminer le niveau ».
struct RoomScanSheet: View {
    let level: Int
    let buildingID: UUID
    /// `.rescan` : une seule salle, relevée à nouveau (F-88).
    var kind: RoomScanRecord.Kind = .level
    /// Chaque salle finie est rendue tout de suite : rien n'est perdu si l'app se ferme (F-98).
    let onRoom: (Room, RoomScanRecord) -> Void
    let onFinish: (RoomScanRecord) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var model = LevelScanModel()

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                #if canImport(RoomPlan)
                LevelCaptureRepresentable(model: model)
                    .ignoresSafeArea()
                #endif
                VStack(spacing: 10) {
                    if let heat = model.heatMessage {
                        Label(heat, systemImage: "thermometer.high")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
                            .padding(12).glassEffect(.regular, in: .rect(cornerRadius: 14))
                    }
                    Text(model.message)
                        .font(.subheadline).multilineTextAlignment(.center)
                        .padding(12).glassEffect(.regular, in: .rect(cornerRadius: 14))
                    switch model.phase {
                    case .scanning:
                        PrimaryButton("Salle finie", systemImage: "checkmark") { model.finishRoom() }
                    case .processing, .building:
                        ProgressView().padding(12)
                    case .between:
                        PrimaryButton("Salle suivante", systemImage: "arrow.right") { model.nextRoom() }
                        Button("Terminer le niveau") { model.finishLevel() }
                            .buttonStyle(.glass).font(.headline)
                    case .done:
                        PrimaryButton(kind == .rescan ? "Comparer avec l'ancien" : "Voir ma maison", systemImage: kind == .rescan ? "rectangle.split.2x1" : "house") { dismiss() }
                    }
                }
                .padding(20)
            }
            .navigationTitle(Building.levelName(level))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.roomCount > 0 ? "Fermer" : "Annuler") {
                        model.stopEverything()
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            model.configure(level: level, kind: kind, buildingID: buildingID, onRoom: onRoom, onFinish: onFinish)
        }
        .interactiveDismissDisabled(model.phase != .scanning || model.roomCount > 0)
    }
}

/// État du relevé d'un niveau.
@MainActor @Observable
final class LevelScanModel {
    enum Phase { case scanning, processing, between, building, done }

    var phase: Phase = .scanning
    var message = "Fais le tour de la salle lentement, en visant murs, portes et fenêtres. Puis touche « Salle finie »."
    var heatMessage: String?
    var roomCount = 0

    @ObservationIgnored private var level = 0
    @ObservationIgnored private var buildingID = UUID()
    @ObservationIgnored private var record: RoomScanRecord?
    @ObservationIgnored private var onRoom: ((Room, RoomScanRecord) -> Void)?
    @ObservationIgnored private var onFinish: ((RoomScanRecord) -> Void)?
    @ObservationIgnored private var heatObserver: NSObjectProtocol?
    /// Actions demandées à la vue d'Apple.
    @ObservationIgnored var requestStop: ((_ keepSession: Bool) -> Void)?
    @ObservationIgnored var requestRun: (() -> Void)?
    @ObservationIgnored var requestPauseAR: (() -> Void)?
    /// Vrai tant que la vue d'Apple relève : on ne l'arrête qu'une fois.
    @ObservationIgnored var isRunning = true
    #if canImport(RoomPlan)
    @ObservationIgnored private var captured: [CapturedRoom] = []
    #endif

    func configure(level: Int, kind: RoomScanRecord.Kind = .level, buildingID: UUID, onRoom: @escaping (Room, RoomScanRecord) -> Void, onFinish: @escaping (RoomScanRecord) -> Void) {
        guard record == nil else { return }
        self.level = level
        self.buildingID = buildingID
        self.onRoom = onRoom
        self.onFinish = onFinish
        record = RoomScanRecord(level: level, kind: kind)
        if kind == .rescan {
            message = "Entre par une porte que tu connais, puis fais le tour de la salle. Touche « Salle finie »."
        }
        ForgeLog.write("Maison : relevé du niveau \(level) commencé")
        heatObserver = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification,
                                                              object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkHeat() }
        }
        checkHeat()
    }

    /// Règle de chaleur du relevé (F-97) : « sérieux » → finir la salle ; « critique » → salle finie en l'état.
    func checkHeat() {
        switch ProcessInfo.processInfo.thermalState {
        case .serious:
            heatMessage = "L'iPhone chauffe : finis cette salle, puis fais une pause."
        case .critical:
            heatMessage = "L'iPhone est trop chaud : la salle est finie en l'état. Fais une pause de quelques minutes."
            if phase == .scanning { finishRoom() }
        default:
            heatMessage = nil
        }
    }

    func finishRoom() {
        guard phase == .scanning else { return }
        phase = .processing
        message = "Je dessine la salle…"
        requestStop?(true)
    }

    func nextRoom() {
        guard phase == .between else { return }
        phase = .scanning
        message = "Passe dans la salle suivante par la porte, sans couper, et fais-en le tour. Puis touche « Salle finie »."
        requestRun?()
    }

    func finishLevel() {
        guard phase == .between else { return }
        phase = .building
        message = "J'assemble le niveau et je prépare la 3D…"
        requestPauseAR?()
        Task { await buildStructure() }
    }

    func stopEverything() {
        if isRunning { requestStop?(false) } else { requestPauseAR?() }
        if let observer = heatObserver { NotificationCenter.default.removeObserver(observer) }
        heatObserver = nil
        if var r = record, r.state == .inProgress, roomCount > 0 {
            r.state = .interrupted
            record = r
            onFinish?(r)
        }
    }

    #if canImport(RoomPlan)
    /// Une salle vient d'être dessinée par Apple : on garde son relevé brut et on la rend tout de suite.
    func received(_ room: CapturedRoom?) {
        guard var r = record else { return }
        if let room, let converted = RoomScanner.room(from: room, level: level, recordID: r.id) {
            captured.append(room)
            let base = "salle-\(converted.id.uuidString)"
            if let json = try? JSONEncoder().encode(room) {
                try? HouseFiles.write(json, to: HouseFiles.url("\(base).json", of: r, in: buildingID))
                r.files.append("\(base).json")
            }
            let usdz = HouseFiles.url("\(base).usdz", of: r, in: buildingID)
            if (try? room.export(to: usdz, exportOptions: .mesh)) != nil {
                r.files.append("\(base).usdz")
            }
            r.roomIDs.append(converted.id)
            record = r
            roomCount += 1
            onRoom?(converted, r)
            ForgeLog.write("Maison : salle \(roomCount) relevée (\(converted.outlineSource?.rawValue ?? "?"), \(converted.openings.count) ouvertures, \(converted.fixtures?.count ?? 0) éléments)")
            if r.kind == .rescan {
                // Une seule salle : on s'arrête là, la comparaison se fait dans la maison.
                requestPauseAR?()
                r.state = .finished
                record = r
                onFinish?(r)
                message = "Salle relevée à nouveau."
                phase = .done
                return
            }
            message = "\(converted.name) relevée. Passe à la salle suivante par une porte, ou termine le niveau."
            phase = .between
        } else if roomCount == 0 {
            message = "Pas assez de murs trouvés : refais le tour de la salle, lumière allumée."
            phase = .scanning
            requestRun?()
        } else {
            message = "Pas assez de murs trouvés pour cette salle. Touche « Salle suivante » pour la refaire, ou termine le niveau."
            phase = .between
        }
    }

    /// Fusionne les salles du niveau (même repère) et exporte la 3D du niveau.
    private func buildStructure() async {
        guard var r = record else { return }
        if captured.count >= 1 {
            do {
                let builder = StructureBuilder(options: [.beautifyObjects])
                let structure = try await builder.capturedStructure(from: captured)
                if let json = try? JSONEncoder().encode(structure) {
                    try? HouseFiles.write(json, to: HouseFiles.url("niveau.json", of: r, in: buildingID))
                    r.files.append("niveau.json")
                }
                try structure.export(to: HouseFiles.url("niveau.usdz", of: r, in: buildingID))
                r.files.append("niveau.usdz")
            } catch {
                ForgeLog.write("Maison : assemblage du niveau raté (\(error.localizedDescription))")
            }
        }
        r.state = .finished
        record = r
        onFinish?(r)
        if let observer = heatObserver { NotificationCenter.default.removeObserver(observer) }
        heatObserver = nil
        phase = .done
        message = roomCount > 1 ? "Niveau relevé : \(roomCount) salles, chacune à sa place." : "Niveau relevé."
    }
    #endif
}

#if canImport(RoomPlan)
/// Vue RoomPlan d'Apple : elle guide le relevé et montre les murs trouvés. La session reste ouverte
/// d'une salle à l'autre pour que toutes les salles du niveau partagent le même repère.
struct LevelCaptureRepresentable: UIViewRepresentable {
    let model: LevelScanModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        view.delegate = context.coordinator
        let configuration = RoomCaptureSession.Configuration()
        let model = model
        model.requestStop = { [weak view] keep in
            guard model.isRunning else { return }
            model.isRunning = false
            view?.captureSession.stop(pauseARSession: !keep)
        }
        model.requestRun = { [weak view] in
            model.isRunning = true
            view?.captureSession.run(configuration: configuration)
        }
        model.requestPauseAR = { [weak view] in
            view?.captureSession.arSession.pause()
        }
        view.captureSession.run(configuration: configuration)
        return view
    }

    func updateUIView(_ view: RoomCaptureView, context: Context) {}

    static func dismantleUIView(_ view: RoomCaptureView, coordinator: Coordinator) {
        if coordinator.model.isRunning {
            coordinator.model.isRunning = false
            view.captureSession.stop()
        }
    }

    @objc(ForgeLevelCaptureCoordinator)
    final class Coordinator: NSObject, RoomCaptureViewDelegate {
        let model: LevelScanModel

        init(model: LevelScanModel) { self.model = model }

        // RoomCaptureViewDelegate exige NSCoding ; ce délégué n'est jamais archivé.
        required init?(coder: NSCoder) { nil }
        func encode(with coder: NSCoder) {}

        func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool { true }

        func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {
            let room: CapturedRoom? = error == nil ? processedResult : nil
            let model = self.model
            Task { @MainActor in model.received(room) }
        }
    }
}
#endif
