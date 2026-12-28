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

    // MARK: Creuser (F-57) et visser (F-58)

    func testHollowBoxIsOpenAtTheTopAndPrintable() throws {
        let box = FreePart.hollowBox(width: 40, length: 40, height: 20, wall: 2)
        var square = box
        square.elements[0].cornerRadius = 0
        let mesh = try square.build()
        let expected = 40.0 * 40 * 20 - 36 * 36 * 18
        XCTAssertEqual(mesh.signedVolume, expected, accuracy: expected * 0.03)
        XCTAssertTrue(MeshQuality.check(mesh).verdict.isPrintable)
        XCTAssertEqual(mesh.size.z, 20, accuracy: 0.01)
    }

    func testCutCylinderMakesAPocket() throws {
        let part = FreePart(elements: [
            FreeElement(shape: .box, width: 50, length: 50, height: 10),
            FreeElement(shape: .cylinder, width: 20, height: 6, z: 4, cut: true),
        ])
        let mesh = try part.build()
        let pocket = Double.pi * 10 * 10 * 6
        // Les tranches se recouvrent de 0,05 mm (un seul volume au tranchage) : compté deux fois ici.
        let overlap = 50.0 * 50 * 0.05
        XCTAssertEqual(mesh.signedVolume, 50 * 50 * 10 - pocket + overlap, accuracy: pocket * 0.05)
        XCTAssertTrue(MeshQuality.check(mesh).verdict.isPrintable)
    }

    func testThroughHoleCrossesTheShapeAbove() throws {
        let plate = FreeElement(shape: .box, width: 60, length: 30, height: 4, holes: [FreeHole(diameter: 5)])
        let post = FreeElement(shape: .cylinder, width: 16, height: 10, z: 3.95)
        let alone = try FreePart(elements: [post]).build().signedVolume
        let mesh = try FreePart(elements: [plate, post]).build()
        let plateVolume = try FreePart(elements: [plate]).build().signedVolume
        let column = Double.pi * 2.5 * 2.5 * 10
        XCTAssertEqual(mesh.signedVolume - plateVolume, alone - column, accuracy: column * 0.1)
    }

    func testNotchAcrossTheEdgeUsesTheCuttingEngine() throws {
        let part = FreePart(elements: [
            FreeElement(shape: .box, width: 40, length: 20, height: 10),
            FreeElement(shape: .box, width: 10, length: 10, height: 20, x: 20, z: -5, cut: true),
        ])
        let mesh = try part.build()
        let notch = 5.0 * 10 * 10
        XCTAssertEqual(mesh.signedVolume, 40 * 20 * 10 - notch, accuracy: 5)
        // Plus aucune matière dans l'encoche (x > 15, |y| < 5).
        XCTAssertFalse(mesh.vertices.contains { $0.x > 15.01 && abs($0.y) < 4.99 })
    }

    func testBottleCapIsHollowAndThreaded() throws {
        let cap = FreePart.bottleCap()
        let mesh = try cap.build()
        let outer = cap.elements[0]
        let full = Double.pi * pow(outer.width / 2, 2) * outer.height
        XCTAssertLessThan(mesh.signedVolume, full * 0.5, "l'intérieur doit être creusé")
        XCTAssertEqual(mesh.size.z, outer.height, accuracy: 0.01)
        XCTAssertTrue(cap.summary.contains("Creux"))
        let report = MeshQuality.check(mesh)
        XCTAssertTrue(report.verdict.isPrintable, "\(report.verdict)")
        // Le filet reste dans le fichier.
        XCTAssertGreaterThan(report.mesh.triangles.count, try FreePart(elements: [cap.elements[0]]).build().triangles.count + 500)
    }

    func testOnlyCutsIsRefused() {
        let part = FreePart(elements: [FreeElement(shape: .cylinder, width: 10, height: 5, cut: true)])
        XCTAssertThrowsError(try part.build()) { XCTAssertEqual($0 as? FreePartError, .onlyCuts) }
    }

    func testOldRecipesStillDecode() throws {
        let old = #"{"name":"Pièce","elements":[{"id":"7C3E5C5A-0000-4000-8000-000000000001","shape":"cylinder","width":30,"length":0,"height":8,"cornerRadius":0,"pitch":0,"x":0,"y":0,"z":0,"rotation":0,"lying":false,"holes":[]}]}"#
        let part = try JSONDecoder().decode(FreePart.self, from: Data(old.utf8))
        XCTAssertFalse(part.elements[0].isCut)
        XCTAssertNil(part.elements[0].wall)
    }
}

final class PlacementTests: XCTestCase {
    func testShapeTouchedOnTopSitsThere() {
        let e = FreeElement(shape: .cylinder, width: 10, height: 5)
        let p = FreePart.placed([e], at: Vec3(12, -4, 20), normal: Vec3(0, 0, 1))[0]
        XCTAssertEqual(p.x, 12); XCTAssertEqual(p.y, -4)
        XCTAssertEqual(p.z, 19.95, accuracy: 1e-9)
        XCTAssertFalse(p.lying)
    }

    func testShapeTouchedOnASideSticksOutOfIt() throws {
        let e = FreeElement(shape: .cylinder, width: 10, height: 15)
        let p = FreePart.placed([e], at: Vec3(0, 20, 8), normal: Vec3(0, 1, 0))[0]
        XCTAssertTrue(p.lying)
        XCTAssertEqual(p.rotation, 90, accuracy: 1e-9)
        let b = try XCTUnwrap(try FreePart(elements: [p]).build().bounds)
        // Elle part du flanc (y = 20) et sort de 15 mm vers +y, centrée à la hauteur touchée.
        XCTAssertEqual(b.min.y, 19.95, accuracy: 0.05)
        XCTAssertEqual(b.max.y, 34.95, accuracy: 0.05)
        XCTAssertEqual((b.min.z + b.max.z) / 2, 8, accuracy: 0.05)
    }
}

