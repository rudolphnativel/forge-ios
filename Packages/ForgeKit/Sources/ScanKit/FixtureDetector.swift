import Foundation
import GeometryKit

#if os(iOS) && !targetEnvironment(simulator)
import ARKit
import Vision

/// Repère les trous, vis apparentes et fentes sur l'image de l'emplacement vide.
///
/// Vision trouve les formes dans l'image de la caméra (rectangles, contours fermés presque ronds) ;
/// chaque forme est projetée sur le plan de l'emplacement (relevé au LiDAR) pour en avoir
/// la taille réelle en millimètres.
public enum FixtureDetector {
    @MainActor
    public static func detect(in scanner: EdgeScanner, plane: Plane, opening: Contour) -> [DetectedFeature] {
        guard let frame = scanner.arView?.session.currentFrame else { return [] }
        return detect(frame: frame, plane: plane, opening: opening)
    }

    static func detect(frame: ARFrame, plane: Plane, opening: Contour) -> [DetectedFeature] {
        let buffer = frame.capturedImage
        let imageW = CGFloat(CVPixelBufferGetWidth(buffer)), imageH = CGFloat(CVPixelBufferGetHeight(buffer))
        // L'iPhone est tenu en portrait : l'image du capteur (paysage) est tournée vers la droite.
        let viewport = CGSize(width: imageH, height: imageW)

        let rects = VNDetectRectanglesRequest()
        rects.minimumSize = 0.02
        rects.maximumObservations = 12
        rects.minimumConfidence = 0.5
        rects.quadratureTolerance = 25
        rects.minimumAspectRatio = 0.08
        let contours = VNDetectContoursRequest()
        contours.contrastAdjustment = 2
        contours.maximumImageDimension = 512
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .right)
        try? handler.perform([rects, contours])

        // Plan de l'emplacement pour ARKit : le plan x-z de la transformation (y = normale).
        let u = plane.u, n = plane.normal, v = plane.v
        let o = plane.origin / 1000
        let transform = simd_float4x4(columns: (
            SIMD4<Float>(Float(u.x), Float(u.y), Float(u.z), 0),
            SIMD4<Float>(Float(n.x), Float(n.y), Float(n.z), 0),
            SIMD4<Float>(Float(-v.x), Float(-v.y), Float(-v.z), 0),
            SIMD4<Float>(Float(o.x), Float(o.y), Float(o.z), 1)
        ))

        /// Point normalisé de Vision (origine en bas à gauche, image tournée) → point du plan (mm).
        func toPlane(_ p: CGPoint) -> Vec2? {
            let viewPoint = CGPoint(x: p.x * viewport.width, y: (1 - p.y) * viewport.height)
            guard let w = frame.camera.unprojectPoint(viewPoint, ontoPlane: transform, orientation: .portrait, viewportSize: viewport) else {
                return nil
            }
            return plane.project(Vec3(Double(w.x) * 1000, Double(w.y) * 1000, Double(w.z) * 1000))
        }

        var found: [DetectedFeature] = []

        // Rectangles : trous carrés ou oblongs, fentes de clip.
        for r in rects.results ?? [] {
            let corners = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft].compactMap(toPlane)
            guard corners.count == 4 else { continue }
            let w = (corners[0].distance(to: corners[1]) + corners[3].distance(to: corners[2])) / 2
            let h = (corners[1].distance(to: corners[2]) + corners[0].distance(to: corners[3])) / 2
            let center = corners.reduce(.zero, +) / 4
            let long = w >= h ? corners[1] - corners[0] : corners[2] - corners[1]
            found.append(DetectedFeature(shape: .rectangle(width: w, height: h), center: center, angle: atan2(long.y, long.x)))
        }

        // Contours presque ronds : trous de vis, vis apparentes, trous ronds.
        if let obs = contours.results?.first {
            var queue = obs.topLevelContours
            var visited = 0
            while let c = queue.popLast(), visited < 400 {
                visited += 1
                queue.append(contentsOf: c.childContours)
                let pts = c.normalizedPoints
                guard pts.count >= 12 else { continue }
                let step = max(1, pts.count / 48)
                let projected = stride(from: 0, to: pts.count, by: step).compactMap {
                    toPlane(CGPoint(x: CGFloat(pts[$0].x), y: CGFloat(pts[$0].y)))
                }
                guard projected.count >= 8 else { continue }
                let poly = Contour(projected)
                let area = poly.area, perimeter = poly.perimeter
                guard perimeter > 0 else { continue }
                let circularity = 4 * .pi * area / (perimeter * perimeter)
                guard circularity > 0.78 else { continue }
                found.append(DetectedFeature(shape: .circle(diameter: poly.equivalentDiameter), center: poly.centroid))
            }
        }

        // On garde ce qui est dans l'emplacement, plus petit que lui, sans doublon.
        let openingSize = opening.equivalentDiameter
        var kept: [DetectedFeature] = []
        for f in found where opening.contains(f.center) {
            let size: Double = switch f.shape {
            case .circle(let d): d
            case .rectangle(let w, let h): max(w, h)
            }
            guard size < openingSize * 0.6 else { continue }
            if kept.contains(where: { $0.center.distance(to: f.center) < 3 }) { continue }
            kept.append(f)
        }
        return kept
    }
}
#endif
