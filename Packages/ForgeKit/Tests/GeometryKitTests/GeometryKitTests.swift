import XCTest
@testable import GeometryKit

final class ContourTests: XCTestCase {
    func testCircleAreaAndDiameter() {
        let c = Contour.circle(diameter: 20, segments: 360)
        XCTAssertEqual(c.area, .pi * 100, accuracy: 0.1)
        XCTAssertEqual(c.equivalentDiameter, 20, accuracy: 0.01)
        XCTAssertGreaterThan(c.signedArea, 0)
    }

    func testOffsetShrinksAndGrows() {
        let c = Contour.circle(diameter: 20, segments: 180)
        XCTAssertEqual(c.offset(by: -0.5).equivalentDiameter, 19, accuracy: 0.02)
        XCTAssertEqual(c.offset(by: 1.5).equivalentDiameter, 23, accuracy: 0.02)
        XCTAssertEqual(c.offset(by: 1).count, c.count)
    }

    func testOffsetWorksOnClockwiseInput() {
        let cw = Contour(Contour.circle(diameter: 10).points.reversed())
        XCTAssertEqual(cw.offset(by: 1).equivalentDiameter, 12, accuracy: 0.05)
    }

    func testResampleKeepsShape() {
        let r = Contour.roundedRectangle(width: 40, height: 20, cornerRadius: 3).resampled(count: 200)
        XCTAssertEqual(r.count, 200)
        XCTAssertEqual(r.size.x, 40, accuracy: 0.5)
        XCTAssertEqual(r.size.y, 20, accuracy: 0.5)
    }

    func testSelfIntersectionDetected() {
        let bowtie = Contour([Vec2(0, 0), Vec2(10, 10), Vec2(10, 0), Vec2(0, 10)])
        XCTAssertTrue(bowtie.isSelfIntersecting)
        XCTAssertFalse(Contour.circle(diameter: 10).isSelfIntersecting)
    }

    func testScaleToMeasuredWidth() {
        let c = Contour.ellipse(width: 18.4, height: 10).scaled(toWidth: 20)
        XCTAssertEqual(c.size.x, 20, accuracy: 1e-6)
        XCTAssertEqual(c.size.y, 10 * 20 / 18.4, accuracy: 1e-6)
    }

    func testTriangulationCountAndArea() {
        // Forme en L (concave).
        let l = Contour([Vec2(0, 0), Vec2(20, 0), Vec2(20, 5), Vec2(5, 5), Vec2(5, 20), Vec2(0, 20)])
        let tris = triangulate(l)
        XCTAssertEqual(tris.count, 4)
        let area = tris.reduce(0.0) { acc, t in
            let a = l.points[t.0], b = l.points[t.1], c = l.points[t.2]
            return acc + (b - a).cross(c - a) / 2
        }
        XCTAssertEqual(area, l.area, accuracy: 1e-9)
    }
}

final class SolidTests: XCTestCase {
    func testExtrudedCylinderIsWatertightWithRightVolume() {
        let m = extrude(.circle(diameter: 10, segments: 256), from: 0, to: 5)
        XCTAssertTrue(m.isWatertight)
        XCTAssertEqual(m.signedVolume, .pi * 25 * 5, accuracy: 0.5)
    }

    func testTubeIsWatertight() throws {
        let m = try ParametricParts.spacer(outerDiameter: 12, innerDiameter: 6, height: 10)
        XCTAssertTrue(m.isWatertight)
        XCTAssertEqual(m.signedVolume, .pi * (36 - 9) * 10, accuracy: 1)
    }

    func testRoundPlugIsPrintable() throws {
        var s = PlugSettings()
        s.clearance = 0.2; s.depth = 8; s.lipWidth = 1.5; s.lipThickness = 1.2; s.chamfer = 0.6
        let plug = try ParametricParts.roundPlug(holeDiameter: 18.4, settings: s)
        let report = PrintReport(plug)
        XCTAssertTrue(report.isWatertight)
        XCTAssertTrue(report.isPrintable)
        // Largeur = trou + 2 × lèvre.
        XCTAssertEqual(report.size.x, 18.4 + 3, accuracy: 0.05)
        XCTAssertEqual(report.size.z, 8 + 1.2, accuracy: 1e-6)
        // Le corps entre dans le trou avec le jeu demandé.
        let bodyVolume = Double.pi * pow(9.0, 2) * (8 - 0.6)
        XCTAssertGreaterThan(report.volume, bodyVolume * 0.95)
    }

