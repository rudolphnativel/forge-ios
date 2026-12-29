import Foundation
import GeometryKit
import XCTest
@testable import ScanKit

/// Plaque percée vue par un LiDAR simulé : carte de 256 × 192, bords fondus et bruit, comme sur l'iPhone.
private struct Plate {
    /// Forme du trou, dans le plan de la plaque (mm) ; vrai à l'intérieur.
    var hole: (Vec2) -> Bool
    var holeDepth = 60.0
    var distance = 250.0
    var tilt = 0.0
    var noise = 0.6
    /// Limite de la plaque : au-delà, on voit le sol, 200 mm plus bas.
    var edge: (Vec2) -> Bool = { _ in true }

    var plane: Plane { Plane(origin: Vec3(0, 0, -distance), normal: Vec3(sin(tilt), 0, cos(tilt))) }

    func map() -> DepthMap {
        let w = 256, h = 192, f = 210.0, cx = 128.0, cy = 96.0
        let empty = DepthMap(width: w, height: h, values: [], fx: f, fy: f, cx: cx, cy: cy)
        let plane = self.plane
        func hit(_ i: Int, _ j: Int) -> Double {
            func at(_ below: Double) -> (Vec2, Double) {
                let p = empty.onPlane(Double(i) + 0.5, Double(j) + 0.5, Plane(origin: plane.origin - plane.normal * below, normal: plane.normal))!
                return (plane.project(p), -p.z)
            }
            let top = at(0)
            guard edge(top.0) else { return at(200).1 }
            guard hole(top.0) else { return top.1 }
            // On descend dans le trou jusqu'à toucher la paroi ou le fond.
            var below = 0.0
            while below < holeDepth, hole(at(below + 0.5).0) { below += 0.5 }
            return at(below).1
        }
        var sharp = [Double](repeating: 0, count: w * h)
        for j in 0..<h { for i in 0..<w { sharp[j * w + i] = hit(i, j) } }
        var seed: UInt64 = 42
        var out = [Float](repeating: 0, count: w * h)
        for j in 0..<h {
            for i in 0..<w {
                var sum = 0.0, n = 0.0
                for b in max(j - 1, 0)...min(j + 1, h - 1) { for a in max(i - 1, 0)...min(i + 1, w - 1) { sum += sharp[b * w + a]; n += 1 } }
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let random = Double(seed >> 40) / 16_777_216.0 * 2 - 1
                out[j * w + i] = Float(sum / n + random * noise)
            }
        }
        return DepthMap(width: w, height: h, values: out, fx: f, fy: f, cx: cx, cy: cy)
    }
}

private func round(_ d: Double) -> (Vec2) -> Bool { { $0.length < d / 2 } }
private func box(_ w: Double, _ h: Double, _ r: Double, angle: Double = 0) -> (Vec2) -> Bool {
    { p in
        let x = cos(angle) * p.x + sin(angle) * p.y, y = cos(angle) * p.y - sin(angle) * p.x
        let q = Vec2(max(abs(x) - w / 2 + r, 0), max(abs(y) - h / 2 + r, 0))
        return q.length < r || (r == 0 && abs(x) < w / 2 && abs(y) < h / 2)
    }
}

final class HoleFinderTests: XCTestCase {
    /// Un trou rond de 30 mm est proposé sans toucher le bord, de face ou de biais, borgne ou traversant.
    func testRoundHole() throws {
        for tilt in [0.0, 0.3] {
            for depth in [6.0, 60, 300] {
                let p = try XCTUnwrap(HoleFinder.find(in: Plate(hole: round(30), holeDepth: depth, tilt: tilt).map(), at: 130, 95))
                guard case .circle(let d) = p.shape else { XCTFail("forme : \(p.shape)"); continue }
                XCTAssertEqual(d, 30, accuracy: 3)
                XCTAssertLessThan(p.center.distance(to: Vec3(0, 0, -250)), 2)
                XCTAssertEqual(p.handles.count, 12)
                XCTAssertGreaterThanOrEqual(p.uncertainty, 1)
            }
        }
    }

    func testSizesFrom12To120() throws {
        for diameter in [12.0, 20, 60, 120] {
            let p = try XCTUnwrap(HoleFinder.find(in: Plate(hole: round(diameter)).map(), at: 128, 96))
            XCTAssertEqual(p.contour.equivalentDiameter, diameter, accuracy: 3)
        }
    }

    func testOblongAndRectangle() throws {
        for angle in [0.0, 0.5] {
            let o = try XCTUnwrap(HoleFinder.find(in: Plate(hole: box(50, 22, 11, angle: angle)).map(), at: 128, 96))
            guard case .oblong(let w, let h) = o.shape else { XCTFail("forme : \(o.shape)"); continue }
            XCTAssertEqual(w, 50, accuracy: 3)
            XCTAssertEqual(h, 22, accuracy: 3)
            let r = try XCTUnwrap(HoleFinder.find(in: Plate(hole: box(60, 40, 4, angle: angle)).map(), at: 128, 96))
            guard case .rectangle(let rw, let rh) = r.shape else { XCTFail("forme : \(r.shape)"); continue }
            XCTAssertEqual(rw, 60, accuracy: 3)
            XCTAssertEqual(rh, 40, accuracy: 3)
        }
    }

