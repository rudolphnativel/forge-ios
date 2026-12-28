import XCTest
@testable import GeometryKit

final class MeshQualityTests: XCTestCase {
    private func cube(_ size: Double = 10) -> Mesh {
        extrude(.roundedRectangle(width: size, height: size, cornerRadius: 0.5), from: 0, to: size)
    }

    func testCleanModelIsReady() {
        let report = MeshQuality.check(cube())
        XCTAssertEqual(report.verdict, .ready)
        XCTAssertTrue(report.mesh.isWatertight)
    }

    func testEmptyModelIsNotPrintable() {
        XCTAssertFalse(MeshQuality.check(Mesh()).verdict.isPrintable)
    }

    func testFloatingDebrisIsRemoved() {
        var m = cube(20)
        // Un débris : un triangle isolé loin de la pièce.
        let o = m.vertices.count
        m.vertices += [Vec3(50, 50, 50), Vec3(51, 50, 50), Vec3(50, 51, 50)]
        m.triangles.append(Triangle(o, o + 1, o + 2))
        let report = MeshQuality.check(m)
        guard case .repaired(let notes) = report.verdict else { return XCTFail("attendu : réparé, obtenu \(report.verdict)") }
        XCTAssertTrue(notes.contains { $0.contains("flottant") })
        XCTAssertTrue(report.mesh.isWatertight)
        XCTAssertLessThan(report.mesh.size.x, 25)
    }

    /// F-56 : une petite forme fermée posée à côté d'une grosse pièce n'est pas un débris.
    func testSmallClosedAdditionIsKept() throws {
        let holes = [(-15.0, -15.0), (15, -15), (-15, 15), (15, 15)].map { FreeHole(diameter: 5, x: $0.0, y: $0.1) }
        let big = try FreePart(elements: [FreeElement(shape: .cylinder, width: 60, height: 40, holes: holes)]).build()
        // Petit cube de 3 mm fait à la main : 12 triangles, fermé.
        let v = [Vec3(0, 0, 0), Vec3(3, 0, 0), Vec3(3, 3, 0), Vec3(0, 3, 0), Vec3(0, 0, 3), Vec3(3, 0, 3), Vec3(3, 3, 3), Vec3(0, 3, 3)]
            .map { $0 + Vec3(60, 0, 0) }
        let f: [(Int, Int, Int)] = [(0, 2, 1), (0, 3, 2), (4, 5, 6), (4, 6, 7), (0, 1, 5), (0, 5, 4),
                                     (1, 2, 6), (1, 6, 5), (2, 3, 7), (2, 7, 6), (3, 0, 4), (3, 4, 7)]
        var small = Mesh(vertices: v, triangles: f.map { Triangle($0.0, $0.1, $0.2) })
        XCTAssertTrue(small.isWatertight)
        XCTAssertLessThan(Double(small.triangles.count), Double(big.triangles.count) * MeshQuality.debrisShare)
        small.append(big)
        let report = MeshQuality.check(small)
        XCTAssertTrue(report.verdict.isPrintable, "\(report.verdict)")
        XCTAssertGreaterThan(report.mesh.bounds?.max.x ?? 0, 60, "la petite forme doit rester dans le fichier")
    }

    func testSmallHoleIsPatched() {
        var m = cube(10)
        // On retire un triangle : la surface s'ouvre, le contrôle doit la refermer.
        m.triangles.removeLast()
        XCTAssertFalse(m.isWatertight)
        let report = MeshQuality.check(m)
        guard case .repaired = report.verdict else { return XCTFail("attendu : réparé, obtenu \(report.verdict)") }
        XCTAssertTrue(report.mesh.isWatertight)
    }

    func testInsideOutModelIsFlipped() {
        let m = cube()
        let inverted = Mesh(vertices: m.vertices, triangles: m.triangles.map(\.flipped))
        let report = MeshQuality.check(inverted)
        XCTAssertTrue(report.verdict.isPrintable)
        XCTAssertGreaterThan(report.mesh.signedVolume, 0)
    }

    func testScalySurfaceIsNotPrintable() {
        // Des « écailles » : des triangles éparpillés qui ne forment aucune surface fermée.
        var m = Mesh()
        for i in 0..<40 {
            let x = Double(i % 8) * 3, y = Double(i / 8) * 3
            let o = m.vertices.count
            m.vertices += [Vec3(x, y, 0), Vec3(x + 2, y, 0.5), Vec3(x, y + 2, 1)]
            m.triangles.append(Triangle(o, o + 1, o + 2))
        }
        XCTAssertFalse(MeshQuality.check(m).verdict.isPrintable)
    }

    func testPlugPassesQualityCheck() throws {
        let plug = try ParametricParts.roundPlug(holeDiameter: 20, settings: PlugSettings())
        XCTAssertTrue(MeshQuality.check(PlugBuilder.printable(plug)).verdict.isPrintable)
    }
}