final class CSGTests: XCTestCase {
    func testSubtractingACylinderFromABlockIsClosed() {
        let block = extrude(Contour([Vec2(-15, -15), Vec2(15, -15), Vec2(15, 15), Vec2(-15, 15)]), from: 0, to: 8)
        let drill = extrude(.circle(diameter: 8, segments: 48), from: -1, to: 9)
        let m = CSG.subtract(block, drill)
        let hole = extrude(.circle(diameter: 8, segments: 48), from: 0, to: 8).signedVolume
        XCTAssertEqual(m.signedVolume, 30 * 30 * 8 - hole, accuracy: 0.5)
        XCTAssertTrue(m.isWatertight)
    }

    func testSubtractingSomethingFarAwayChangesNothing() {
        let a = extrude(.circle(diameter: 10, segments: 32), from: 0, to: 5)
        let b = extrude(.circle(diameter: 10, segments: 32), from: 0, to: 5).translated(by: Vec3(100, 0, 0))
        XCTAssertEqual(CSG.subtract(a, b), a)
    }
}

final class FinishTests: XCTestCase {
    func testRoundedBoxHasNoSharpTopEdge() throws {
        let plain = try FreePart(elements: [FreeElement(shape: .box, width: 40, length: 30, height: 10)]).build()
        let round = try FreePart(elements: [FreeElement(shape: .box, width: 40, length: 30, height: 10, fillet: 2)]).build()
        XCTAssertTrue(round.isWatertight)
        XCTAssertLessThan(round.signedVolume, plain.signedVolume)
        XCTAssertGreaterThan(round.signedVolume, plain.signedVolume * 0.9)
        // Plus aucun point sur l'arête vive du haut : en haut, on est en retrait de 2 mm.
        let topEdge = round.vertices.filter { $0.z > 9.99 && abs($0.x) > 19.9 }
        XCTAssertTrue(topEdge.isEmpty)
        let corner = round.vertices.filter { abs($0.x) > 19.95 && abs($0.y) > 14.95 }
        XCTAssertTrue(corner.isEmpty, "les angles verticaux sont arrondis aussi")
    }

    func testRoundedCylinderWithHoleIsPrintable() throws {
        let mesh = try FreePart(elements: [FreeElement(shape: .cylinder, width: 30, height: 8, holes: [FreeHole(diameter: 6)], fillet: 1.5)]).build()
        XCTAssertTrue(MeshQuality.check(mesh).verdict.isPrintable)
        XCTAssertLessThan(mesh.signedVolume, Double.pi * 15 * 15 * 8 - Double.pi * 9 * 8)
    }

    func testStrokeTextSitsOnTopAndFits() throws {
        let strokes = FreePart.strokeText("EAU", size: 10, depth: 0.8, z: 5)
        XCTAssertFalse(strokes.isEmpty)
        let mesh = try FreePart(elements: [FreeElement(shape: .box, width: 50, length: 20, height: 5)] + strokes).build()
        let b = try XCTUnwrap(mesh.bounds)
        XCTAssertEqual(b.max.z, 5.75, accuracy: 0.01)
        let text = try XCTUnwrap(try FreePart(elements: strokes).build().bounds)
        XCTAssertLessThan(text.max.x, 20, "le texte tient sur la plaque")
        XCTAssertTrue(FreePart.strokeText("é", size: 6, depth: 1, z: 0).count == FreePart.strokeText("E", size: 6, depth: 1, z: 0).count)
    }

    func testEngravedTextRemovesMatter() throws {
        let box = FreeElement(shape: .box, width: 50, length: 20, height: 5)
        let plain = try FreePart(elements: [box]).build()
        let mesh = try FreePart(elements: [box] + FreePart.strokeText("12", size: 8, depth: 0.8, z: 5, engraved: true)).build()
        XCTAssertLessThan(mesh.signedVolume, plain.signedVolume - 1)
        XCTAssertEqual(mesh.bounds?.max.z ?? 0, 5, accuracy: 0.01)
    }

    func testRowCircleMirror() {
        let e = FreeElement(shape: .cylinder, width: 6, height: 4, x: 10)
        let row = FreePart.row(of: e, count: 4, spacing: 15)
        XCTAssertEqual(row.map(\.x), [25, 40, 55])
        let ring = FreePart.circle(of: e, count: 6, diameter: 40)
        XCTAssertEqual(ring.count, 6)
        for c in ring { XCTAssertEqual(hypot(c.x, c.y), 20, accuracy: 1e-9) }
        XCTAssertEqual(FreePart.mirrored(e).x, -10)
        let holes = FreePart.holesOnCircle(FreeHole(diameter: 4), count: 6, diameter: 40)
        XCTAssertEqual(holes.count, 6)
        XCTAssertEqual(Set(holes.map(\.id)).count, 6)
    }

    func testReadyPiecesBuild() throws {
        for piece in FreePart.readyPieces {
            let mesh = try FreePart(elements: piece.elements).build()
            XCTAssertGreaterThan(mesh.signedVolume, 0, piece.name)
        }
        XCTAssertEqual(FreePart.readyPiece(in: "ajoute une charnière")?.name, "Charnière")
        XCTAssertNil(FreePart.readyPiece(in: "un cylindre de 10"))
    }
}