    func testFlushPlugWithoutLip() throws {
        var s = PlugSettings()
        s.lipWidth = 0; s.chamfer = 0
        let plug = try ParametricParts.rectangularPlug(width: 30, height: 12, cornerRadius: 2, settings: s)
        XCTAssertTrue(plug.isWatertight)
        XCTAssertEqual(plug.size.x, 30 - 0.4, accuracy: 0.3)
    }

    func testHollowPlugHasLessVolume() throws {
        var s = PlugSettings()
        let full = try ParametricParts.roundPlug(holeDiameter: 30, settings: s)
        s.wallThickness = 1.6
        let hollow = try ParametricParts.roundPlug(holeDiameter: 30, settings: s)
        XCTAssertTrue(hollow.isWatertight)
        XCTAssertLessThan(hollow.signedVolume, full.signedVolume * 0.6)
        XCTAssertGreaterThan(hollow.signedVolume, 0)
    }

    func testFreeformHoleFromNoisyTaps() throws {
        // Bord relevé au doigt sur un trou ovale incliné, avec du bruit.
        let plane = Plane(origin: Vec3(100, 50, 20), normal: Vec3(0.2, 0.3, 1))
        var rng = SeededRandom(seed: 42)
        let taps = Contour.ellipse(width: 26, height: 16, segments: 14).points.map { p in
            plane.lift(p + Vec2(rng.next(in: -0.3...0.3), rng.next(in: -0.3...0.3)), height: rng.next(in: -0.4...0.4))
        }
        let outline = try XCTUnwrap(HoleOutline.fromEdgePoints(taps, viewer: Vec3(100, 50, 400)))
        XCTAssertGreaterThan(outline.plane.normal.dot(plane.normal), 0.99)
        XCTAssertLessThan(outline.planarityError, 0.5)
        let plug = try PlugBuilder.build(hole: outline.contour, settings: PlugSettings())
        XCTAssertTrue(plug.isWatertight)
        XCTAssertGreaterThan(plug.signedVolume, 0)
    }

