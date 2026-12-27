import XCTest
@testable import AIKit
@testable import GeometryKit

/// Création libre (F-55) : la phrase devient une liste de formes, la retouche ne repart pas de zéro.
final class FreeAssistantTests: XCTestCase {
    func testCapWithThreadInTheMiddle() throws {
        let p = try XCTUnwrap(FreeRules.create("Un bouchon de 30 mm avec un pas de vis M8 au milieu"))
        XCTAssertEqual(p.elements.count, 1)
        XCTAssertEqual(p.elements[0].width, 30)
        let hole = try XCTUnwrap(p.elements[0].holes.first)
        XCTAssertEqual(hole.diameter, 8)
        XCTAssertEqual(hole.threadPitch, 1.25)
        XCTAssertEqual(hole.x, 0)
        XCTAssertNoThrow(try p.build())
    }

    func testOldFamiliesStillWork() throws {
        let spacer = try XCTUnwrap(FreeRules.create("entretoise extérieur 12 intérieur 6,2 hauteur 15"))
        XCTAssertEqual(spacer.elements[0].holes.first?.diameter, 6.2)
        let plug = try XCTUnwrap(FreeRules.create("Bouchon rond pour un trou de 18 mm, profondeur 6 mm"))
        XCTAssertEqual(plug.elements.count, 2, "lèvre + corps")
        XCTAssertNoThrow(try plug.build())
    }

    func testNutAndBolt() throws {
        XCTAssertEqual(FreeRules.create("écrou M10")?.elements.first?.shape, .hexagon)
        let bolt = try XCTUnwrap(FreeRules.create("vis M6 longueur 30"))
        XCTAssertEqual(bolt.elements.last?.shape, .threadedRod)
        XCTAssertEqual(bolt.elements.last?.height, 30)
    }

    func testTallerKeepsThePartAndMovesWhatSitsOnTop() throws {
        let knob = FreePart.knob(diameter: 30, height: 15)
        let taller = try XCTUnwrap(FreeRules.modify(knob, with: "plus haut de 5 mm"))
        XCTAssertEqual(taller.elements[0].height, 20)
        XCTAssertEqual(taller.elements[1].z, knob.elements[1].z + 5, accuracy: 1e-9)
        XCTAssertEqual(taller.elements[0].holes, knob.elements[0].holes, "les trous restent")
    }

    func testAddFourHolesOnAPlate() throws {
        let plate = FreePart(elements: [FreeElement(shape: .box, width: 80, length: 50, height: 4)])
        let drilled = try XCTUnwrap(FreeRules.modify(plate, with: "ajoute quatre trous de 4 mm"))
        XCTAssertEqual(drilled.elements[0].holes.count, 4)
        XCTAssertNoThrow(try drilled.build())
    }

    func testThreadInTheMiddleThenBigger() throws {
        let disc = FreePart(elements: [FreeElement(shape: .cylinder, width: 40, height: 10)])
        let m8 = try XCTUnwrap(FreeRules.modify(disc, with: "pas de vis M8 au milieu"))
        XCTAssertEqual(m8.elements[0].holes.first?.threadPitch, 1.25)
        let m10 = try XCTUnwrap(FreeRules.modify(m8, with: "passe en M10"))
        XCTAssertEqual(m10.elements[0].holes.count, 1)
        XCTAssertEqual(m10.elements[0].holes.first?.diameter, 10)
        XCTAssertEqual(m10.elements[0].holes.first?.threadPitch, 1.5)
    }

    func testUnknownChangeIsReported() {
        XCTAssertNil(FreeRules.modify(FreePart.nut(), with: "fais-le joli"))
    }

    func testJSONRoundTripKeepsScannedContour() throws {
        let contour = Contour.ellipse(width: 30, height: 20)
        let part = FreePart(name: "Cache", elements: [
            FreeElement(shape: .profile, width: 30, length: 20, height: 3, profile: contour),
            FreeElement(shape: .cylinder, width: 8, height: 6, z: 2.95, holes: [FreeHole(diameter: 3, threadPitch: 0.5)]),
        ])
        let json = FreePartCodec.json(part)
        XCTAssertTrue(json.contains("contour_scanne"))
        let back = try FreePartCodec.part(fromJSON: "```json\n\(json)\n```", original: part)
        XCTAssertEqual(back.elements.count, 2)
        XCTAssertEqual(back.elements[0].profile, contour)
        XCTAssertEqual(back.elements[1].holes.first?.threadPitch, 0.5)
        XCTAssertNoThrow(try back.build())
    }

    func testRefusalFromTheAI() {
        XCTAssertThrowsError(try FreePartCodec.part(fromJSON: #"{"refus": "Pièce de freinage : Forge ne la fait pas."}"#, original: nil))
    }

    func testPromptCarriesCurrentPartAndStartingPiece() {
        let prompt = FreeAssistant.prompt(request: "ajoute une poignée", part: FreePart.nut(),
                                          start: StartingPiece(name: "Support scanné", size: Vec3(42, 30, 12)))
        XCTAssertTrue(prompt.contains("42 × 30 × 12"))
        XCTAssertTrue(prompt.contains("hexagone"))
        XCTAssertTrue(prompt.contains("Modification demandée : ajoute une poignée"))
    }
}
