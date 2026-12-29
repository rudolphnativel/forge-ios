import Foundation
import XCTest
@testable import GeometryKit

final class DepthFusionTests: XCTestCase {
    func box(half: Double, height: Double) -> ObjectBox {
        ObjectBox(floor: Plane(origin: .zero, normal: Vec3(0, 0, 1)), base: .zero, halfU: half, halfV: half, height: height)
    }

    func cameras(top: Bool) -> [PinholeCamera] {
        var cams = SyntheticScan.orbit(count: 8, distance: 300, height: 150, target: Vec3(0, 0, 25))
        if top { cams.append(PinholeCamera.looking(from: Vec3(1, 0, 300), at: .zero, fx: 60, width: 64, height: 48)) }
        return cams
    }

    func fuse(_ shape: SyntheticScan.Shape, box: ObjectBox, top: Bool = true, noise: Double = 0) -> DepthFusion {
        var fusion = DepthFusion(box: box)
        for (k, cam) in cameras(top: top).enumerated() {
            fusion.integrate(SyntheticScan.depth(of: shape, camera: cam, noise: noise, seed: UInt64(k + 1)))
        }
        return fusion
    }

    func volume(_ m: Mesh) -> Double {
        m.triangles.reduce(0) { sum, t in
            sum + m.vertices[t.a].dot(m.vertices[t.b].cross(m.vertices[t.c])) / 6
        }
    }

    func testCubeComesOutAtSize() throws {
        let fusion = fuse(.cube(side: 60), box: box(half: 36, height: 66), noise: 3)
        let mesh = fusion.surface().keepingLargeComponents(minimumShare: 0.2)
        let b = try XCTUnwrap(mesh.bounds)
        // Cotes lues sur les faces (2 % des sommets écartés de chaque côté : les arêtes
        // s'arrondissent d'un cube de grille, comme annoncé « à 3 mm près, pas le détail »).
        func span(_ values: [Double]) -> Double {
            let s = values.sorted()
            return s[s.count * 98 / 100] - s[s.count * 2 / 100]
        }
        XCTAssertEqual(span(mesh.vertices.map(\.x)), 60, accuracy: 3)
        XCTAssertEqual(span(mesh.vertices.map(\.y)), 60, accuracy: 3)
        XCTAssertLessThan(b.max.x - b.min.x, 72)
        XCTAssertEqual(b.max.z, 60, accuracy: 3)
        XCTAssertEqual(volume(mesh), 216_000, accuracy: 216_000 * 0.15)
    }

    func testBowlStaysHollow() throws {
        let shape = SyntheticScan.Shape.bowl(radius: 45, wall: 5)
        let fusion = fuse(shape, box: box(half: 51, height: 51))
        let mesh = fusion.surface().keepingLargeComponents(minimumShare: 0.2)
        let envelope = 2.0 / 3.0 * .pi * pow(45, 3)
        XCTAssertGreaterThan(volume(mesh), envelope * 0.15)
        XCTAssertLessThan(volume(mesh), envelope * 0.55, "le creux du bol a été rempli")
        // Le milieu du creux est vide, la paroi est pleine.
        let side = fusion.cells + 1
        func value(at p: Vec3) -> Float {
            let q = (p - fusion.origin) / fusion.voxel
            let i = Int(q.x.rounded()), j = Int(q.y.rounded()), k = Int(q.z.rounded())
            return fusion.value((k * side + j) * side + i)
        }
        XCTAssertLessThan(value(at: Vec3(0, 0, 30)), 0)
        XCTAssertGreaterThan(value(at: Vec3(0, 0, 2)), 0)
    }

    func testNothingOutsideTheBox() throws {
        let b = box(half: 36, height: 66)
        let mesh = fuse(.cube(side: 60), box: b).surface()
        XCTAssertFalse(mesh.vertices.isEmpty)
        let tolerance = 4.5
        for v in mesh.vertices {
            XCTAssertLessThanOrEqual(abs(v.x), 36 + tolerance)
            XCTAssertLessThanOrEqual(abs(v.y), 36 + tolerance)
            XCTAssertGreaterThanOrEqual(v.z, -tolerance)
            XCTAssertLessThanOrEqual(v.z, 66 + tolerance)
        }
    }

