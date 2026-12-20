import Foundation
import GeometryKit

#if os(iOS) && !targetEnvironment(simulator)
import ARKit
import RealityKit
import SwiftUI
import UIKit

/// Aperçu AR : la pièce générée est posée à sa place réelle (dans le trou scanné),
/// avec l'occlusion du maillage LiDAR, pour vérifier l'emboîtement avant d'imprimer.
///
/// L'aperçu partage la session AR du scan : le repère du monde est le même,
/// donc le plan du trou relevé pendant le scan tombe au bon endroit.
public struct ARPartPreview: UIViewRepresentable {
    let session: ARSession
    /// Pièce dans le repère du plan du trou (mm) : z = 0 sur la surface, z < 0 dans le trou.
    let part: Mesh
    /// Plan du trou dans le repère du monde AR (mm).
    let plane: Plane
    let color: UIColor

    public init(session: ARSession, part: Mesh, plane: Plane,
                color: UIColor = UIColor(red: 0.95, green: 0.42, blue: 0.11, alpha: 1)) {
        self.session = session
        self.part = part
        self.plane = plane
        self.color = color
    }

    public func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        view.session = session
        view.environment.sceneUnderstanding.options.insert(.occlusion)
        view.renderOptions.insert(.disableMotionBlur)
        place(in: view, coordinator: context.coordinator)
        return view
    }

    public func updateUIView(_ view: ARView, context: Context) {
        if context.coordinator.placedPart != part {
            place(in: view, coordinator: context.coordinator)
        }
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    public final class Coordinator {
        var anchor: AnchorEntity?
        var placedPart: Mesh?
    }

    private func place(in view: ARView, coordinator: Coordinator) {
        if let old = coordinator.anchor { view.scene.removeAnchor(old) }
        guard let entity = Self.entity(for: part, color: color) else { return }

        // Repère du trou : axes (u, v, normale) du plan, origine au centre du trou.
        let o = plane.origin, u = plane.u, v = plane.v, n = plane.normal
        let rotation = simd_quatf(simd_float3x3(columns: (
            SIMD3<Float>(Float(u.x), Float(u.y), Float(u.z)),
            SIMD3<Float>(Float(v.x), Float(v.y), Float(v.z)),
            SIMD3<Float>(Float(n.x), Float(n.y), Float(n.z))
        )))
        let origin = SIMD3<Float>(Float(o.x), Float(o.y), Float(o.z)) / 1000

        let anchor = AnchorEntity(world: origin)
        anchor.orientation = rotation
        anchor.addChild(entity)
        view.scene.addAnchor(anchor)
        coordinator.anchor = anchor
        coordinator.placedPart = part

        // Effet « emboîtement » : la pièce arrive de 6 cm au-dessus et se dépose dans le trou.
        entity.position = SIMD3<Float>(0, 0, 0.06)
        entity.move(to: Transform(scale: .one, rotation: simd_quatf(angle: 0, axis: [0, 0, 1]), translation: .zero),
                    relativeTo: anchor, duration: 0.9, timingFunction: .easeOut)
    }

    /// Entité RealityKit à facettes, en mètres, semi-transparente pour voir le bord du trou.
    static func entity(for mesh: Mesh, color: UIColor) -> ModelEntity? {
        guard !mesh.isEmpty else { return nil }
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        positions.reserveCapacity(mesh.triangles.count * 3)
        normals.reserveCapacity(mesh.triangles.count * 3)
        for t in mesh.triangles {
            let nn = mesh.normal(of: t)
            let n = SIMD3<Float>(Float(nn.x), Float(nn.y), Float(nn.z))
            for i in [t.a, t.b, t.c] {
                let p = mesh.vertices[i]
                positions.append(SIMD3<Float>(Float(p.x), Float(p.y), Float(p.z)) / 1000)
                normals.append(n)
            }
        }
        var descriptor = MeshDescriptor(name: "piece")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles((0..<UInt32(positions.count)).map { $0 })
        guard let resource = try? MeshResource.generate(from: [descriptor]) else { return nil }

        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: 0.5)
        material.metallic = .init(floatLiteral: 0)
        material.blending = .transparent(opacity: 0.85)
        return ModelEntity(mesh: resource, materials: [material])
    }
}
#endif
