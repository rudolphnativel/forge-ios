import XCTest
@testable import GeometryKit

final class SharpnessTests: XCTestCase {
    let width = 200, height = 150

    /// Damier fin : beaucoup de contours francs.
    func checker(_ bright: UInt8 = 200) -> [UInt8] {
        (0..<width * height).map { ((($0 % width) / 10 + ($0 / width) / 10) % 2 == 0) ? 40 : bright }
    }

    /// Flou par moyenne d'un carré de (2r + 1) pixels de côté.
    func blurred(_ image: [UInt8], radius r: Int) -> [UInt8] {
        var out = image
        for y in 0..<height {
            for x in 0..<width {
                var sum = 0, n = 0
                for j in max(0, y - r)...min(height - 1, y + r) {
                    for i in max(0, x - r)...min(width - 1, x + r) { sum += Int(image[j * width + i]); n += 1 }
                }
                out[y * width + x] = UInt8(sum / n)
            }
        }
        return out
    }

    func score(_ image: [UInt8], region: Sharpness.Region? = nil) throws -> Double {
        try XCTUnwrap(Sharpness.score(luma: image, width: width, height: height, region: region))
    }

    func testMoreBlurMeansLowerScore() throws {
        let sharp = try score(checker())
        let soft = try score(blurred(checker(), radius: 1))
        let blurry = try score(blurred(checker(), radius: 3))
        XCTAssertGreaterThan(sharp, soft * 2)
        XCTAssertGreaterThan(soft, blurry * 2)
    }

    func testUniformImageScoresZero() throws {
        XCTAssertEqual(try score([UInt8](repeating: 128, count: width * height)), 0)
    }

    func testRegionIgnoresBackground() throws {
        // Décor net à gauche, objet uni à droite.
        var image = checker()
        for y in 0..<height { for x in 100..<width { image[y * width + x] = 90 } }
        XCTAssertGreaterThan(try score(image), 100)
        XCTAssertEqual(try score(image, region: .init(x: 110, y: 0, width: 500, height: 500)), 0)
    }

    func testRowPaddingIsSkipped() throws {
        let image = checker()
        var padded: [UInt8] = []
        for y in 0..<height {
            padded += image[(y * width)..<((y + 1) * width)]
            padded += [UInt8](repeating: y % 2 == 0 ? 0 : 255, count: 56)
        }
        XCTAssertEqual(Sharpness.score(luma: padded, width: width, height: height, bytesPerRow: width + 56), try score(image))
    }

    func testUnusableInputs() {
        XCTAssertNil(Sharpness.score(luma: [1, 2, 3], width: 100, height: 100))
        XCTAssertNil(Sharpness.score(luma: checker(), width: width, height: height, region: .init(x: 190, y: 0, width: 5, height: 2)))
        XCTAssertNil(Sharpness.score(luma: checker(), width: width, height: height, region: .init(x: 900, y: 900, width: 50, height: 50)))
    }

    func testLargeImageIsReduced() throws {
        // 1 600 pixels de large : un grain d'un pixel ne compte plus comme de la netteté.
        let w = 1600, h = 1200
        let grain = (0..<w * h).map { UInt8(($0 % w + $0 / w) % 2 == 0 ? 120 : 136) }
        let big = try XCTUnwrap(Sharpness.score(luma: grain, width: w, height: h))
        let small = try XCTUnwrap(Sharpness.score(luma: Array(grain[0..<(w * 300)]), width: w, height: 300, region: .init(x: 0, y: 0, width: 300, height: 300)))
        XCTAssertLessThan(big, small / 10)
    }

    func testBlurryPhotoIsRefusedAgainstTheOthers() throws {
        let sharp = try score(checker()), blurry = try score(blurred(checker(), radius: 3))
        XCTAssertTrue(Sharpness.isSharp(blurry, recent: [sharp]), "Trop tôt pour juger")
        XCTAssertFalse(Sharpness.isSharp(blurry, recent: [sharp, sharp * 1.1, sharp * 0.9]))
        XCTAssertTrue(Sharpness.isSharp(sharp * 0.9, recent: [sharp, sharp * 1.1, blurry]))
        // Une pièce unie donne des notes basses, sans être refusée.
        XCTAssertTrue(Sharpness.isSharp(2, recent: [2.2, 1.9, 2.1]))
    }
}

/// Pièces d'essai du recalage et des écarts.
enum QualityShapes {
    /// Équerre 80 × 50 × 30 mm : aucune symétrie autour de la verticale.
    static func bracket() -> Mesh {
        extrude(Contour([Vec2(0, 0), Vec2(80, 0), Vec2(80, 20), Vec2(30, 20), Vec2(30, 50), Vec2(0, 50)]), from: 0, to: 30)
    }

