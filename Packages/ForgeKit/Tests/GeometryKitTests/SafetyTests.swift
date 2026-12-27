import XCTest
@testable import GeometryKit

final class SafetyRulesTests: XCTestCase {
    func testBrakePartIsRefused() {
        XCTAssertEqual(SafetyRules.blockedTerm(in: "Fais-moi un support d'étrier de frein"), "frein")
    }

    func testAccentsAndPluralsAreCaught() {
        XCTAssertNotNil(SafetyRules.blockedTerm(in: "boucle de ceintures arrière"))
        XCTAssertNotNil(SafetyRules.blockedTerm(in: "clip de SIEGE ENFANT"))
    }

    func testOrdinaryPartIsAllowed() {
        XCTAssertNil(SafetyRules.blockedTerm(in: "cache de tableau de bord, 40 mm"))
        XCTAssertNil(SafetyRules.blockedTerm(in: "bouchon de bouteille"))
    }

    func testWordBoundary() {
        // « cricket » ne doit pas être pris pour « cric ».
        XCTAssertNil(SafetyRules.blockedTerm(in: "support de batte de cricket"))
    }
}

final class PartVariantTests: XCTestCase {
    func testProvisionalPrintsFaster() {
        let base = PrintSheet.plug(use: .home, snapFit: false)
        let quick = PartVariant.provisional.adapt(base)
        XCTAssertLessThan(quick.infillPercent, base.infillPercent)
        XCTAssertTrue(quick.text.contains("provisoire"))
    }

    func testFuseIsThinnerAndStillBuilds() throws {
        var s = PlugSettings(); s.wallThickness = 1.6
        let fuse = PartVariant.fuse.adapt(s)
        XCTAssertEqual(fuse.wallThickness, 0.8, accuracy: 1e-9)
        XCTAssertNoThrow(try ParametricParts.roundPlug(holeDiameter: 24, settings: fuse))
    }
}

final class ReliefTests: XCTestCase {
    func testReliefMovesOnlyNearTheSpot() {
        let c = Contour.circle(diameter: 20, segments: 180)
        let spot = Vec2(10, 0)
        let r = c.relieved(near: spot, radius: 4, amount: 0.1)
        XCTAssertEqual(r.count, c.count)
        // Au point qui frotte, le trou s'élargit de 0,1 mm.
        let i = c.counterClockwise.points.indices.min { c.counterClockwise.points[$0].distance(to: spot) < c.counterClockwise.points[$1].distance(to: spot) }!
        XCTAssertEqual(r.points[i].length - c.counterClockwise.points[i].length, 0.1, accuracy: 0.005)
        // À l'opposé, rien ne bouge.
        let j = c.counterClockwise.points.indices.min { c.counterClockwise.points[$0].distance(to: Vec2(-10, 0)) < c.counterClockwise.points[$1].distance(to: Vec2(-10, 0)) }!
        XCTAssertEqual(r.points[j], c.counterClockwise.points[j])
        XCTAssertGreaterThan(r.area, c.area)
    }

    func testRelievedHoleStillBuildsAPlug() {
        let c = Contour.circle(diameter: 20, segments: PlugBuilder.resolution).relieved(near: Vec2(10, 0), radius: 5, amount: 0.2)
        XCTAssertNoThrow(try PlugBuilder.build(hole: c, settings: PlugSettings(), smoothing: 0))
    }
}