    func testSnapFitPlugHasBeadBehindPanel() throws {
        var s = PlugSettings()
        s.snapFit = true; s.panelThickness = 1.0; s.beadHeight = 0.4; s.depth = 8
        let plug = try ParametricParts.roundPlug(holeDiameter: 20, settings: s)
        XCTAssertTrue(plug.isWatertight)
        // Le bourrelet dépasse le corps (Ø 19,6) de 0,4 mm de chaque côté, juste sous la tôle.
        let beadRing = plug.vertices.filter { abs($0.z + 1.3) < 1e-6 }
        let r = beadRing.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() }.max() ?? 0
        XCTAssertEqual(r, 9.8 + 0.4, accuracy: 0.02)
    }

    func testSnapFitNeedsEnoughDepth() {
        var s = PlugSettings()
        s.snapFit = true; s.panelThickness = 2; s.depth = 3
        XCTAssertThrowsError(try ParametricParts.roundPlug(holeDiameter: 20, settings: s))
    }

    func testOpenHollowSnapPlug() throws {
        var s = PlugSettings()
        s.snapFit = true; s.wallThickness = 1.2; s.depth = 10
        let solid = try ParametricParts.roundPlug(holeDiameter: 24, settings: PlugSettings(clearance: 0.2, depth: 10, lipWidth: 1.5, lipThickness: 1.2, chamfer: 0.6))
        let shell = try ParametricParts.roundPlug(holeDiameter: 24, settings: s)
        XCTAssertTrue(shell.isWatertight)
        XCTAssertGreaterThan(shell.signedVolume, 0)
        XCTAssertLessThan(shell.signedVolume, solid.signedVolume * 0.5)
        // Ouvert par-dessous : des sommets du fond sont à l'intérieur du corps.
        let bottom = shell.vertices.filter { abs($0.z + 10) < 1e-6 }
        let minR = bottom.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() }.min() ?? 0
        XCTAssertEqual(minR, 11.8 - 1.2, accuracy: 0.05)
    }

    func testPegCylinder() {
        let peg = cylinder(base: Vec3(10, 0, 0), axis: Vec3(0, 1, 1), diameter: 4, length: 6, segments: 128)
        XCTAssertTrue(peg.isWatertight)
        XCTAssertEqual(peg.signedVolume, .pi * 4 * 6, accuracy: 0.2)
    }

    func testTooSmallHoleIsRejected() {
        XCTAssertThrowsError(try ParametricParts.roundPlug(holeDiameter: 1, settings: PlugSettings()))
    }

    func testMirrorKeepsSolidValid() throws {
        let plug = try ParametricParts.rectangularPlug(width: 30, height: 12, cornerRadius: 4, settings: PlugSettings())
            .translated(by: Vec3(40, 0, 0))
        let mirrored = plug.mirrored(across: Plane(origin: .zero, normal: Vec3(1, 0, 0)))
        XCTAssertTrue(mirrored.isWatertight)
        XCTAssertEqual(mirrored.signedVolume, plug.signedVolume, accuracy: 1e-6)
        XCTAssertLessThan(mirrored.bounds!.max.x, 0)
    }

    func testPrintableOrientationPutsLipOnBed() throws {
        let plug = try ParametricParts.roundPlug(holeDiameter: 20, settings: PlugSettings())
        let p = PlugBuilder.printable(plug)
        XCTAssertEqual(p.bounds!.min.z, 0, accuracy: 1e-9)
        XCTAssertGreaterThan(p.signedVolume, 0)
        // La couche la plus large (la lèvre) touche le plateau.
        let bedWidth = p.vertices.filter { $0.z < 0.01 }.map(\.x).max() ?? 0
        XCTAssertGreaterThan(bedWidth, 10.5)
    }
}

final class MeshTests: XCTestCase {
    /// Plaque carrée 3×3 cases dont la case centrale manque : un trou.
    func gridWithHole() -> Mesh {
        var m = Mesh()
        for j in 0...3 { for i in 0...3 { m.vertices.append(Vec3(Double(i) * 10, Double(j) * 10, 0)) } }
        for j in 0..<3 {
            for i in 0..<3 where !(i == 1 && j == 1) {
                let a = j * 4 + i, b = a + 1, c = a + 5, d = a + 4
                m.triangles.append(Triangle(a, b, c))
                m.triangles.append(Triangle(a, c, d))
            }
        }
        return m
    }

    func testBoundaryLoopsFindHoleAndOuterEdge() {
        let loops = gridWithHole().boundaryLoops()
        XCTAssertEqual(loops.count, 2)
        XCTAssertEqual(Set(loops.map(\.count)), [4, 12])
    }

    func testDetectHoleNearTap() throws {
        let outline = try XCTUnwrap(HoleOutline.detect(in: gridWithHole(), near: Vec3(15, 15, 0), viewer: Vec3(15, 15, 100), maxDistance: 9))
        XCTAssertEqual(outline.contour.area, 100, accuracy: 1e-6)
        XCTAssertGreaterThan(outline.plane.normal.z, 0.99)
    }

    func testPlaneFit() throws {
        let pts = [Vec3(0, 0, 1), Vec3(10, 0, 1), Vec3(0, 10, 1), Vec3(10, 10, 1), Vec3(5, 5, 1)]
        let p = try XCTUnwrap(Plane.fit(pts, towards: Vec3(0, 0, -10)))
        XCTAssertEqual(p.normal.z, -1, accuracy: 1e-9)
        XCTAssertEqual(p.rmsError(pts), 0, accuracy: 1e-9)
    }