    /// Bol creux de 90 mm ; `filled` : le creux est bouché.
    static func bowl(filled: Bool = false) -> Mesh {
        let r = 45.0, wall = 4.0
        func arc(_ radius: Double) -> [Vec2] {
            (0...12).map { let a = Double($0) / 12 * .pi / 2; return Vec2(radius * sin(a), r - radius * cos(a)) }
        }
        return RoundPart.revolve(arc(r) + (filled ? [Vec2(0, r)] : arc(r - wall).reversed()))
    }

    /// Bruit reproductible sur chaque sommet, d'écart maximal `amount` par axe.
    static func noisy(_ mesh: Mesh, _ amount: Double) -> Mesh {
        var rng = PlaneFit.SplitMix(seed: 3)
        return mesh.mapped { p in
            Vec3(p.x + (rng.unit() * 2 - 1) * amount, p.y + (rng.unit() * 2 - 1) * amount, p.z + (rng.unit() * 2 - 1) * amount)
        }
    }

    /// Plus grande distance entre les sommets de deux copies du même maillage.
    static func worst(_ a: Mesh, _ b: Mesh) -> Double {
        zip(a.vertices, b.vertices).map { $0.distance(to: $1) }.max() ?? .infinity
    }
}

final class MeshAlignTests: XCTestCase {
    typealias S = QualityShapes

    func testRigidTransform() {
        let t = RigidTransform(degrees: 90, around: Vec3(0, 0, 1), center: Vec3(10, 0, 0), translation: Vec3(0, 0, 5))
        XCTAssertLessThan(t.apply(Vec3(11, 0, 0)).distance(to: Vec3(10, 1, 5)), 1e-9)
        XCTAssertEqual(t.degrees, 90, accuracy: 1e-9)
        let twice = t.then(t)
        XCTAssertLessThan(twice.apply(Vec3(3, 4, 5)).distance(to: t.apply(t.apply(Vec3(3, 4, 5)))), 1e-9)
        XCTAssertEqual(S.bracket().transformed(by: t).signedVolume, S.bracket().signedVolume, accuracy: 1e-6)
    }

    func testClosestPointMatchesBruteForce() throws {
        let mesh = S.bowl(), tree = try XCTUnwrap(TriangleTree(mesh))
        var rng = PlaneFit.SplitMix(seed: 5)
        for _ in 0..<100 {
            let p = Vec3(rng.unit() * 140 - 70, rng.unit() * 140 - 70, rng.unit() * 100 - 20)
            let slow = mesh.triangles.map {
                TriangleTree.closestPoint(p, mesh.vertices[$0.a], mesh.vertices[$0.b], mesh.vertices[$0.c]).distance(to: p)
            }.min()!
            XCTAssertEqual(tree.closest(to: p).distance, slow, accuracy: 1e-9)
        }
    }

    /// Critère du plan : pièce tournée de 20° et décalée de 15 mm, retrouvée à 1 mm près.
    func testFindsPartTurned20DegreesAndMoved15mm() throws {
        let part = S.bracket()
        for axis in [Vec3(0, 0, 1), Vec3(1, 0, 0), Vec3(1, 2, 3)] {
            let moved = part.transformed(by: RigidTransform(degrees: 20, around: axis, translation: Vec3(9, -10, 6.6)))
            let r = try XCTUnwrap(MeshAlign.align(moved, to: part))
            XCTAssertLessThan(S.worst(moved.transformed(by: r.transform), part), 1)
            XCTAssertEqual(r.transform.degrees, 20, accuracy: 1)
            XCTAssertTrue(r.converged)
        }
    }

    func testFindsPartTurnedMoreThanAQuarter() throws {
        let part = S.bracket()
        let moved = part.transformed(by: RigidTransform(degrees: 160, around: Vec3(0, 0, 1), translation: Vec3(200, 0, 0)))
        let r = try XCTUnwrap(MeshAlign.align(moved, to: part))
        XCTAssertLessThan(S.worst(moved.transformed(by: r.transform), part), 1)
    }

