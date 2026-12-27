import XCTest
@testable import GeometryKit

final class StandardsTests: XCTestCase {
    func testSodaNeckIsRecognised() {
        XCTAssertEqual(BottleNeck.match(threadDiameter: 27.3)?.pitch, 2.7)
        XCTAssertEqual(BottleNeck.match(threadDiameter: 27.5, pitch: 3.1)?.name.hasPrefix("PCO 1810"), true)
        XCTAssertNil(BottleNeck.match(threadDiameter: 50))
    }

    func testSmallScrewIsNotPrinted() {
        let advice = StoreBoughtAdvice.advice(forScrewDiameter: 4.05)
        XCTAssertNotNil(advice)
        XCTAssertTrue(advice!.contains("M4"))
        XCTAssertNil(StoreBoughtAdvice.advice(forScrewDiameter: 7.2))
    }

    func testStandardWasherIsRecognised() {
        XCTAssertNotNil(StoreBoughtAdvice.advice(forWasherInner: 4.3, outer: 9))
        XCTAssertNil(StoreBoughtAdvice.advice(forWasherInner: 4.3, outer: 14))
    }
}

final class AddOnsTests: XCTestCase {
    func testHelicalRibIsClosed() {
        let rib = AddOns.helicalRib(radius: 14, depth: 1.1, width: 1.2, pitch: 2.7, turns: 2.5, startZ: 2)
        XCTAssertTrue(rib.isWatertight)
        XCTAssertGreaterThan(rib.signedVolume, 0)
    }

    func testScrewCapIsPrintable() {
        let neck = BottleNeck.all[0]
        let cap = AddOns.screwCap(for: neck)
        let report = MeshQuality.check(cap)
        XCTAssertTrue(report.verdict.isPrintable, "\(report.verdict)")
        // Le bouchon entoure le goulot avec du jeu.
        XCTAssertGreaterThan(cap.size.x, neck.threadDiameter + 2)
        XCTAssertLessThan(cap.size.x, neck.threadDiameter + 10)
    }

    func testBagClipFitsTheBag() {
        let clip = AddOns.bagClip(bagWidth: 150)
        XCTAssertTrue(MeshQuality.check(clip).verdict.isPrintable)
        XCTAssertGreaterThan(clip.size.x, 150)
        XCTAssertLessThan(clip.size.x, 180)
    }
}

final class FairingTests: XCTestCase {
    func testJointNeedsFreeLength() {
        let straight = LimbSegment(length: 80, diameter: 20, jointAngle: 0)
        let bent = LimbSegment(length: 80, diameter: 20, jointAngle: 120)
        XCTAssertEqual(Fairing.freeLength(for: straight), Fairing.margin, accuracy: 1e-9)
        XCTAssertGreaterThan(Fairing.freeLength(for: bent), Fairing.freeLength(for: straight))
    }

    func testScalesOverlapAndStopBeforeJoint() {
        let s = LimbSegment(length: 90, diameter: 24, jointAngle: 90)
        let scales = Fairing.scales(for: s, count: 3)
        XCTAssertEqual(scales.count, 3)
        for scale in scales { XCTAssertTrue(scale.isWatertight) }
        let ends = scales.compactMap { $0.bounds?.max.z }
        XCTAssertLessThanOrEqual(ends.max()!, s.length - Fairing.freeLength(for: s) + 1e-9)
        // Chaque écaille recouvre le début de la suivante.
        XCTAssertGreaterThan(scales[0].bounds!.max.z, scales[1].bounds!.min.z)
        // Elles ne touchent pas le segment : marge de 3 mm.
        XCTAssertGreaterThanOrEqual(scales[0].size.x / 2, 12 + Fairing.margin)
    }

    func testTooShortSegmentGivesNoScale() {
        XCTAssertTrue(Fairing.scales(for: LimbSegment(length: 8, diameter: 20, jointAngle: 90)).isEmpty)
    }
}
