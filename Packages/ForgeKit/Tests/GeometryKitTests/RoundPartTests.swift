import XCTest
@testable import GeometryKit

final class RoundPartTests: XCTestCase {
    /// Cylindre de rayon 10 et de hauteur 20, posé en z = 0.
    func cylinder(radius: Double = 10, height: Double = 20, at center: Vec2 = .zero) -> Mesh {
        RoundPart.revolve([Vec2(0, 0), Vec2(radius, 0), Vec2(radius, height), Vec2(0, height)])
            .translated(by: Vec3(center.x, center.y, 0))
    }

    func box(_ sx: Double, _ sy: Double, _ sz: Double) -> Mesh {
        let v = [Vec3(0, 0, 0), Vec3(sx, 0, 0), Vec3(sx, sy, 0), Vec3(0, sy, 0),
                 Vec3(0, 0, sz), Vec3(sx, 0, sz), Vec3(sx, sy, sz), Vec3(0, sy, sz)]
        let t = [Triangle(0, 2, 1), Triangle(0, 3, 2), Triangle(4, 5, 6), Triangle(4, 6, 7),
                 Triangle(0, 1, 5), Triangle(0, 5, 4), Triangle(1, 2, 6), Triangle(1, 6, 5),
                 Triangle(2, 3, 7), Triangle(2, 7, 6), Triangle(3, 0, 4), Triangle(3, 4, 7)]
        return Mesh(vertices: v, triangles: t)
    }

    func testFitCircle() throws {
        let pts = (0..<36).map { i -> Vec2 in
            let a = Double(i) / 36 * 2 * .pi
            return Vec2(3 + 10 * cos(a), -2 + 10 * sin(a))
        }
        let c = try XCTUnwrap(RoundPart.fitCircle(pts))
        XCTAssertEqual(c.center.x, 3, accuracy: 1e-6)
        XCTAssertEqual(c.center.y, -2, accuracy: 1e-6)
        XCTAssertEqual(c.radius, 10, accuracy: 1e-6)
    }

    func testRevolvedCylinderIsClosedWithRightVolume() {
        let m = cylinder()
        XCTAssertTrue(m.welded().isWatertight)
        XCTAssertEqual(m.signedVolume, .pi * 100 * 20, accuracy: .pi * 100 * 20 * 0.01)
    }

    func testCylinderIsRoundAndAxisFound() throws {
        let a = try XCTUnwrap(RoundPart.analyze(cylinder(at: Vec2(30, 40))))
        XCTAssertTrue(a.isRound)
        XCTAssertEqual(a.axis.x, 30, accuracy: 0.5)
        XCTAssertEqual(a.axis.y, 40, accuracy: 0.5)
        XCTAssertEqual(a.radii[a.radii.count / 2], 10, accuracy: 0.1)
        XCTAssertEqual(a.height, 20, accuracy: 1e-6)
    }

    func testBoxIsNotRound() throws {
        let a = try XCTUnwrap(RoundPart.analyze(box(40, 10, 20)))
        XCTAssertFalse(a.isRound)
    }

    func testSolidRebuildKeepsSize() throws {
        let a = try XCTUnwrap(RoundPart.analyze(cylinder()))
        let m = RoundPart.rebuild(a)
        XCTAssertTrue(m.welded().isWatertight)
        XCTAssertEqual(m.size.x, 20, accuracy: 0.1)
        XCTAssertEqual(m.size.z, 20, accuracy: 1e-6)
        XCTAssertEqual(m.bounds?.min.z ?? -1, 0, accuracy: 1e-9)
    }

    func testHollowRebuildIsABowl() throws {
        let a = try XCTUnwrap(RoundPart.analyze(cylinder()))
        let m = RoundPart.rebuild(a, wall: 2)
        XCTAssertTrue(m.welded().isWatertight)
        XCTAssertGreaterThan(m.signedVolume, 0)
        // Paroi de 2 mm et fond de 2 mm : 10² × 20 − 8² × 18, au polygone près.
        let expected = Double.pi * (100 * 20 - 64 * 18)
        XCTAssertEqual(m.signedVolume, expected, accuracy: expected * 0.05)
        XCTAssertEqual(m.size.z, 20, accuracy: 1e-6)
    }
}
