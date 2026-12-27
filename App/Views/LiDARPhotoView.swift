import AIKit
import ARKit
import CoreImage
import DesignSystem
import RealityKit
import ScanKit
import SwiftUI

/// Photo prise dans l'app avec la profondeur du LiDAR : la face visible du sujet
/// est mesurée (relief réel, taille réelle), la face cachée est extrapolée ensuite.
struct LiDARPhotoView: View {
    let onCapture: (CGImage, DepthMap) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var camera = DepthCamera()

    var body: some View {
        ZStack {
            DepthCameraView(camera: camera).ignoresSafeArea()
            VStack(spacing: 14) {
                HintBanner("Cadre le sujet en entier, à 50 cm – 1,5 m, sur un fond dégagé", systemImage: "camera.metering.matrix")
                Spacer()
                HStack(spacing: 30) {
                    Button("Annuler", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .controlSize(.large)
                    Button {
                        if let shot = camera.capture() {
                            onCapture(shot.0, shot.1)
                            dismiss()
                        }
                    } label: {
                        Circle().fill(.white).frame(width: 72, height: 72)
                            .overlay(Circle().stroke(Theme.accent, lineWidth: 4).padding(-6))
                    }
                    .accessibilityLabel("Prendre la photo")
                    .disabled(!camera.hasDepth)
                    Color.clear.frame(width: 44, height: 44)
                }
                if !camera.hasDepth {
                    Text("Le LiDAR démarre…").font(.footnote).foregroundStyle(.white)
                }
            }
            .padding(20)
        }
        .onDisappear { camera.stop() }
    }
}

@MainActor @Observable
final class DepthCamera {
    private(set) var hasDepth = false
    @ObservationIgnored weak var view: ARView?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let context = CIContext()

    func attach(_ view: ARView) {
        self.view = view
        let config = ARWorldTrackingConfiguration()
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
            config.frameSemantics.insert(.smoothedSceneDepth)
        } else if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            config.frameSemantics.insert(.sceneDepth)
        }
        view.session.run(config, options: [.resetTracking])
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let frame = self.view?.session.currentFrame else { return }
                self.hasDepth = (frame.smoothedSceneDepth ?? frame.sceneDepth) != nil
            }
        }
    }

    func stop() {
        timer?.invalidate()
        view?.session.pause()
    }

    /// Photo redressée (portrait) et profondeur tournée dans le même sens.
    func capture() -> (CGImage, DepthMap)? {
        guard let frame = view?.session.currentFrame, let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth else { return nil }
        let image = CIImage(cvPixelBuffer: frame.capturedImage).oriented(.right)
        guard let cg = context.createCGImage(image, from: image.extent) else { return nil }

        let map = depthData.depthMap
        CVPixelBufferLockBaseAddress(map, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(map) else { return nil }
        let w = CVPixelBufferGetWidth(map), h = CVPixelBufferGetHeight(map)
        let row = CVPixelBufferGetBytesPerRow(map)
        // Paysage (w × h) → portrait (h × w), rotation d'un quart de tour à droite.
        var meters = [Float](repeating: 0, count: w * h)
        for yp in 0..<w {
            for xp in 0..<h {
                let x = yp, y = h - 1 - xp
                let v = base.load(fromByteOffset: y * row + x * MemoryLayout<Float32>.size, as: Float32.self)
                meters[yp * h + xp] = v.isFinite ? v : 0
            }
        }
        let depth = DepthMap(width: h, height: w, meters: meters,
                             focalPixels: Double(frame.camera.intrinsics[0][0]), imageWidth: cg.width)
        return (cg, depth)
    }
}

struct DepthCameraView: UIViewRepresentable {
    let camera: DepthCamera

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        camera.attach(view)
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {}
}
