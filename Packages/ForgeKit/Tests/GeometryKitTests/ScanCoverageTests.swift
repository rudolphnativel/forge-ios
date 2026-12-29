import XCTest
@testable import GeometryKit

final class ScanCoverageTests: XCTestCase {
    let center = Vec3(0, 0, 0)

    func testCellAtTableHeight() {
        XCTAssertEqual(ScanCoverage.cell(camera: Vec3(400, 1, 50), center: center), .side(band: 0, sector: 0))
        XCTAssertEqual(ScanCoverage.cell(camera: Vec3(-400, 1, 50), center: center), .side(band: 0, sector: 5))
    }

    func testCellFromAboveIsTop() {
        XCTAssertEqual(ScanCoverage.cell(camera: Vec3(20, 0, 400), center: center), .top)
    }

    func testCellUnderTableIsIgnored() {
        XCTAssertNil(ScanCoverage.cell(camera: Vec3(300, 0, -10), center: center))
    }

    func testRecordCountsNewCellsOnce() {
        var c = ScanCoverage(center: center)
        XCTAssertTrue(c.record(camera: Vec3(400, 1, 50)))
        XCTAssertFalse(c.record(camera: Vec3(400, 5, 60)))
        XCTAssertEqual(c.fraction, 1.0 / 37, accuracy: 1e-9)
    }

    func testOneLowTourAsksToGoHigherThenAbove() {
        var c = ScanCoverage(center: center)
        for s in 0..<12 {
            let az = (Double(s) + 0.5) * 2 * .pi / 12
            c.record(camera: Vec3(cos(az) * 400, sin(az) * 400, 60))
        }
        XCTAssertEqual(c.fraction(band: 0), 1)
        XCTAssertEqual(c.nextHint, "Monte un peu et refais le tour")
        for s in 0..<12 {
            let az = (Double(s) + 0.5) * 2 * .pi / 12
            c.record(camera: Vec3(cos(az) * 300, sin(az) * 300, 300))
        }
        XCTAssertFalse(c.hasTopView)
        XCTAssertFalse(c.isEnough)
        XCTAssertEqual(c.nextHint, "Passe au-dessus pour voir l'intérieur")
        c.record(camera: Vec3(10, 10, 400))
        XCTAssertTrue(c.hasTopView)
        XCTAssertTrue(c.isEnough)
    }

    func testDomePointsSitOnTheSphere() {
        let pts = ScanCoverage.domePoints(center: Vec3(10, 20, 0), radius: 150)
        XCTAssertEqual(pts.count, 37)
        for p in pts {
            XCTAssertEqual(p.position.distance(to: Vec3(10, 20, 0)), 150, accuracy: 1e-6)
            XCTAssertEqual(ScanCoverage.cell(camera: p.position, center: Vec3(10, 20, 0)), p.cell)
        }
    }
}
