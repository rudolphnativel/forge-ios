import XCTest
@testable import GeometryKit

final class ScanConfidenceTests: XCTestCase {
    func testManualEntryIsGoodToFit() {
        XCTAssertEqual(ScanAssessment.confidence(size: 8, planarityError: nil, measured: false), .goodToFit)
    }

    func testMeasuredScanIsGoodToFit() {
        XCTAssertEqual(ScanAssessment.confidence(size: 40, planarityError: 0.8, measured: true), .goodToFit)
    }

    func testScannedHoleIsOnlyGoodToPlace() {
        XCTAssertEqual(ScanAssessment.confidence(size: 40, planarityError: 0.8, measured: false), .goodToPlace)
    }

    func testSmallScannedHoleIsFormOnlyAndAsksForMeasurement() {
        XCTAssertEqual(ScanAssessment.confidence(size: 12, planarityError: 0.5, measured: false), .formOnly)
        XCTAssertTrue(ScanAssessment.needsMeasurementPlan(size: 12, planarityError: 0.5))
        XCTAssertFalse(ScanAssessment.needsMeasurementPlan(size: 30, planarityError: 0.5))
    }

    func testIrregularEdgeIsFormOnly() {
        XCTAssertEqual(ScanAssessment.confidence(size: 50, planarityError: 3, measured: false), .formOnly)
    }

    func testOrdering() {
        XCTAssertLessThan(ScanConfidence.formOnly, ScanConfidence.goodToFit)
    }
}

final class MaterialAdviceTests: XCTestCase {
    func testCarInTheSunNeverPLAOrPETG() {
        XCTAssertEqual(PartUse.carSun.recommendedMaterial, "ASA")
        XCTAssertTrue(PartUse.carSun.discouraged.contains("PLA"))
        XCTAssertTrue(PartUse.carSun.discouraged.contains("PETG"))
    }

    func testPrintSheetForSnapFitPlug() {
        let sheet = PrintSheet.plug(use: .carSun, snapFit: true)
        XCTAssertEqual(sheet.material, "ASA")
        XCTAssertGreaterThanOrEqual(sheet.infillPercent, 40)
        XCTAssertTrue(sheet.text.contains("Compensation des trous à 0"))
        XCTAssertTrue(sheet.text.contains("brim"))
    }

    func testHomePlugUsesPLA() {
        XCTAssertEqual(PrintSheet.plug(use: .home, snapFit: false).material, "PLA")
    }
}