    func testWeldMergesDuplicates() {
        let m = extrude(.circle(diameter: 10, segments: 32), from: 0, to: 2)
        var soup = Mesh()
        for t in m.triangles {
            let base = soup.vertices.count
            soup.vertices += [m.vertices[t.a], m.vertices[t.b], m.vertices[t.c]]
            soup.triangles.append(Triangle(base, base + 1, base + 2))
        }
        XCTAssertFalse(soup.isWatertight)
        let welded = soup.welded()
        XCTAssertEqual(welded.vertices.count, m.vertices.count)
        XCTAssertTrue(welded.isWatertight)
    }
}

final class FitTests: XCTestCase {
    func testConvexHull() {
        let pts = [Vec2(0, 0), Vec2(10, 0), Vec2(10, 10), Vec2(0, 10), Vec2(5, 5), Vec2(3, 7)]
        let hull = Fit2D.convexHull(pts)
        XCTAssertEqual(hull.count, 4)
        XCTAssertEqual(hull.area, 100, accuracy: 1e-9)
    }

    func testFitRecoversRotationTranslationAndScale() throws {
        // Cache en forme de goutte (asymétrique) et emplacement : même forme, tournée, déplacée, 5 % plus grande.
        let shape = Contour((0..<60).map { i -> Vec2 in
            let a = Double(i) / 60 * 2 * .pi
            let r = 20 + 6 * cos(a) + 2 * sin(2 * a)
            return Vec2(r * cos(a), 0.6 * r * sin(a))
        })
        let target = Contour(shape.points.map { $0.rotated(by: 0.5) * 1.05 + Vec2(40, -12) })
        let fit = try XCTUnwrap(Fit2D.fit(shape, onto: target))
        XCTAssertEqual(fit.scale, 1.05, accuracy: 0.01)
        XCTAssertLessThan(fit.rmsError, 0.3)
    }

    func testFitWithoutScaleReportsMismatch() throws {
        let shape = Contour.roundedRectangle(width: 60, height: 30, cornerRadius: 5)
        let target = shape.scaled(by: 1.04, around: .zero).translated(by: Vec2(5, 5))
        let fit = try XCTUnwrap(Fit2D.fit(shape, onto: target, allowScale: false))
        XCTAssertEqual(fit.scale, 1)
        XCTAssertGreaterThan(fit.maxError, 0.4)
    }

    func testFitDetectsMirroredSilhouette() throws {
        let shape = Contour((0..<60).map { i -> Vec2 in
            let a = Double(i) / 60 * 2 * .pi
            let r = 20 + 6 * cos(a) + 3 * sin(2 * a)
            return Vec2(r * cos(a), 0.6 * r * sin(a))
        })
        let target = Contour(shape.points.reversed().map { Vec2($0.x, -$0.y).rotated(by: 0.3) + Vec2(5, 2) })
        let r = try XCTUnwrap(Fit2D.fitAllowingMirror(shape, onto: target))
        XCTAssertTrue(r.mirrored)
        XCTAssertLessThan(r.fit.rmsError, 0.3)
        let p = Vec2(3, 4)
        XCTAssertEqual(r.fit.inverse(r.fit.apply(p)).distance(to: p), 0, accuracy: 1e-9)
    }

    func testFixturesPlacedOnBackOfPlate() throws {
        let plate = try ParametricParts.plate(width: 60, length: 30, thickness: 3)
        let s = try XCTUnwrap(Fit2D.silhouette(of: plate))
        let fit = ContourFit(angle: 0, scale: 1, translation: .zero, rmsError: 0, maxError: 0)
        let proposals = [FixtureProposal(kind: .peg(diameter: 4, length: 6), center: Vec2(10, 0), reason: "test")]
        let below = FixturePlacement.mesh(for: proposals, on: plate, silhouettePlane: s.plane, fit: fit, mirrored: false, otherSide: false)
        let above = FixturePlacement.mesh(for: proposals, on: plate, silhouettePlane: s.plane, fit: fit, mirrored: false, otherSide: true)
        XCTAssertTrue(below.isWatertight)
        // Un côté sort sous la plaque (z < 0), l'autre au-dessus (z > 3).
        let zs = [below.bounds!.min.z, above.bounds!.min.z].sorted()
        let tops = [below.bounds!.max.z, above.bounds!.max.z].sorted()
        XCTAssertEqual(zs[0], -6, accuracy: 0.01)
        XCTAssertEqual(tops[1], 9, accuracy: 0.01)
    }

