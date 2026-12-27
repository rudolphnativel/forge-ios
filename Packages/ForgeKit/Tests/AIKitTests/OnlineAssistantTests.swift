import XCTest
@testable import AIKit
@testable import GeometryKit

/// IA en ligne : lecture des réponses de DeepSeek en fiches que GeometryKit construit.
final class OnlineAssistantTests: XCTestCase {
    func testEntretoiseEntoureeDeTexte() throws {
        let r = """
        Voici la fiche :
        ```json
        {"type":"entretoise","largeur":12,"longueur":0,"diametreInterieur":"6,2","epaisseur":15,"levre":0,"resume":"Entretoise 12 x 6,2 x 15","compris":true}
        ```
        """
        let s = try OnlineAssistant.spec(fromJSON: r)
        XCTAssertEqual(s.kind, .spacer)
        XCTAssertEqual(s.width, 12)
        XCTAssertEqual(s.innerDiameter, 6.2, accuracy: 0.001)
        XCTAssertEqual(s.thickness, 15)
        XCTAssertNoThrow(try s.build())
    }

    func testPieceInconnueRefusee() {
        XCTAssertThrowsError(try OnlineAssistant.spec(fromJSON: #"{"type":"engrenage","largeur":30,"compris":false}"#))
        XCTAssertThrowsError(try OnlineAssistant.spec(fromJSON: "pas de JSON"))
    }

    func testCotesAberrantesRameneesDansLesLimites() throws {
        let s = try OnlineAssistant.spec(fromJSON: #"{"type":"rondelle","largeur":20,"diametreInterieur":40,"epaisseur":-3}"#)
        XCTAssertLessThan(s.innerDiameter, s.width)
        XCTAssertGreaterThanOrEqual(s.thickness, 0.4)
        XCTAssertNoThrow(try s.build())
    }

    func testReglageClipse() throws {
        let f = try OnlineAssistant.fit(fromJSON: #"{"jeu":0.1,"profondeur":3,"levre":0,"clipser":true,"epaisseurTole":1.5,"resume":"Clipsé, affleurant"}"#,
                                        base: PlugSettings())
        XCTAssertTrue(f.settings.snapFit)
        XCTAssertEqual(f.settings.clearance, 0.1)
        XCTAssertEqual(f.settings.lipWidth, 0)
        XCTAssertGreaterThanOrEqual(f.settings.depth, 5.5)
        XCTAssertGreaterThan(f.settings.wallThickness, 0)
    }
}
