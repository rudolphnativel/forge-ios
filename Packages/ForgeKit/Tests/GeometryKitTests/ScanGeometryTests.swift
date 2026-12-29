import Foundation
import XCTest
@testable import GeometryKit

final class ScanGeometryTests: XCTestCase {
    func testProjectUnprojectRoundTrip() throws {
        let cam = PinholeCamera.looking(from: Vec3(300, 0, 200), at: Vec3(0, 0, 40), fx: 500, width: 640, height: 480)
        let p = Vec3(10, -20, 50)
        let q = try XCTUnwrap(cam.project(p))
        let back = cam.unproject(u: q.u, v: q.v, depth: q.depth)
        XCTAssertEqual(back.distance(to: p), 0, accuracy: 1e-6)
        // La cible tombe au centre de l'image.
        let c = try XCTUnwrap(cam.project(Vec3(0, 0, 40)))
        XCTAssertEqual(c.u, 320, accuracy: 1e-6)
        XCTAssertEqual(c.v, 240, accuracy: 1e-6)
        // Un point plus haut est plus haut dans l'image (v plus petit).
        XCTAssertLessThan(try XCTUnwrap(cam.project(Vec3(0, 0, 80))).v, 240)
    }

    func testRobustPlaneIgnoresOutliers() throws {
        var rng = PlaneFit.SplitMix(seed: 3)
        var pts: [Vec3] = []
        for _ in 0..<700 {
            pts.append(Vec3(rng.unit() * 300 - 150, rng.unit() * 300 - 150, 5 + (rng.unit() - 0.5) * 2))
        }
        for _ in 0..<300 {
            pts.append(Vec3(rng.unit() * 300 - 150, rng.unit() * 300 - 150, rng.unit() * 200 + 10))
        }
        let plane = try XCTUnwrap(PlaneFit.robust(pts))
        XCTAssertGreaterThan(plane.normal.z, 0.999)
        XCTAssertEqual(plane.signedDistance(Vec3(0, 0, 5)), 0, accuracy: 0.5)
    }

    /// Nuage d'un bol de 90 mm vu de quatre côtés et d'en haut.
    func bowlCloud() -> [Vec3] {
        let shape = SyntheticScan.Shape.bowl(radius: 45, wall: 2)
        var cams = SyntheticScan.orbit(count: 4, distance: 300, height: 180, target: Vec3(0, 0, 20), width: 96, height: 72, fx: 90)
        cams.append(PinholeCamera.looking(from: Vec3(1, 0, 350), at: Vec3(0, 0, 0), fx: 90, width: 96, height: 72))
        return cams.flatMap { SyntheticScan.depth(of: shape, camera: $0, noise: 1).points() }
    }

    func testBowlBoxFromTapAndTableFit() throws {
        let cloud = bowlCloud()
        let floor = try XCTUnwrap(PlaneFit.robust(cloud))
        XCTAssertEqual(floor.signedDistance(.zero), 0, accuracy: 1)
        // On touche le flanc du bol.
        let box = try XCTUnwrap(ObjectBox.find(points: cloud, floor: floor, tapped: Vec3(44, 0, 30)))
        XCTAssertGreaterThanOrEqual(box.size.x, 85)
        XCTAssertLessThanOrEqual(box.size.x, 110)
        XCTAssertGreaterThanOrEqual(box.size.y, 85)
        XCTAssertLessThanOrEqual(box.size.y, 110)
        XCTAssertGreaterThanOrEqual(box.height, 42)
        XCTAssertLessThanOrEqual(box.height, 56)
        XCTAssertTrue(box.contains(Vec3(0, 0, 20)))
        XCTAssertFalse(box.contains(Vec3(150, 0, 20)))
    }

    func testTapOnTableFindsNoObject() throws {
        let cloud = bowlCloud()
        let floor = try XCTUnwrap(PlaneFit.robust(cloud))
        XCTAssertNil(ObjectBox.find(points: cloud, floor: floor, tapped: Vec3(150, 150, 0)))
    }

    func testBoxMaskCoversObjectOnly() throws {
        let floor = Plane(origin: .zero, normal: Vec3(0, 0, 1))
        let box = ObjectBox(floor: floor, base: .zero, halfU: 30, halfV: 30, height: 60)
        let cam = PinholeCamera.looking(from: Vec3(400, 0, 150), at: Vec3(0, 0, 30), fx: 400, width: 320, height: 240)
        let mask = BoxMask.mask(of: box, in: cam)
        XCTAssertEqual(mask.count, 320 * 240)
        XCTAssertEqual(mask[120 * 320 + 160], 255, "le centre de la boîte est dans le masque")
        XCTAssertEqual(mask[2 * 320 + 2], 0, "le coin de l'image est hors du masque")
        let share = Double(mask.filter { $0 == 255 }.count) / Double(mask.count)
        XCTAssertGreaterThan(share, 0.02)
        XCTAssertLessThan(share, 0.5)
    }

    func testCubeDepthHasRightDistance() throws {
        let cam = PinholeCamera.looking(from: Vec3(300, 0, 20), at: Vec3(0, 0, 20), fx: 60, width: 64, height: 48)
        let frame = SyntheticScan.depth(of: .cube(side: 40), camera: cam)
        // Au centre : la face du cube à x = 20, donc 280 mm.
        let d = frame.depth[24 * 64 + 32]
        XCTAssertEqual(Double(d), 0.280, accuracy: 0.002)
        let p = try XCTUnwrap(frame.point(32, 24))
        XCTAssertEqual(p.x, 20, accuracy: 2)
    }

    func testTakeRoundTrip() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("essai-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let cam = PinholeCamera.looking(from: Vec3(300, 0, 150), at: .zero, fx: 500, width: 640, height: 480)
        let floor = Plane(origin: .zero, normal: Vec3(0, 0, 1))
        var take = ScanTake(appVersion: "v0.022.00", device: "test", createdAt: Date(timeIntervalSince1970: 1_000_000),
                            box: ObjectBox(floor: floor, base: .zero, halfU: 40, halfV: 40, height: 50))
        take.shots.append(.init(index: 0, time: 0.5, camera: cam, depthWidth: 4, depthHeight: 3, tracking: "normal",
                                gravityARKit: [0, -1, 0], gravityMotion: [0.1, -0.9, 0.2], message: "Tourne"))
        take.shots.append(.init(index: 1, time: 0.9, camera: cam, depthWidth: 4, depthHeight: 3, tracking: "normal",
                                gravityARKit: [0, -1, 0], accepted: false, reason: "flou"))
        try take.write(to: folder)
        let depth: [Float] = (0..<12).map { Float($0) / 10 }
        try ScanTake.writeDepth(depth, to: folder.appendingPathComponent("0000.depth"))
        let read = try ScanTake.read(from: folder)
        XCTAssertEqual(read, take)
        XCTAssertEqual(read.acceptedShots.count, 1)
        let frame = try read.depthFrame(read.shots[0], in: folder)
        XCTAssertEqual(frame.depth, depth)
        XCTAssertEqual(frame.camera.width, 4)
    }
}
