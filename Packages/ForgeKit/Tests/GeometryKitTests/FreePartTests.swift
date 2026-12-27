import XCTest
@testable import GeometryKit

/// Création libre (F-55) : formes aux cotes, trous, taraudages, points de départ.
final class FreePartTests: XCTestCase {
    func testPlateWithTwoHolesIsClosedAndLighter() throws {
        let plain = extrude(.roundedRectangle(width: 60, height: 20, cornerRadius: 2), from: 0, to: 4)
        let drilled = extrude(.roundedRectangle(width: 60, height: 20, cornerRadius: 2),
                              holes: [Contour.circle(diameter: 5, segments: 48).translated(by: Vec2(-20, 0)),
                                      Contour.circle(diameter: 5, segments: 48).translated(by: Vec2(20, 0))],
                              from: 0, to: 4)
        XCTAssertTrue(drilled.isWatertight)
        let holeVolume = 2 * Double.pi * 2.5 * 2.5 * 4
        XCTAssertEqual(plain.signedVolume - drilled.signedVolume, holeVolume, accuracy: holeVolume * 0.02)
    }

    func testThreadedCapHasThreadedHoleInTheMiddle() throws {
        let cap = FreePart.threadedCap(diameter: 30, height: 8, thread: 8)
        XCTAssertEqual(cap.elements[0].holes.first?.threadPitch, 1.25)
        XCTAssertTrue(cap.summary.contains("M8"))
        let mesh = try cap.build()
        let b = try XCTUnwrap(mesh.bounds)
        XCTAssertEqual(b.max.x - b.min.x, 30, accuracy: 0.1)
        XCTAssertEqual(b.max.z - b.min.z, 8, accuracy: 0.1)
        // Le disque percé reste un volume positif, plus petit qu'un disque plein.
        XCTAssertLessThan(mesh.signedVolume, Double.pi * 15 * 15 * 8)
        XCTAssertGreaterThan(mesh.signedVolume, 0)
    }

    func testBlindHoleKeepsTheBottom() throws {
        let part = FreePart(elements: [FreeElement(shape: .cylinder, width: 20, height: 10, holes: [FreeHole(diameter: 6, depth: 6)])])
        let mesh = try part.build()
        let full = Double.pi * 100 * 10
        let hole = Double.pi * 9 * 6
        XCTAssertEqual(mesh.signedVolume, full - hole, accuracy: full * 0.03)
    }

    func testHoleTooCloseToTheEdgeIsRefused() {
        let part = FreePart(elements: [FreeElement(shape: .cylinder, width: 10, height: 5, holes: [FreeHole(diameter: 9)])])
        XCTAssertThrowsError(try part.build()) { XCTAssertEqual($0 as? FreePartError, .holeOutside("Forme 1 (cylindre)")) }
    }

    func testOverlappingHolesAreRefused() {
        let part = FreePart(elements: [FreeElement(shape: .box, width: 40, length: 20, height: 4,
                                                   holes: [FreeHole(diameter: 6, x: 0), FreeHole(diameter: 6, x: 4)])])
        XCTAssertThrowsError(try part.build())
    }

    func testHolesOnlyInStraightShapes() {
        let part = FreePart(elements: [FreeElement(shape: .dome, width: 20, height: 10, holes: [FreeHole(diameter: 4)])])
        XCTAssertThrowsError(try part.build())
    }

    func testTooBigIsRefused() {
        XCTAssertThrowsError(try FreePart(elements: [FreeElement(shape: .box, width: 350, length: 20, height: 4)]).build())
    }

    func testBoltHasHeadAndThreadedRod() throws {
        let mesh = try FreePart.bolt(thread: 8, length: 25).build()
        let b = try XCTUnwrap(mesh.bounds)
        XCTAssertEqual(b.max.z - b.min.z, 25 + 5, accuracy: 0.2)
    }

    func testLyingElementBecomesHorizontal() throws {
        let rod = FreePart(elements: [FreeElement(shape: .cylinder, width: 10, height: 80, lying: true)])
        let b = try XCTUnwrap(try rod.build().bounds)
        XCTAssertEqual(b.max.x - b.min.x, 80, accuracy: 0.1)
        XCTAssertEqual(b.max.z - b.min.z, 10, accuracy: 0.1)
        XCTAssertEqual(b.min.z, 0, accuracy: 0.01)
    }

    func testRotationTurnsAroundVertical() throws {
        let bar = FreePart(elements: [FreeElement(shape: .box, width: 60, length: 10, height: 4, rotation: 90)])
        let b = try XCTUnwrap(try bar.build().bounds)
        XCTAssertEqual(b.max.y - b.min.y, 60, accuracy: 0.1)
    }

    func testScannedProfileIsScaledToRequestedSize() throws {
        let scanned = Contour.ellipse(width: 33, height: 21)
        let part = FreePart(elements: [FreeElement(shape: .profile, width: 30, length: 20, height: 3, profile: scanned)])
        let b = try XCTUnwrap(try part.build().bounds)
        XCTAssertEqual(b.max.x - b.min.x, 30, accuracy: 0.1)
        XCTAssertEqual(b.max.y - b.min.y, 20, accuracy: 0.1)
    }

    func testEveryStarterBuilds() throws {
        for (title, part) in FreePart.starters {
            let mesh = try part.build()
            XCTAssertFalse(mesh.isEmpty, title)
            XCTAssertGreaterThan(mesh.signedVolume, 0, title)
        }
    }

    func testRoundTripsThroughJSON() throws {
        let part = FreePart.bracket()
        let data = try JSONEncoder().encode(part)
        XCTAssertEqual(try JSONDecoder().decode(FreePart.self, from: data), part)
    }

    func testThreadNames() {
        XCTAssertEqual(FreePart.threadName(diameter: 8, pitch: 1.25), "M8")
        XCTAssertEqual(FreePart.threadName(diameter: 8, pitch: 1), "Ø 8 pas 1")
    }
}
