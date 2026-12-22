import XCTest
@testable import GeometryKit

final class DollTests: XCTestCase {
    /// Personnage en pose en T, d'un seul tenant (surface implicite), 1 700 mm.
    func stickFigureForPlate() -> PaintedMesh { stickFigure() }

    private func stickFigure() -> PaintedMesh {
        func capsule(_ p: Vec3, _ a: Vec3, _ b: Vec3, _ r: Double) -> Double { Skeleton.distance(p, a, b) - r }
        let n = 90, side = n + 1
        let step = 1800.0 / Double(n)
        let origin = Vec3(-900, -900, -40)
        var values = [Float](repeating: 0, count: side * side * side)
        for k in 0..<side { for j in 0..<side { for i in 0..<side {
            let p = origin + Vec3(Double(i), Double(j), Double(k)) * step
            let d = [
                capsule(p, Vec3(0, 0, 950), Vec3(0, 0, 1350), 150),          // tronc
                capsule(p, Vec3(0, 0, 1380), Vec3(0, 0, 1460), 60),          // cou
                (p - Vec3(0, 0, 1560)).length - 120,                          // tête
                capsule(p, Vec3(-120, 0, 1330), Vec3(-780, 0, 1330), 55),    // bras
                capsule(p, Vec3(120, 0, 1330), Vec3(780, 0, 1330), 55),
                capsule(p, Vec3(-110, 0, 900), Vec3(-110, 0, 70), 70),       // jambes
                capsule(p, Vec3(110, 0, 900), Vec3(110, 0, 70), 70),
            ].min()!
            values[(k * side + j) * side + i] = Float(-d)
        } } }
        let mesh = IsoSurface.extract(values: values, cells: n, origin: origin, step: step, threshold: 0)
        let colors = mesh.triangles.map { t -> RGB in mesh.vertices[t.a].z > 1450 ? RGB(0.4, 0.25, 0.1) : RGB(0.9, 0.75, 0.6) }
        return PaintedMesh(mesh: mesh, triangleColors: colors)
    }

    func testDollPiecesAreClosedWithPins() throws {
        let body = stickFigure()
        XCTAssertTrue(body.mesh.isWatertight)
        var settings = DollSettings()
        settings.height = 200
        let pieces = try DollBuilder.build(from: body, settings: settings)
        let names = Set(pieces.map(\.name))
        for expected in ["tête", "torse", "bras gauche", "avant-bras droit", "cuisse gauche", "jambe droite"] {
            XCTAssertTrue(names.contains(expected), "manque \(expected) dans \(names.sorted())")
        }
        XCTAssertEqual(pieces.filter { $0.name.hasPrefix("cheville") }.count, 9)
        for p in pieces {
            XCTAssertTrue(p.part.mesh.isWatertight, "\(p.name) n'est pas fermé")
            XCTAssertGreaterThan(p.part.mesh.signedVolume, 0, p.name)
            XCTAssertEqual(p.part.triangleColors.count, p.part.mesh.triangles.count)
        }
        let height = pieces.filter { !$0.name.hasPrefix("cheville") }.compactMap { $0.part.mesh.bounds?.max.z }.max() ?? 0
        XCTAssertEqual(height, 200, accuracy: 3)
        let pins = pieces.filter { $0.name.hasPrefix("cheville") }
        for pin in pins { XCTAssertGreaterThan(pin.part.mesh.size.x, 1.5) }
    }
}

extension DollTests {
    func testPlateKeepsEveryPieceOnTheBed() throws {
        var settings = DollSettings()
        settings.height = 150
        let pieces = try DollBuilder.build(from: stickFigureForPlate(), settings: settings)
        let plate = DollBuilder.plate(pieces)
        XCTAssertEqual(plate.mesh.bounds?.min.z ?? -1, 0, accuracy: 1e-6)
        XCTAssertEqual(plate.mesh.triangles.count, pieces.reduce(0) { $0 + $1.part.mesh.triangles.count })
        XCTAssertLessThanOrEqual(plate.mesh.size.x, 250 + 1)
        if let path = ProcessInfo.processInfo.environment["DOLL_STL"] {
            try MeshExporter.binarySTL(plate.mesh, header: "doll").write(to: URL(fileURLWithPath: path))
        }
    }
}