    func testCoverageNeedsTheTop() {
        let shape = SyntheticScan.Shape.cube(side: 60)
        let sides = fuse(shape, box: box(half: 36, height: 66), top: false).coverage()
        XCTAssertFalse(sides.topSeen)
        XCTAssertLessThanOrEqual(sides.score, 70)
        let all = fuse(shape, box: box(half: 36, height: 66), top: true).coverage()
        XCTAssertTrue(all.topSeen)
        XCTAssertGreaterThanOrEqual(all.seenWell, sides.seenWell - 0.02)
        XCTAssertGreaterThan(all.seenArea, 10_000)
    }

    func testCoverageFindsTheGapOnOneSide() throws {
        // Seulement trois vues du même côté : le côté opposé n'a jamais été vu.
        var fusion = DepthFusion(box: box(half: 36, height: 66))
        for cam in SyntheticScan.orbit(count: 8, distance: 300, height: 150, target: Vec3(0, 0, 25)).prefix(3) {
            fusion.integrate(SyntheticScan.depth(of: .cube(side: 60), camera: cam))
        }
        let c = fusion.coverage()
        XCTAssertGreaterThan(c.largestGapArea, 1_000)
        let center = try XCTUnwrap(c.largestGapCenter)
        // Les vues sont autour de +x / +y : le trou est du côté -x.
        XCTAssertLessThan(center.x, 0)
        XCTAssertNotNil(c.gapHint(objectCenter: Vec3(0, 0, 30)))
    }

    func testSeeCheckVerdicts() {
        let b = box(half: 36, height: 66)
        var good = SeeCheck()
        for cam in cameras(top: false).prefix(4) {
            good.add(SyntheticScan.depth(of: .cube(side: 60), camera: cam), box: b)
        }
        XCTAssertEqual(good.verdict, .good)
        // Objet invisible au LiDAR : la profondeur passe à travers jusqu'à la table.
        var none = SeeCheck()
        for cam in cameras(top: false).prefix(4) {
            none.add(SyntheticScan.depth(of: .cube(side: 1), camera: cam), box: b)
        }
        XCTAssertEqual(none.verdict, .none)
    }
}

extension DepthFusionTests {
    func testViewsPerTriangle() {
        var fusion = DepthFusion(box: box(half: 36, height: 66))
        for cam in SyntheticScan.orbit(count: 8, distance: 300, height: 150, target: Vec3(0, 0, 25)).prefix(3) {
            fusion.integrate(SyntheticScan.depth(of: .cube(side: 60), camera: cam))
        }
        let (mesh, views) = fusion.surfaceWithViews()
        XCTAssertEqual(views.count, mesh.triangles.count)
        // Face +x vue, face -x jamais vue.
        XCTAssertGreaterThan(fusion.views(at: Vec3(30, 0, 30)), 0)
        XCTAssertEqual(fusion.views(at: Vec3(-34, 0, 30)), 0)
    }
}

extension DepthFusionTests {
    func testSeeCheckMeasuresAndCause() {
        let b = box(half: 36, height: 66)
        var check = SeeCheck()
        for cam in cameras(top: false).prefix(3) {
            check.add(SyntheticScan.depth(of: .cube(side: 60), camera: cam), box: b)
        }
        XCTAssertNil(check.cause)
        XCTAssertEqual(check.measures["hauteurVue"] ?? 0, 60, accuracy: 3)
        var none = SeeCheck()
        none.add(SyntheticScan.depth(of: .cube(side: 1), camera: cameras(top: false)[0]), box: b)
        XCTAssertNotNil(none.cause)
        XCTAssertNotNil(none.verdict.remedy)
    }
}
