import XCTest
@testable import GeometryKit

final class RecipeTests: XCTestCase {
    func testCodeRoundTrip() {
        let code = Recipe.code(version: 2, clearance: 0.25)
        XCTAssertEqual(code, "V2 J25")
        let back = Recipe.parse(code)
        XCTAssertEqual(back?.version, 2)
        XCTAssertEqual(back?.clearance ?? 0, 0.25, accuracy: 1e-9)
        XCTAssertNil(Recipe.parse("bonjour"))
    }

    func testEmbossedCodeIsSmallAndClosed() {
        let m = Recipe.emboss("V2 J25")
        XCTAssertFalse(m.isEmpty)
        XCTAssertTrue(m.isWatertight)
        XCTAssertLessThan(m.size.x, 25)
        XCTAssertEqual(m.size.z, 0.45, accuracy: 1e-6)
    }

    func testEveryCodeCharacterHasAGlyph() {
        for ch in "V0123456789 J" { XCTAssertNotNil(Recipe.font[ch], "\(ch)") }
    }
}
