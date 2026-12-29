import XCTest
@testable import GeometryKit

final class ScanCleanupTests: XCTestCase {
    func cylinder() -> Mesh {
        RoundPart.revolve([Vec2(0, 0), Vec2(10, 0), Vec2(10, 20), Vec2(0, 20)])
    }

    /// Grande face de table tournée vers le haut, en z = 0.
    func table() -> Mesh {
        Mesh(vertices: [Vec3(-100, -100, 0), Vec3(100, -100, 0), Vec3(100, 100, 0), Vec3(-100, 100, 0)],
             triangles: [Triangle(0, 1, 2), Triangle(0, 2, 3)])
    }

    func testFindsTableUnderObject() throws {
        let h = try XCTUnwrap(ScanCleanup.tableHeight(of: cylinder().appending(table())))
        XCTAssertEqual(h, 0, accuracy: 1e-6)
    }

    func testNoTableOnCleanObject() {
        XCTAssertNil(ScanCleanup.tableHeight(of: cylinder()))
        XCTAssertNil(ScanCleanup.removingTable(from: cylinder()))
    }

    func testRemovingTableLeavesClosedObject() throws {
        let m = try XCTUnwrap(ScanCleanup.removingTable(from: cylinder().appending(table())))
        XCTAssertTrue(m.welded().isWatertight)
        XCTAssertEqual(m.size.x, 20, accuracy: 0.1)
        XCTAssertEqual(m.size.z, 18.5, accuracy: 0.01)
        XCTAssertEqual(m.bounds?.min.z ?? -1, 0, accuracy: 1e-9)
    }

    func testCoverageScoreAndWeaknesses() {
        var c = ScanCoverage(center: .zero)
        XCTAssertEqual(c.score, 0)
        XCTAssertEqual(c.weaknesses.count, 3)
        for s in 0..<12 {
            let az = (Double(s) + 0.5) * 2 * .pi / 12
            c.record(camera: Vec3(cos(az) * 400, sin(az) * 400, 60))
            c.record(camera: Vec3(cos(az) * 300, sin(az) * 300, 300))
            c.record(camera: Vec3(cos(az) * 150, sin(az) * 150, 400))
        }
        c.record(camera: Vec3(0, 1, 500))
        XCTAssertEqual(c.score, 100)
        XCTAssertTrue(c.weaknesses.isEmpty)
    }
}