    /// Un trou en L garde sa forme.
    func testFreeShape() throws {
        let l: (Vec2) -> Bool = { p in
            let foot = p.x > -30 && p.x < 30 && p.y > -30 && p.y < -5
            let leg = p.x > -30 && p.x < -5 && p.y > -30 && p.y < 30
            return foot || leg
        }
        let plate = Plate(hole: l)
        let corner = plate.plane.lift(Vec2(-17, -17))
        let p = try XCTUnwrap(HoleFinder.find(in: plate.map(), at: 128 + corner.x / 250 * 210, 96 - corner.y / 250 * 210))
        XCTAssertEqual(p.shape, .free)
        XCTAssertEqual(p.contour.area, 2375, accuracy: 300)
        XCTAssertFalse(p.contour.isSelfIntersecting)
    }

    /// Rien sur une surface pleine, au bord d'une plaque, ou quand le trou sort de l'image.
    func testNoHole() {
        XCTAssertNil(HoleFinder.find(in: Plate(hole: { _ in false }).map(), at: 128, 96))
        XCTAssertNil(HoleFinder.find(in: Plate(hole: { _ in false }, tilt: 0.5, noise: 1.2).map(), at: 128, 96))
        let half = Plate(hole: { _ in false }, edge: { $0.x > 5 }).map()
        for x in [100.0, 120, 136, 160] { XCTAssertNil(HoleFinder.find(in: half, at: x, 96)) }
        let open = Plate(hole: { $0.x < 0 && abs($0.y) < 20 }).map()
        for (x, y) in [(110.0, 96.0), (146, 96), (128, 80), (128, 112)] { XCTAssertNil(HoleFinder.find(in: open, at: x, y)) }
    }

    /// Un point touché à côté se pose sur l'arête, mais pas de loin.
    func testSnapping() throws {
        let map = Plate(hole: round(30)).map()
        for angle in [0.0, 1.3, 2.9, 4.4] {
            func pixel(_ r: Double) -> Vec2 { Vec2(128 + r * cos(angle) / 250 * 210, 96 - r * sin(angle) / 250 * 210) }
            for r in [11.0, 15, 20] {
                let t = pixel(r)
                let p = try XCTUnwrap(HoleFinder.snap(in: map, at: t.x, t.y))
                XCTAssertEqual(Vec2(p.x, p.y).length, 15, accuracy: 1.5, "touché à \(r)")
            }
            let far = pixel(45)
            XCTAssertNil(HoleFinder.snap(in: map, at: far.x, far.y))
        }
    }

    /// Tirer un point ne déforme que son voisinage.
    func testMoveHandle() throws {
        var p = try XCTUnwrap(HoleFinder.find(in: Plate(hole: round(30)).map(), at: 128, 96))
        let before = p
        let i = p.handles[3]
        let target = p.contour.centroid + (p.contour.points[i] - p.contour.centroid) * 1.2
        p.moveHandle(3, to: target)
        XCTAssertEqual(p.contour.points[i], target)
        for k in p.handles.indices where k != 3 {
            XCTAssertEqual(p.contour.points[p.handles[k]], before.contour.points[p.handles[k]])
        }
        XCTAssertFalse(p.contour.isSelfIntersecting)
        XCTAssertGreaterThan(p.contour.area, before.contour.area)
        p.moveHandle(0, to: p.contour.points[0] * 1.1)
        XCTAssertEqual(p.contour.count, before.contour.count)
        XCTAssertFalse(p.contour.isSelfIntersecting)
    }

    /// Le contour garde sa taille et sa place dans le repère du monde.
    func testMapped() throws {
        let p = try XCTUnwrap(HoleFinder.find(in: Plate(hole: box(50, 22, 11)).map(), at: 128, 96))
        func turn(_ v: Vec3) -> Vec3 { Vec3(v.z, v.x, v.y) }
        let shift = Vec3(100, -20, 7)
        let q = p.mapped(point: { turn($0) + shift }, direction: turn)
        XCTAssertEqual(q.contour.area, p.contour.area, accuracy: 1e-6)
        XCTAssertGreaterThan(q.contour.signedArea, 0)
        for (a, b) in zip(p.handlePoints, q.handlePoints) { XCTAssertLessThan((turn(a) + shift).distance(to: b), 1e-6) }
    }

    /// Le contour s'affiche après deux avis concordants et tient à deux images ratées.
    func testFilter() throws {
        let p = try XCTUnwrap(HoleFinder.find(in: Plate(hole: round(30)).map(), at: 128, 96))
        var f = ProposalFilter()
        f.update(p)
        XCTAssertNil(f.shown)
        f.update(p)
        XCTAssertEqual(f.shown, p)
        f.update(nil); f.update(nil)
        XCTAssertEqual(f.shown, p)
        f.update(nil)
        XCTAssertNil(f.shown)
    }
}