final class FitAdjusterTests: XCTestCase {
    func testTooTightWidensByOneStep() {
        let s = PlugSettings()
        let a = FitAdjuster.adjust(s, feedback: .tooTight)
        XCTAssertEqual(a.settings.clearance, s.clearance + 0.1, accuracy: 1e-9)
        XCTAssertFalse(a.needsMeasurement)
    }

    func testTooLooseTightensByOneStep() {
        var s = PlugSettings(); s.clearance = 0.3
        XCTAssertEqual(FitAdjuster.adjust(s, feedback: .tooLoose).settings.clearance, 0.2, accuracy: 1e-9)
    }

    func testReversalUsesHalfStep() {
        var s = PlugSettings(); s.clearance = 0.3
        let a = FitAdjuster.adjust(s, feedback: .tooLoose, history: [.tooTight])
        XCTAssertEqual(a.settings.clearance, 0.25, accuracy: 1e-9)
    }

    func testClearanceStaysWithinBounds() {
        var s = PlugSettings(); s.clearance = 0.6
        let a = FitAdjuster.adjust(s, feedback: .tooTight)
        XCTAssertTrue(a.needsMeasurement)
        XCTAssertEqual(a.settings.clearance, 0.6, accuracy: 1e-9)
        s.clearance = 0
        XCTAssertTrue(FitAdjuster.adjust(s, feedback: .tooLoose).needsMeasurement)
    }

    func testThreeRetouchesAskForMeasurement() {
        let a = FitAdjuster.adjust(PlugSettings(), feedback: .tooTight, history: [.tooTight, .tooTight, .tooLoose])
        XCTAssertTrue(a.needsMeasurement)
    }

    func testPerfectResetsRetouchCount() {
        let a = FitAdjuster.adjust(PlugSettings(), feedback: .tooTight, history: [.tooTight, .tooTight, .tooTight, .perfect])
        XCTAssertFalse(a.needsMeasurement)
    }

    func testClipLooseRaisesBeadUntilMax() {
        var s = PlugSettings(); s.snapFit = true; s.beadHeight = 0.4
        XCTAssertEqual(FitAdjuster.adjust(s, feedback: .clipLoose).settings.beadHeight, 0.5, accuracy: 1e-9)
        s.beadHeight = 0.8
        XCTAssertTrue(FitAdjuster.adjust(s, feedback: .clipLoose).needsMeasurement)
    }

    func testClipLooseAddsSnapFit() {
        let a = FitAdjuster.adjust(PlugSettings(), feedback: .clipLoose)
        XCTAssertTrue(a.settings.snapFit)
        XCTAssertGreaterThan(a.settings.wallThickness, 0)
    }

    func testBrokenBetweenLayersGivesAdviceOnly() {
        let s = PlugSettings()
        let a = FitAdjuster.adjust(s, feedback: .brokeLayers)
        XCTAssertEqual(a.settings, s)
        XCTAssertNotNil(a.printAdvice)
    }

    func testBrokenElsewhereThickensWall() {
        var s = PlugSettings(); s.wallThickness = 1.2
        XCTAssertEqual(FitAdjuster.adjust(s, feedback: .brokeElsewhere).settings.wallThickness, 1.6, accuracy: 1e-9)
    }

    func testAdjustedPlugStillBuilds() throws {
        var s = PlugSettings()
        for _ in 0..<3 { s = FitAdjuster.adjust(s, feedback: .tooTight).settings }
        XCTAssertNoThrow(try ParametricParts.roundPlug(holeDiameter: 18, settings: s))
    }

    func testLearnedCorrectionIsMean() {
        XCTAssertEqual(FitAdjuster.learnedCorrection([0.1, 0.2]), 0.15, accuracy: 1e-9)
        XCTAssertEqual(FitAdjuster.learnedCorrection([]), 0)
    }

    func testFormatIsFrench() {
        XCTAssertEqual(FitAdjuster.format(0.25), "0,25 mm")
        XCTAssertEqual(FitAdjuster.format(0.3), "0,3 mm")
    }
}

final class TestPlateTests: XCTestCase {
    func testPlateIsPrintableAndHasFourPegs() {
        let plate = TestPlate.build()
        let report = MeshQuality.check(plate)
        XCTAssertTrue(report.verdict.isPrintable, "\(report.verdict)")
        // 4 bagues + 10 plots + 4 pions = 18 corps, aucun retiré comme débris ? Les plots sont petits :
        // ils doivent rester (ils portent l'information du jeu).
        XCTAssertEqual(MeshQuality.components(of: report.mesh).count, 18)
    }

    func testPegsMatchClearances() {
        XCTAssertEqual(TestPlate.clearances, [0.1, 0.2, 0.3, 0.4])
        XCTAssertLessThan(TestPlate.spacing * 4, 256, "la plaque tient sur un plateau de 256 mm")
    }
}
