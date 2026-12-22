import XCTest
@testable import GeometryKit

final class TriplaneTests: XCTestCase {
    /// Triplan dont le canal 0 de chaque plan vaut sa première coordonnée et le canal 1 la seconde.
    private func rampTriplane(resolution r: Int = 9) throws -> Triplane {
        var v = [Float](repeating: 0, count: 3 * 2 * r * r)
        for k in 0..<3 { for row in 0..<r { for col in 0..<r {
            let x = -1 + 2 * Float(col) / Float(r - 1)
            let y = -1 + 2 * Float(row) / Float(r - 1)
            v[k * 2 * r * r + row * r + col] = x
            v[k * 2 * r * r + r * r + row * r + col] = y
        } } }
        return try Triplane(channels: 2, resolution: r, values: v)
    }

    func testSamplingFollowsAlignCorners() throws {
        let t = try rampTriplane()
        let p = Vec3(0.3, -0.55, 0.8)
        let f = t.features(at: [p])
        XCTAssertEqual(f.count, 6)
        // xy, xz, yz
        XCTAssertEqual(Double(f[0]), 0.3, accuracy: 1e-5); XCTAssertEqual(Double(f[1]), -0.55, accuracy: 1e-5)
        XCTAssertEqual(Double(f[2]), 0.3, accuracy: 1e-5); XCTAssertEqual(Double(f[3]), 0.8, accuracy: 1e-5)
        XCTAssertEqual(Double(f[4]), -0.55, accuracy: 1e-5); XCTAssertEqual(Double(f[5]), 0.8, accuracy: 1e-5)
        let corner = t.features(at: [Vec3(1, 1, -1)])
        XCTAssertEqual(corner[0], 1); XCTAssertEqual(corner[3], -1)
    }

    func testRejectsWrongSize() {
        XCTAssertThrowsError(try Triplane(channels: 2, resolution: 4, values: [0, 1]))
    }

    func testIsoSurfaceOfSphereIsClosedAndRightSize() {
        let n = 40, side = n + 1
        let step = 2.0 / Double(n)
        var values = [Float](repeating: 0, count: side * side * side)
        for k in 0..<side { for j in 0..<side { for i in 0..<side {
            let p = Vec3(-1 + Double(i) * step, -1 + Double(j) * step, -1 + Double(k) * step)
            values[(k * side + j) * side + i] = Float(20 * (0.6 - p.length) + 10)
        } } }
        let m = IsoSurface.extract(values: values, cells: n, origin: Vec3(-1, -1, -1), step: step, threshold: 10)
        XCTAssertTrue(m.isWatertight)
        XCTAssertEqual(m.signedVolume, 4.0 / 3 * .pi * 0.216, accuracy: 0.216 * 4.19 * 0.04)
    }

    func testReconstructionWithFakeDecoderGivesColoredClosedPart() throws {
        let t = try rampTriplane()
        var settings = NeuralFieldSettings()
        settings.resolution = 32
        settings.batchSize = 5000
        settings.threshold = 10
        // Faux décodeur : boule de rayon 0,5 (sortie brute, négative dehors), rouge en haut, bleu en bas.
        let painted = try NeuralField.reconstruct(triplane: t, settings: settings) { f, count in
            var out = [Float](repeating: 0, count: count * 4)
            for q in 0..<count {
                let x = f[q * 6], y = f[q * 6 + 1], z = f[q * 6 + 3]
                let r = (x * x + y * y + z * z).squareRoot() * 0.87
                out[q * 4] = 3.3 + 10 * (0.5 - r)
                out[q * 4 + 1] = z > 0 ? 5 : -5
                out[q * 4 + 3] = z > 0 ? -5 : 5
            }
            return out
        }
        XCTAssertTrue(painted.mesh.isWatertight)
        XCTAssertEqual(painted.triangleColors.count, painted.mesh.triangles.count)
        XCTAssertEqual(painted.mesh.size.x, 1.0, accuracy: 0.1)
        let reds = painted.triangleColors.filter { $0.r > 0.9 }.count
        XCTAssertGreaterThan(reds, painted.triangleColors.count / 3)
        XCTAssertLessThan(reds, painted.triangleColors.count * 2 / 3)
    }

    func testPointQueryVariantWithActivatedDensity() throws {
        var settings = NeuralFieldSettings()
        settings.resolution = 30
        // Densité déjà positive (TripoSR) : cube de demi-côté 0,4, couleur déjà entre 0 et 1.
        let painted = try NeuralField.reconstruct(settings: settings) { points in
            points.flatMap { p -> [Float] in
                let inside = max(abs(p.x), abs(p.y), abs(p.z)) < 0.4
                return [inside ? 50 : 0, 0.2, 0.6, 0.4]
            }
        }
        XCTAssertTrue(painted.mesh.isWatertight)
        XCTAssertEqual(painted.mesh.size.y, 0.8, accuracy: 0.08)
        XCTAssertEqual(painted.triangleColors.first?.g ?? 0, 0.6, accuracy: 1e-6)
    }

    func testSmallFloatersAreRemoved() {
        var m = cylinder(base: Vec3(0, 0, 0), axis: Vec3(0, 0, 1), diameter: 20, length: 20)
        m.append(cylinder(base: Vec3(50, 0, 0), axis: Vec3(0, 0, 1), diameter: 1, length: 1))
        let kept = m.welded().keepingLargeComponents(minimumShare: 0.02)
        XCTAssertLessThan(kept.size.x, 25)
    }
}