    func testSilhouetteOfPlate() throws {
        let plate = try ParametricParts.plate(width: 50, length: 30, thickness: 3)
        let s = try XCTUnwrap(Fit2D.silhouette(of: plate))
        XCTAssertGreaterThan(abs(s.plane.normal.z), 0.99)
        XCTAssertEqual(s.outline.area, 50 * 30, accuracy: 30)
    }
}

final class FigurineTests: XCTestCase {
    /// Silhouette de dinosaure grossière : corps ovale, cou, tête, queue et deux pattes fines.
    func dinosaur(width: Int = 120, height: Int = 80) -> SubjectImage {
        var mask = [Bool](repeating: false, count: width * height)
        var colors = [RGB](repeating: RGB(1, 1, 1), count: width * height)
        func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ col: RGB) {
            for y in 0..<height {
                for x in 0..<width {
                    let dx = (Double(x) - cx) / rx, dy = (Double(y) - cy) / ry
                    if dx * dx + dy * dy <= 1 { mask[y * width + x] = true; colors[y * width + x] = col }
                }
            }
        }
        let green = RGB(0.2, 0.6, 0.2), dark = RGB(0.1, 0.3, 0.1)
        ellipse(55, 40, 25, 14, green)      // corps
        ellipse(80, 25, 6, 14, green)       // cou
        ellipse(88, 13, 9, 6, dark)         // tête
        ellipse(25, 45, 22, 4, green)       // queue
        ellipse(45, 60, 3, 12, dark)        // patte arrière
        ellipse(65, 60, 3, 12, dark)        // patte avant
        mask[0] = true                      // miette à ignorer
        return SubjectImage(width: width, height: height, mask: mask, colors: colors)
    }

    func testDinosaurFigurineIsPrintableAndSized() throws {
        var s = FigurineSettings()
        s.height = 80; s.base = false
        let fig = try ImageVolume.figurine(from: dinosaur(), settings: s)
        XCTAssertTrue(fig.mesh.isWatertight)
        XCTAssertGreaterThan(fig.mesh.signedVolume, 0)
        XCTAssertEqual(fig.mesh.size.z, 80, accuracy: 2)
        XCTAssertEqual(fig.triangleColors.count, fig.mesh.triangles.count)
        // Le corps est épais, mais moins large que long.
        XCTAssertGreaterThan(fig.mesh.size.y, 10)
        XCTAssertLessThan(fig.mesh.size.y, fig.mesh.size.x)
    }

    func testFigurineWithBaseStandsOnBed() throws {
        let fig = try ImageVolume.figurine(from: dinosaur(), settings: FigurineSettings())
        XCTAssertEqual(fig.mesh.bounds!.min.z, 0, accuracy: 1e-9)
        XCTAssertEqual(fig.triangleColors.count, fig.mesh.triangles.count)
    }

    func testEmptyPhotoIsRejected() {
        let img = SubjectImage(width: 10, height: 10, mask: Array(repeating: false, count: 100), colors: [])
        XCTAssertThrowsError(try ImageVolume.figurine(from: img, settings: FigurineSettings()))
    }

    func testPinchIsRemoved() {
        // Deux carrés reliés par un seul coin.
        var mask = [Bool](repeating: false, count: 36)
        for (x, y) in [(0, 0), (1, 0), (0, 1), (1, 1), (2, 2), (3, 2), (2, 3), (3, 3), (1, 2), (2, 1)] { mask[y * 6 + x] = true }
        let fixed = ImageVolume.withoutPinches(SubjectImage(width: 6, height: 6, mask: mask, colors: []))
        XCTAssertGreaterThan(fixed.mask.filter { $0 }.count, mask.filter { $0 }.count)
    }

    func testDistanceTransform() {
        let img = SubjectImage(width: 9, height: 9, mask: Array(repeating: true, count: 81), colors: [])
        let d = ImageVolume.distanceToEdge(img)
        XCTAssertEqual(d[4 * 9 + 4], 5, accuracy: 1e-9) // centre : 5 pixels du cadre
        XCTAssertEqual(d[0], 1, accuracy: 1e-9)
    }
}

