import XCTest
@testable import AIKit

final class ScanEditRulesTests: XCTestCase {
    func testReadsScanEdits() {
        XCTAssertEqual(ScanEditRules.read("coupe à 15 mm du bas"), .cut(height: 15, fromTop: false, keepBelow: true))
        XCTAssertEqual(ScanEditRules.read("coupe 5 mm du haut"), .cut(height: 5, fromTop: true, keepBelow: true))
        XCTAssertEqual(ScanEditRules.read("coupe en deux et garde le haut"), .cutMiddle(keepBelow: false))
        XCTAssertEqual(ScanEditRules.read("épaissis de 1 mm"), .thicken(1))
        XCTAssertEqual(ScanEditRules.read("amincis-la"), .thicken(-0.5))
        XCTAssertEqual(ScanEditRules.read("fais-lui un logement dans un bloc, jeu 0,3"), .cradle(clearance: 0.3))
        XCTAssertEqual(ScanEditRules.read("perce ici en 6"), .drill(diameter: 6, depth: nil))
        XCTAssertEqual(ScanEditRules.read("perce un trou de 4, profondeur 8"), .drill(diameter: 4, depth: 8))
        XCTAssertNil(ScanEditRules.read("un cylindre de 10"))
        XCTAssertTrue(ScanEditRules.describe(.thicken(1)).contains("1 mm"))
    }
}
