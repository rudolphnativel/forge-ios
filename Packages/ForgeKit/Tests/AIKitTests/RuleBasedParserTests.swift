import XCTest
@testable import AIKit
@testable import GeometryKit

final class RuleBasedParserTests: XCTestCase {
    func testRoundPlugWithDiameterAndDepth() throws {
        let s = try XCTUnwrap(RuleBasedParser.spec(for: "Un bouchon pour un trou de diamètre 18,5 mm, profondeur 6 mm"))
        XCTAssertEqual(s.kind, .roundPlug)
        XCTAssertEqual(s.width, 18.5)
        XCTAssertEqual(s.thickness, 6)
        XCTAssertTrue(try s.build().isWatertight)
    }

    func testRectangularFlushPlugInCentimeters() throws {
        let s = try XCTUnwrap(RuleBasedParser.spec(for: "cache rectangulaire 4 cm x 2 cm affleurant"))
        XCTAssertEqual(s.kind, .rectangularPlug)
        XCTAssertEqual(s.width, 40)
        XCTAssertEqual(s.height, 20)
        XCTAssertEqual(s.plug.lipWidth, 0)
    }

    func testSpacer() throws {
        let s = try XCTUnwrap(RuleBasedParser.spec(for: "entretoise extérieur 12 intérieur 6,2 hauteur 15"))
        XCTAssertEqual(s.kind, .spacer)
        XCTAssertEqual(s.width, 12)
        XCTAssertEqual(s.innerDiameter, 6.2)
        XCTAssertEqual(s.thickness, 15)
        XCTAssertTrue(try s.build().isWatertight)
    }

    func testNothingToBuild() {
        XCTAssertNil(RuleBasedParser.spec(for: "fais-moi un truc"))
    }

    func testSnapFitInstruction() throws {
        let f = RuleBasedParser.fit(for: "à clipser sur une tôle de 1,5 mm", base: PlugSettings())
        XCTAssertTrue(f.settings.snapFit)
        XCTAssertEqual(f.settings.panelThickness, 1.5)
        XCTAssertGreaterThan(f.settings.wallThickness, 0)
        let plug = try PlugBuilder.build(hole: .circle(diameter: 22), settings: f.settings)
        XCTAssertTrue(plug.isWatertight)
    }

    func testFitInstruction() {
        let f = RuleBasedParser.fit(for: "bien serré, étanche, à ras, profondeur 5 mm", base: PlugSettings())
        XCTAssertEqual(f.settings.clearance, 0.1)
        XCTAssertEqual(f.settings.lipWidth, 0)
        XCTAssertEqual(f.settings.depth, 5)
    }
}
