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

    // MARK: v0.012 : creuser, évider, visser, demander

    func testBottleCapForWater() throws {
        let cap = try XCTUnwrap(FreeRules.create("un bouchon pour bouteille d'eau"))
        XCTAssertTrue(cap.elements.contains { $0.isCut && $0.pitch == 2.7 })
        XCTAssertNoThrow(try cap.build())
        let juice = try XCTUnwrap(FreeRules.create("bouchon pour goulot de jus 38 mm"))
        XCTAssertEqual(juice.elements.first { $0.isCut }?.pitch, 3.2)
    }

    func testHollowBoxFromAPhrase() throws {
        let box = try XCTUnwrap(FreeRules.create("boîte 40 × 40 × 20 évidée, paroi 2 mm"))
        XCTAssertEqual(box.elements[0].wall, 2)
        XCTAssertEqual(box.elements[0].height, 20)
        XCTAssertNoThrow(try box.build())
    }

    func testHollowThenThickerWall() throws {
        let plate = FreePart(elements: [FreeElement(shape: .box, width: 50, length: 40, height: 20)])
        let hollow = try XCTUnwrap(FreeRules.modify(plate, with: "évide-la, paroi de 3 mm"))
        XCTAssertEqual(hollow.elements[0].wall, 3)
        XCTAssertEqual(hollow.elements.count, 1, "évider n'ajoute pas de forme")
        let thicker = try XCTUnwrap(FreeRules.modify(hollow, with: "paroi de 4"))
        XCTAssertEqual(thicker.elements[0].wall, 4)
    }

    func testPocketAndMagnetAndNutSeat() throws {
        let block = FreePart(elements: [FreeElement(shape: .box, width: 50, length: 50, height: 12)])
        let pocket = try XCTUnwrap(FreeRules.modify(block, with: "creuse une poche ronde de 20 mm profonde de 5"))
        let cut = try XCTUnwrap(pocket.elements.last)
        XCTAssertTrue(cut.isCut)
        XCTAssertEqual(cut.width, 20)
        XCTAssertEqual(cut.z, 7, accuracy: 0.001)
        XCTAssertNoThrow(try pocket.build())

        let magnet = try XCTUnwrap(FreeRules.modify(block, with: "ajoute un logement pour un aimant de 10 × 3"))
        XCTAssertEqual(magnet.elements.last?.width ?? 0, 10.2, accuracy: 0.001)
        XCTAssertTrue(magnet.elements[0].holes.isEmpty, "un logement n'est pas un trou")

        let nut = try XCTUnwrap(FreeRules.modify(block, with: "logement d'écrou M5"))
        XCTAssertEqual(nut.elements.last?.shape, .hexagon)
        XCTAssertEqual(nut.elements.last?.width ?? 0, 8.3, accuracy: 0.001)
        XCTAssertTrue(nut.elements[0].holes.isEmpty)
        XCTAssertNoThrow(try nut.build())
    }

    func testAsksForTheScrewSizeInsteadOfGuessing() {
        XCTAssertEqual(FreeAssistant.question(for: "un bouchon de 30 mm avec un pas de vis au milieu")?.choices.first?.answer, "M3")
        XCTAssertNil(FreeAssistant.question(for: "Bouchon de 30 mm, 8 mm d'épaisseur, avec un pas de vis M8 au milieu"))
        XCTAssertNotNil(FreeAssistant.question(for: "une plaque de 60 × 40 avec un trou au milieu"))
        XCTAssertNil(FreeAssistant.question(for: "plaque 80 × 50 × 4 mm avec quatre trous de 4 mm"))
        XCTAssertNil(FreeAssistant.question(for: "un bouchon pour bouteille d'eau"))
    }

    func testSaysWhatItUnderstood() throws {
        let cap = try XCTUnwrap(FreeRules.create("Bouchon de 30 mm, 8 mm d'épaisseur, avec un pas de vis M8 au milieu"))
        let text = FreeAssistant.understanding(of: cap)
        XCTAssertTrue(text.hasPrefix("J'ai compris : cylindre"))
        XCTAssertTrue(text.contains("M8"))
    }

    func testCutsTravelThroughJSON() throws {
        let cap = FreePart.bottleCap()
        let back = try FreePartCodec.part(fromJSON: FreePartCodec.json(cap), original: nil)
        XCTAssertEqual(back.elements[1].isCut, true)
        XCTAssertEqual(back.elements[1].pitch, 2.7, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(back.elements[1].threadDepth), 1.15, accuracy: 0.01)
        let box = FreePart.hollowBox()
        XCTAssertEqual(try FreePartCodec.part(fromJSON: FreePartCodec.json(box), original: nil).elements[0].wall, 2)
    }

    func testLockedFitStaysWhenTheRestChanges() throws {
        let cap = FreePart.bottleCap()
        let wider = try XCTUnwrap(FreeRules.modify(cap, with: "plus large de 6 mm"))
        XCTAssertEqual(wider.elements[0].width, cap.elements[0].width + 6, accuracy: 1e-9)
        XCTAssertEqual(wider.elements[1].width, cap.elements[1].width, "le filet du goulot ne bouge pas")
        let free = try XCTUnwrap(FreeRules.modify(cap, with: "déverrouille le creux"))
        XCTAssertFalse(free.elements[1].isLocked)
    }

    func testFinishesByPhrase() throws {
        let box = FreePart(elements: [FreeElement(shape: .box, width: 60, length: 40, height: 10)])
        let round = try XCTUnwrap(FreeRules.modify(box, with: "arrondis les arêtes de 2 mm"))
        XCTAssertEqual(round.elements[0].fillet, 2)
        XCTAssertEqual(round.elements[0].cornerRadius, 0)

        let text = try XCTUnwrap(FreeRules.modify(box, with: "écris EAU dessus"))
        XCTAssertGreaterThan(text.elements.count, 5)
        XCTAssertTrue(text.elements.dropFirst().allSatisfy { !$0.isCut && $0.z > 9.9 })
        let engraved = try XCTUnwrap(FreeRules.modify(box, with: "grave « 12V » dessus"))
        XCTAssertTrue(engraved.elements.dropFirst().allSatisfy(\.isCut))
        XCTAssertEqual(FreeRules.writtenText(in: "écris EAU dessus"), "EAU")

        let holes = try XCTUnwrap(FreeRules.modify(box, with: "perce 6 trous de 4 en cercle de 30"))
        XCTAssertEqual(holes.elements[0].holes.count, 6)
        for h in holes.elements[0].holes { XCTAssertEqual(hypot(h.x, h.y), 15, accuracy: 1e-9) }
    }

    func testRepeatMirrorAndReadyPieces() throws {
        let part = FreePart(elements: [
            FreeElement(shape: .box, width: 80, length: 40, height: 4),
            FreeElement(shape: .cylinder, width: 6, height: 10, x: -30, z: 3.95),
        ])
        let row = try XCTUnwrap(FreeRules.modify(part, with: "répète le cylindre 4 fois tous les 15 mm"))
        XCTAssertEqual(row.elements.filter { $0.shape == .cylinder }.map(\.x), [-30, -15, 0, 15])
        let twin = try XCTUnwrap(FreeRules.modify(part, with: "pareil de l'autre côté pour le cylindre"))
        XCTAssertEqual(twin.elements.last?.x, 30)
        let hinge = try XCTUnwrap(FreeRules.modify(part, with: "ajoute une charnière"))
        XCTAssertEqual(hinge.elements.count, 2 + FreePart.hingeLeaf().count)
        XCTAssertGreaterThan(hinge.elements[2].z, 3.9)
    }
}