    /// Le laser ne voit pas le dessous et tremble : la pièce doit quand même se poser au bon endroit.
    func testLaserSurfaceWithoutBottomAndNoisy() throws {
        let part = S.bracket()
        // Équerre redécoupée en petites faces, sans dessous, bruitée de 2 mm.
        var laser = Mesh(vertices: part.vertices, triangles: part.triangles.filter { part.normal(of: $0).z > -0.5 })
        for _ in 0..<4 { laser = split(laser) }
        laser = S.noisy(laser.welded(), 2)
        let moved = part.transformed(by: RigidTransform(degrees: 20, around: Vec3(0, 0, 1), translation: Vec3(15, 0, 0)))
        let r = try XCTUnwrap(MeshAlign.align(moved, to: laser))
        XCTAssertLessThan(S.worst(moved.transformed(by: r.transform), part), 2)
    }

    /// Chaque triangle coupé en quatre.
    func split(_ m: Mesh) -> Mesh {
        var out = Mesh()
        for t in m.triangles {
            let a = m.vertices[t.a], b = m.vertices[t.b], c = m.vertices[t.c]
            let ab = (a + b) / 2, bc = (b + c) / 2, ca = (c + a) / 2
            let n = out.vertices.count
            out.vertices += [a, b, c, ab, bc, ca]
            out.triangles += [Triangle(n, n + 3, n + 5), Triangle(n + 3, n + 1, n + 4), Triangle(n + 5, n + 4, n + 2), Triangle(n + 3, n + 4, n + 5)]
        }
        return out
    }

    func testRoundPartIsNotTurnedForNothing() throws {
        let part = S.bowl()
        let r = try XCTUnwrap(MeshAlign.align(part.translated(by: Vec3(15, 0, 0)), to: part))
        XCTAssertLessThan(r.transform.degrees, 2)
        XCTAssertLessThan(r.transform.apply(Vec3(15, 0, 45)).distance(to: Vec3(0, 0, 45)), 1)
    }

    /// Sur un bol, seul le bord dit s'il est penché.
    func testTiltedBowlIsPutUpright() throws {
        let part = S.bowl()
        let moved = part.transformed(by: RigidTransform(degrees: 20, around: Vec3(1, 0, 0), translation: Vec3(15, 0, 0)))
        let r = try XCTUnwrap(MeshAlign.align(moved, to: part))
        let up = r.transform.rotate(RigidTransform(degrees: 20, around: Vec3(1, 0, 0)).rotate(Vec3(0, 0, 1)))
        XCTAssertGreaterThan(up.z, cos(1 * Double.pi / 180), "Moins de 1° d'inclinaison")
        let d = try XCTUnwrap(MeshDeviation.measure(moved.transformed(by: r.transform), against: part))
        XCTAssertLessThan(d.percentile95, 1)
    }

    /// Un creux bouché ne décale pas la pièce : l'écart reste visible au bon endroit.
    func testFilledBowlStillSitsOnTheHollowOne() throws {
        let moved = S.bowl(filled: true).transformed(by: RigidTransform(degrees: 10, around: Vec3(1, 0, 0), translation: Vec3(15, 0, 0)))
        let r = try XCTUnwrap(MeshAlign.align(moved, to: S.bowl()))
        XCTAssertLessThan(S.worst(moved.transformed(by: r.transform), S.bowl(filled: true)), 2)
    }

    func testEmptyMeshes() {
        XCTAssertNil(MeshAlign.align(Mesh(), to: S.bracket()))
        XCTAssertNil(MeshAlign.align(S.bracket(), to: Mesh()))
    }
}

final class MeshDeviationTests: XCTestCase {
    typealias S = QualityShapes

    func testIdenticalPartsHaveNoDeviation() throws {
        let d = try XCTUnwrap(MeshDeviation.measure(S.bracket(), against: S.bracket()))
        XCTAssertEqual(d.mean, 0, accuracy: 1e-9)
        XCTAssertEqual(d.percentile95, 0, accuracy: 1e-9)
        XCTAssertEqual(d.perTriangle.count, S.bracket().triangles.count)
    }

    func testKnownOffset() throws {
        // Deux plaques parallèles à 3 mm.
        let plate = Mesh(vertices: [Vec3(0, 0, 0), Vec3(50, 0, 0), Vec3(50, 50, 0), Vec3(0, 50, 0)],
                         triangles: [Triangle(0, 1, 2), Triangle(0, 2, 3)])
        let d = try XCTUnwrap(MeshDeviation.measure(plate.translated(by: Vec3(0, 0, 3)), against: plate))
        XCTAssertEqual(d.mean, 3, accuracy: 1e-9)
        XCTAssertEqual(d.percentile95, 3, accuracy: 1e-9)
        XCTAssertEqual(d.perTriangle, [3, 3])
    }

