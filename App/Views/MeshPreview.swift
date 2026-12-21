import DesignSystem
import GeometryKit
import SceneKit
import SwiftUI
import UIKit

/// Aperçu 3D d'une pièce : gris céramique, éclairage studio doux, rotation au doigt.
struct MeshPreview: UIViewRepresentable {
    var mesh: Mesh
    var tint: UIColor = UIColor(red: 0.79, green: 0.79, blue: 0.80, alpha: 1)
    var autoRotate = false
    /// Couleur de chaque triangle (impression multicolore) ; nil = gris céramique.
    var triangleColors: [RGB]? = nil
    /// Toucher sur la pièce : point et normale de la surface, dans le repère du maillage (mm).
    var onTap: ((Vec3, Vec3) -> Void)?

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = true
        view.preferredFramesPerSecond = 120
        view.scene = makeScene()
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)
        update(view)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.onTap = onTap
        context.coordinator.center = mesh.bounds.map { ($0.min + $0.max) / 2 } ?? .zero
        update(view)
    }

    func makeCoordinator() -> Coordinator {
        let c = Coordinator()
        c.onTap = onTap
        c.center = mesh.bounds.map { ($0.min + $0.max) / 2 } ?? .zero
        return c
    }

    @MainActor
    final class Coordinator: NSObject {
        var onTap: ((Vec3, Vec3) -> Void)?
        var center = Vec3.zero

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let onTap, let view = gesture.view as? SCNView else { return }
            let hits = view.hitTest(gesture.location(in: view), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
            guard let hit = hits.first(where: { $0.node.name == "part" }) else { return }
            let p = hit.localCoordinates, n = hit.localNormal
            onTap(Vec3(Double(p.x), Double(p.y), Double(p.z)) + center,
                  Vec3(Double(n.x), Double(n.y), Double(n.z)).normalized)
        }
    }

    private func makeScene() -> SCNScene {
        let scene = SCNScene()
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.light?.castsShadow = false
        key.eulerAngles = SCNVector3(-0.9, 0.6, 0)
        scene.rootNode.addChildNode(key)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .directional
        fill.light?.intensity = 350
        fill.eulerAngles = SCNVector3(0.4, -2.4, 0)
        scene.rootNode.addChildNode(fill)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 420
        scene.rootNode.addChildNode(ambient)

        let camera = SCNNode()
        camera.name = "camera"
        camera.camera = SCNCamera()
        camera.camera?.zNear = 0.5
        camera.camera?.zFar = 5000
        scene.rootNode.addChildNode(camera)
        return scene
    }

    private func update(_ view: SCNView) {
        guard let scene = view.scene else { return }
        scene.rootNode.childNode(withName: "part", recursively: false)?.removeFromParentNode()
        guard !mesh.isEmpty, let b = mesh.bounds else { return }

        let center = (b.min + b.max) / 2
        let node = SCNNode(geometry: Self.geometry(for: mesh.translated(by: -center), color: tint, triangleColors: triangleColors))
        node.name = "part"
        node.eulerAngles = SCNVector3(-0.55, 0.45, 0)
        if autoRotate {
            node.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 14)))
        }
        scene.rootNode.addChildNode(node)

        // Cadrage : la caméra recule selon la taille de la pièce.
        let radius = Float(max((b.max - b.min).length / 2, 1))
        if let cam = scene.rootNode.childNode(withName: "camera", recursively: false), cam.position.z == 0 {
            cam.position = SCNVector3(0, 0, radius * 2.8)
            view.pointOfView = cam
        }
    }

    /// Géométrie SceneKit à facettes (normales par triangle, arêtes nettes).
    static func geometry(for mesh: Mesh, color: UIColor, triangleColors: [RGB]? = nil) -> SCNGeometry {
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var colorFloats: [Float] = []
        let painted = triangleColors?.count == mesh.triangles.count ? triangleColors : nil
        positions.reserveCapacity(mesh.triangles.count * 3)
        normals.reserveCapacity(mesh.triangles.count * 3)
        for (k, t) in mesh.triangles.enumerated() {
            if let c = painted?[k] {
                for _ in 0..<3 { colorFloats += [Float(c.r), Float(c.g), Float(c.b)] }
            }
            let n = mesh.normal(of: t)
            let sn = SCNVector3(Float(n.x), Float(n.y), Float(n.z))
            for i in [t.a, t.b, t.c] {
                let v = mesh.vertices[i]
                positions.append(SCNVector3(Float(v.x), Float(v.y), Float(v.z)))
                normals.append(sn)
            }
        }
        let indices = (0..<Int32(positions.count)).map { $0 }
        var sources = [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals)]
        if painted != nil {
            let data = colorFloats.withUnsafeBufferPointer { Data(buffer: $0) }
            sources.append(SCNGeometrySource(data: data, semantic: .color, vectorCount: positions.count,
                                             usesFloatComponents: true, componentsPerVector: 3,
                                             bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                             dataStride: MemoryLayout<Float>.size * 3))
        }
        let geometry = SCNGeometry(
            sources: sources,
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = painted == nil ? color : UIColor.white
        material.roughness.contents = 0.55
        material.metalness.contents = 0.0
        geometry.materials = [material]
        return geometry
    }
}
