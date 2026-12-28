import XCTest
@testable import GeometryKit

final class MeshEditTests: XCTestCase {
    private func box(_ w: Double, _ l: Double, _ h: Double) throws -> Mesh {
        try FreePart(elements: [FreeElement(shape: .box, width: w, length: l, height: h)]).build()
    }

    func testCutKeepsBottomClosed() throws {
        let cut = try MeshEdit.cut(try box(40, 30, 20), at: 10)
        XCTAssertTrue(cut.isWatertight)
        XCTAssertEqual(cut.signedVolume, 40 * 30 * 10, accuracy: 1)
        XCTAssertEqual(cut.bounds?.max.z ?? 0, 10, accuracy: 0.01)
    }

    func testCutKeepsTopClosed() throws {
        let cut = try MeshEdit.cut(try box(40, 30, 20), at: 5, keepBelow: false)
        XCTAssertTrue(cut.isWatertight)
        XCTAssertEqual(cut.signedVolume, 40 * 30 * 15, accuracy: 1)
        XCTAssertEqual(cut.bounds?.min.z ?? 0, 5, accuracy: 0.01)
    }

    func testCutThroughAHoleKeepsTheHole() throws {
        let ring = try FreePart(elements: [FreeElement(shape: .cylinder, width: 40, height: 20, holes: [FreeHole(diameter: 10)])]).build()
        let cut = try MeshEdit.cut(ring, at: 10)
        XCTAssertTrue(cut.isWatertight)
        XCTAssertEqual(cut.signedVolume, ring.signedVolume / 2, accuracy: ring.signedVolume * 0.01)
    }

    func testThickenGrowsTheVolume() throws {
        let cube = try box(20, 20, 20)
        let thick = try MeshEdit.thicken(cube, by: 1)
        XCTAssertTrue(thick.isWatertight)
        XCTAssertGreaterThan(thick.signedVolume, cube.signedVolume + 1000)
        XCTAssertLessThan(thick.signedVolume, 22 * 22 * 22 + 1)
    }

    func testCarveDrillsTheScan() throws {
        let scan = try box(40, 30, 10)
        let drill = FreePart(elements: [FreeElement(shape: .cylinder, width: 6, height: 12, x: 5, z: -1, cut: true)])
        XCTAssertTrue(drill.isOnlyCuts)
        let carved = try MeshEdit.carve(scan, with: drill)
        XCTAssertEqual(carved.signedVolume, scan.signedVolume - .pi * 9 * 10, accuracy: 5)
    }

    func testCradleHasTheShapeInside() throws {
        let piece = try FreePart(elements: [FreeElement(shape: .cylinder, width: 20, height: 10)]).build()
        let cradle = try MeshEdit.cradle(for: piece)
        let b = try XCTUnwrap(cradle.bounds)
        XCTAssertGreaterThan(b.max.x - b.min.x, 28)
        let blockVolume = (b.max.x - b.min.x) * (b.max.y - b.min.y) * (b.max.z - b.min.z)
        XCTAssertLessThan(cradle.signedVolume, blockVolume - .pi * 100 * 4)
        XCTAssertGreaterThan(cradle.signedVolume, 0)
    }

    func testOpenSurfaceIsRefused() {
        let open = Mesh(vertices: [Vec3(0, 0, 0), Vec3(1, 0, 0), Vec3(0, 1, 0)], triangles: [Triangle(0, 1, 2)])
        XCTAssertThrowsError(try MeshEdit.cut(open, at: 0.5)) { XCTAssertEqual($0 as? MeshEditError, .notClosed) }
        XCTAssertFalse(MeshEdit.isClosed(open))
    }
}

final class FreeFitTests: XCTestCase {
    func testLooserCapOpensTheThreadOnly() throws {
        let cap = FreePart.bottleCap()
        let looser = try XCTUnwrap(cap.fitAdjusted(looser: true))
        XCTAssertEqual(looser.elements[1].width, cap.elements[1].width + 0.2, accuracy: 1e-9)
        XCTAssertEqual(looser.elements[0].width, cap.elements[0].width, "l'extérieur ne bouge pas")
        let tighter = try XCTUnwrap(cap.fitAdjusted(looser: false))
        XCTAssertEqual(tighter.elements[1].width, cap.elements[1].width - 0.2, accuracy: 1e-9)
    }

    func testHolesOpenWhenNothingIsLocked() throws {
        let plate = FreePart(elements: [FreeElement(shape: .box, width: 40, length: 20, height: 4, holes: [FreeHole(diameter: 5)])])
        XCTAssertEqual(try XCTUnwrap(plate.fitAdjusted(looser: true)).elements[0].holes[0].diameter, 5.2, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(plate.fitAdjusted(looser: true)).elements[0].width, 40)
        XCTAssertNil(FreePart(elements: [FreeElement(shape: .dome, width: 20, height: 5)]).fitAdjusted(looser: true))
    }
}