    func testMapShowsTheWrongTriangles() throws {
        // Le dessus de l'équerre est monté de 6 mm : lui seul doit ressortir.
        let good = S.bracket()
        let bad = good.mapped { $0.z > 1 ? Vec3($0.x, $0.y, 36) : $0 }
        let d = try XCTUnwrap(MeshDeviation.measure(bad, against: good))
        for (t, gap) in zip(bad.triangles, d.perTriangle) {
            let n = bad.normal(of: t).z
            if n > 0.5 { XCTAssertEqual(gap, 6, accuracy: 1e-9) }
            if n < -0.5 { XCTAssertEqual(gap, 0, accuracy: 1e-9) }
        }
    }

    /// Le bloc plein du 28/12 : vu depuis le laser, le creux bouché saute aux yeux.
    func testFilledHollowIsSeenFromTheLaserSide() throws {
        let laser = S.bowl(), photos = S.bowl(filled: true)
        let good = try XCTUnwrap(MeshDeviation.measure(laser, against: laser))
        let bad = try XCTUnwrap(MeshDeviation.measure(laser, against: photos))
        XCTAssertLessThan(good.percentile95, 0.01)
        XCTAssertGreaterThan(bad.percentile95, 3)
    }

    func testEmptyMeshes() {
        XCTAssertNil(MeshDeviation.measure(Mesh(), against: S.bowl()))
        XCTAssertNil(MeshDeviation.measure(S.bowl(), against: Mesh()))
    }
}

final class SymmetryCheckTests: XCTestCase {
    typealias S = QualityShapes

    func testPerfectRoundPart() throws {
        let c = try XCTUnwrap(SymmetryCheck.check(S.bowl()))
        XCTAssertTrue(c.isSymmetric)
        XCTAssertLessThan(c.percentile95, 0.5)
    }

    func testFindsThePlaneOfATurnedBox() throws {
        // Boîte 80 × 40 tournée de 33° : son plan de symétrie n'est pas dans les directions essayées.
        let box = extrude(Contour([Vec2(0, 0), Vec2(80, 0), Vec2(80, 40), Vec2(0, 40)]), from: 0, to: 30)
        let turned = box.transformed(by: RigidTransform(degrees: 33, around: Vec3(0, 0, 1), translation: Vec3(100, 20, 0)))
        let c = try XCTUnwrap(SymmetryCheck.check(turned))
        XCTAssertLessThan(c.percentile95, 0.2)
        let a = 33 * Double.pi / 180
        let along = abs(c.plane.normal.dot(Vec3(cos(a), sin(a), 0))), across = abs(c.plane.normal.dot(Vec3(-sin(a), cos(a), 0)))
        XCTAssertGreaterThan(max(along, across), 0.9998)
    }

    func testBumpOnOneSideIsMeasured() throws {
        // Boîte 80 × 40 avec une bosse de 3 mm d'un seul côté, hors du milieu.
        let bumped = extrude(Contour([Vec2(0, 0), Vec2(80, 0), Vec2(80, 40), Vec2(30, 40), Vec2(30, 43), Vec2(10, 43), Vec2(10, 40), Vec2(0, 40)]), from: 0, to: 30)
        let c = try XCTUnwrap(SymmetryCheck.check(bumped))
        XCTAssertTrue(c.isSymmetric)
        XCTAssertGreaterThan(c.percentile95, 1.5)
        XCTAssertLessThan(c.percentile95, 3.5)
    }

    func testNoisyBowlAnnouncesItsPrecision() throws {
        let c = try XCTUnwrap(SymmetryCheck.check(S.noisy(S.bowl().welded(), 2)))
        XCTAssertTrue(c.isSymmetric)
        XCTAssertGreaterThan(c.percentile95, 0.5)
        XCTAssertLessThan(c.percentile95, 5)
        XCTAssertEqual(c.message?.hasPrefix("précision : au moins "), true)
    }

    func testMessageRoundsUp() {
        let plane = Plane(origin: .zero, normal: Vec3(1, 0, 0))
        XCTAssertEqual(SymmetryCheck(plane: plane, mean: 1, percentile95: 1.72, isSymmetric: true).message, "précision : au moins 1,8 mm")
        XCTAssertNil(SymmetryCheck(plane: plane, mean: 1, percentile95: 1.72, isSymmetric: false).message)
    }

    func testBracketIsNotSymmetric() throws {
        let c = try XCTUnwrap(SymmetryCheck.check(S.bracket()))
        XCTAssertFalse(c.isSymmetric)
        XCTAssertNil(c.message)
    }

    func testEmptyMesh() { XCTAssertNil(SymmetryCheck.check(Mesh())) }
}
