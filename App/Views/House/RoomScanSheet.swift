import DesignSystem
import GeometryKit
import SwiftUI
import simd
#if canImport(RoomPlan)
import RoomPlan
#endif

/// Relevé d'une salle avec RoomPlan (F-29) : murs, portes et fenêtres, converti en salle GeometryKit (mm).
enum RoomScanner {
    static var isSupported: Bool {
        #if canImport(RoomPlan)
        RoomCaptureSession.isSupported
        #else
        false
        #endif
    }

    #if canImport(RoomPlan)
    /// Salle vue de dessus : x = x d'ARKit, y = −z d'ARKit, en millimètres.
    static func room(from captured: CapturedRoom, level: Int) -> Room? {
        func plan(_ v: simd_float3) -> Vec2 { Vec2(Double(v.x) * 1000, -Double(v.z) * 1000) }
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
        let outline = Building.convexHull(ends)
        guard outline.count >= 3, outline.area > 500_000 else { return nil }
        var room = Room(name: Building.suggestedName(area: outline.area), level: level, outline: outline,
                        height: height > 0 ? height : 2500)
        let floorY = captured.walls.map { $0.transform.columns.3.y - $0.dimensions.y / 2 }.min() ?? 0
        func add(_ surfaces: [CapturedRoom.Surface], _ kind: Opening.Kind) {
            for s in surfaces {
                let t = s.transform
                let c = simd_float3(t.columns.3.x, t.columns.3.y, t.columns.3.z)
                let sill = Double(c.y - s.dimensions.y / 2 - floorY) * 1000
                if let o = Building.opening(kind, center: plan(c), width: Double(s.dimensions.x) * 1000,
                                            height: Double(s.dimensions.y) * 1000, sill: kind == .door ? 0 : max(sill, 0),
                                            in: room.outline) {
                    room.openings.append(o)
                }
            }
        }
        add(captured.doors, .door)
        add(captured.windows, .window)
        return room
    }
    #endif
}

struct RoomScanSheet: View {
    let level: Int
    let onDone: (Room) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var stopRequested = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                #if canImport(RoomPlan)
                RoomCaptureRepresentable(level: level, stop: stopRequested) { result in
                    switch result {
                    case .success(let room):
                        onDone(room)
                        dismiss()
                    case .failure(let message):
                        failure = message
                    }
                }
                .ignoresSafeArea()
                #endif
                VStack(spacing: 10) {
                    if let failure {
                        Text(failure).padding(12).glassEffect(.regular, in: .rect(cornerRadius: 14))
                    } else {
                        Text("Fais le tour de la salle lentement, en visant murs, portes et fenêtres.")
                            .font(.subheadline).multilineTextAlignment(.center)
                            .padding(12).glassEffect(.regular, in: .rect(cornerRadius: 14))
                    }
                    PrimaryButton("Terminer la salle", systemImage: "checkmark") { stopRequested = true }
                        .disabled(stopRequested && failure == nil)
                }
                .padding(20)
            }
            .navigationTitle(Building.levelName(level))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            }
        }
    }
}

#if canImport(RoomPlan)
enum RoomScanResult {
    case success(Room)
    case failure(String)
}

/// Vue RoomPlan d'Apple : elle guide le relevé et montre les murs trouvés.
struct RoomCaptureRepresentable: UIViewRepresentable {
    let level: Int
    let stop: Bool
    let onResult: (RoomScanResult) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(level: level, onResult: onResult) }

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        view.delegate = context.coordinator
        view.captureSession.run(configuration: RoomCaptureSession.Configuration())
        return view
    }

    func updateUIView(_ view: RoomCaptureView, context: Context) {
        if stop, !context.coordinator.stopped {
            context.coordinator.stopped = true
            view.captureSession.stop()
        }
    }

    static func dismantleUIView(_ view: RoomCaptureView, coordinator: Coordinator) {
        if !coordinator.stopped { view.captureSession.stop() }
    }

    @objc(ForgeRoomCaptureCoordinator)
    final class Coordinator: NSObject, RoomCaptureViewDelegate {
        let level: Int
        let onResult: (RoomScanResult) -> Void
        var stopped = false

        init(level: Int, onResult: @escaping (RoomScanResult) -> Void) {
            self.level = level
            self.onResult = onResult
        }

        // RoomCaptureViewDelegate exige NSCoding ; ce délégué n'est jamais archivé.
        required init?(coder: NSCoder) { nil }
        func encode(with coder: NSCoder) {}

        func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool { true }

        func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {
            if let room = RoomScanner.room(from: processedResult, level: level) {
                onResult(.success(room))
            } else {
                onResult(.failure("Pas assez de murs trouvés : recommence en faisant tout le tour, lumière allumée."))
            }
        }
    }
}
#endif