final class MultiColorTests: XCTestCase {
    func testQuantizeToFilaments() {
        let colors = (0..<300).map { i -> RGB in
            switch i % 3 {
            case 0: RGB(0.9 + Double(i % 7) * 0.01, 0.1, 0.1)
            case 1: RGB(0.1, 0.8, 0.15)
            default: RGB(0.05, 0.05, 0.05 + Double(i % 5) * 0.01)
            }
        }
        let q = ColorQuantizer.quantize(colors, count: 3)
        XCTAssertEqual(q.palette.count, 3)
        XCTAssertEqual(Set(q.indices).count, 3)
        XCTAssertEqual(q.indices[0], q.indices[3])
        XCTAssertNotEqual(q.indices[0], q.indices[1])
    }

    func testWeldKeepsColorsAligned() {
        let cube = extrude(.roundedRectangle(width: 10, height: 10, cornerRadius: 0), from: 0, to: 10)
        var soup = Mesh()
        var colors: [RGB] = []
        for (i, t) in cube.triangles.enumerated() {
            let b = soup.vertices.count
            soup.vertices += [cube.vertices[t.a], cube.vertices[t.b], cube.vertices[t.c]]
            soup.triangles.append(Triangle(b, b + 1, b + 2))
            colors.append(cube.normal(of: t).z > 0.5 ? RGB(1, 0, 0) : RGB(0, 0, 1))
            _ = i
        }
        // Un triangle dégénéré au milieu, qui doit disparaître sans décaler les couleurs.
        soup.vertices.append(Vec3(0, 0, 0)); soup.vertices.append(Vec3(0, 0, 0)); soup.vertices.append(Vec3(1, 0, 0))
        soup.triangles.insert(Triangle(soup.vertices.count - 3, soup.vertices.count - 2, soup.vertices.count - 1), at: 3)
        colors.insert(RGB(0, 1, 0), at: 3)
        let w = PaintedMesh(mesh: soup, triangleColors: colors).welded()
        XCTAssertTrue(w.mesh.isWatertight)
        XCTAssertFalse(w.triangleColors.contains(RGB(0, 1, 0)))
        for (k, t) in w.mesh.triangles.enumerated() {
            XCTAssertEqual(w.triangleColors[k] == RGB(1, 0, 0), w.mesh.normal(of: t).z > 0.5)
        }
    }

    func testColored3MFAndOBJ() throws {
        let cube = extrude(.roundedRectangle(width: 10, height: 10, cornerRadius: 0), from: 0, to: 10)
        let colors = cube.triangles.indices.map { $0 % 2 == 0 ? RGB(1, 0, 0) : RGB(0, 0, 1) }
        let part = PaintedMesh(mesh: cube, triangleColors: colors).quantized(to: 4)
        XCTAssertEqual(part.palette.count, 2)
        XCTAssertEqual(part.surfaceShare.reduce(0, +), 1, accuracy: 1e-9)
        let threeMF = MeshExporter.threeMF(part, name: "Cube")
        let text = String(decoding: threeMF, as: UTF8.self)
        XCTAssertTrue(text.contains("<basematerials id=\"1\">"))
        XCTAssertTrue(text.contains("displaycolor=\"#FF0000\""))
        let zip = MeshExporter.coloredOBJArchive(part, name: "Cube")
        XCTAssertTrue(String(decoding: zip, as: UTF8.self).contains("usemtl filament2"))
    }
}

final class FixtureTests: XCTestCase {
    func testRules() {
        func kind(_ shape: DetectedFeature.Shape) -> FixtureKind? {
            FixtureRules.propose(for: DetectedFeature(shape: shape, center: .zero), panelThickness: 1)?.kind
        }
        XCTAssertNil(kind(.circle(diameter: 1)))
        XCTAssertEqual(kind(.circle(diameter: 4.2)), .screwBoss(screwDiameter: 4, length: 8))
        XCTAssertEqual(kind(.circle(diameter: 9)), .roundClip(holeDiameter: 9, panelThickness: 1))
        XCTAssertNil(kind(.circle(diameter: 30)))
        XCTAssertEqual(kind(.rectangle(width: 6, height: 14)), .rectClip(width: 14, height: 6, panelThickness: 1))
        XCTAssertNil(kind(.rectangle(width: 1, height: 14)))
    }

    func testEveryFixtureIsWatertight() throws {
        let kinds: [FixtureKind] = [
            .peg(diameter: 5, length: 8),
            .screwBoss(screwDiameter: 4, length: 8),
            .roundClip(holeDiameter: 9, panelThickness: 1),
            .roundClip(holeDiameter: 12, panelThickness: 1.5),
            .rectClip(width: 14, height: 6, panelThickness: 1),
        ]
        for k in kinds {
            let m = try FixtureBuilder.localMesh(k)
            XCTAssertTrue(m.isWatertight, "\(k)")
            XCTAssertGreaterThan(m.signedVolume, 0, "\(k)")
            XCTAssertEqual(m.bounds!.min.z, -FixtureBuilder.embed, accuracy: 1e-6, "\(k)")
        }
    }

    func testPlacedFixturePointsOutward() throws {
        let m = try FixtureBuilder.placed(.peg(diameter: 4, length: 10), at: Vec3(5, 5, 0), outward: Vec3(0, 0, -1))
        XCTAssertEqual(m.bounds!.min.z, -10, accuracy: 1e-6)
        XCTAssertGreaterThan(m.signedVolume, 0)
    }

    func testContourContains() {
        let c = Contour.roundedRectangle(width: 20, height: 10, cornerRadius: 1)
        XCTAssertTrue(c.contains(Vec2(0, 0)))
        XCTAssertTrue(c.contains(Vec2(9, 4)))
        XCTAssertFalse(c.contains(Vec2(11, 0)))
    }
}

final class ExportTests: XCTestCase {
    func testBinarySTLRoundTrip() throws {
        let plug = try ParametricParts.roundPlug(holeDiameter: 20, settings: PlugSettings())
        let data = MeshExporter.binarySTL(plug)
        XCTAssertEqual(data.count, 84 + plug.triangles.count * 50)
        let back = try MeshImporter.mesh(from: data, fileExtension: "stl")
        XCTAssertTrue(back.isWatertight)
        XCTAssertEqual(back.signedVolume, plug.signedVolume, accuracy: plug.signedVolume * 1e-4)
    }

    func testASCIISTLAndOBJRoundTrip() throws {
        let cube = extrude(.roundedRectangle(width: 10, height: 10, cornerRadius: 0), from: 0, to: 10)
        let fromSTL = try MeshImporter.mesh(from: Data(MeshExporter.asciiSTL(cube).utf8), fileExtension: "stl")
        XCTAssertEqual(fromSTL.signedVolume, 1000, accuracy: 1e-6)
        let fromOBJ = try MeshImporter.mesh(from: Data(MeshExporter.obj(cube).utf8), fileExtension: "obj")
        XCTAssertEqual(fromOBJ.signedVolume, 1000, accuracy: 1e-6)
    }

    func testThreeMFIsZip() throws {
        let plug = try ParametricParts.roundPlug(holeDiameter: 20, settings: PlugSettings())
        let data = MeshExporter.threeMF(plug, name: "Bouchon <test>")
        XCTAssertEqual(Array(data.prefix(4)), [0x50, 0x4B, 0x03, 0x04])
        XCTAssertEqual(Array(data.suffix(22).prefix(4)), [0x50, 0x4B, 0x05, 0x06])
    }

    func testCRC32KnownValue() {
        XCTAssertEqual(CRC32.checksum(Data("123456789".utf8)), 0xCBF43926)
    }
}

/// Générateur pseudo-aléatoire reproductible pour les tests.
struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
    mutating func next(in range: ClosedRange<Double>) -> Double {
        let u = Double(next() >> 11) / Double(1 << 53)
        return range.lowerBound + u * (range.upperBound - range.lowerBound)
    }
}
