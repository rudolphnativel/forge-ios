import Foundation
import XCTest
@testable import GeometryKit

final class GameAssetsTests: XCTestCase {
    /// Pavé fermé de min à max.
    private func box(_ lo: Vec3, _ hi: Vec3) -> Mesh {
        let c = Contour([Vec2(lo.x, lo.y), Vec2(hi.x, lo.y), Vec2(hi.x, hi.y), Vec2(lo.x, hi.y)])
        return extrude(c, from: lo.z, to: hi.z)
    }

    /// Silhouette humaine grossière en pose en T, 1 700 mm.
    private func person() -> Mesh {
        var m = box(Vec3(-150, -100, 900), Vec3(150, 100, 1450))       // tronc
        m.append(box(Vec3(-90, -90, 1450), Vec3(90, 90, 1700)))         // tête
        m.append(box(Vec3(-800, -50, 1300), Vec3(-150, 50, 1380)))      // bras droit
        m.append(box(Vec3(150, -50, 1300), Vec3(800, 50, 1380)))        // bras gauche
        m.append(box(Vec3(-140, -70, 0), Vec3(-30, 70, 900)))           // jambes
        m.append(box(Vec3(30, -70, 0), Vec3(140, 70, 900)))
        return m
    }

    func testHumanRigFindsHandsAndFeet() throws {
        let rig = try XCTUnwrap(AutoRig.humanoid(person()))
        let names = Dictionary(uniqueKeysWithValues: rig.joints.map { ($0.name, $0.position) })
        let finger = try XCTUnwrap(names["middle_end_l"])
        XCTAssertGreaterThan(finger.x, 700)
        XCTAssertEqual(rig.joints.filter { $0.name.hasSuffix("_end_r") && $0.name != "foot_end_r" }.count, 5)
        XCTAssertNotNil(names["jaw"])
        XCTAssertNotNil(names["eye_l"])
        XCTAssertEqual(try XCTUnwrap(names["foot_end_r"]).z, 0, accuracy: 1)
        XCTAssertNil(rig.joints[0].parent)
    }

    func testSkinWeightsAreNormalisedAndFollowTheArm() throws {
        let mesh = person()
        let rig = try XCTUnwrap(AutoRig.humanoid(mesh))
        let weights = rig.skinWeights(for: mesh)
        XCTAssertEqual(weights.count, mesh.vertices.count)
        for w in weights { XCTAssertEqual(w.weights.reduce(0, +), 1, accuracy: 1e-9) }
        let tip = try XCTUnwrap(mesh.vertices.indices.max { mesh.vertices[$0].x < mesh.vertices[$1].x })
        let main = weights[tip].joints[0]
        XCTAssertTrue(rig.joints[main].name.hasSuffix("_l"), rig.joints[main].name)
        XCTAssertFalse(rig.joints[main].name.hasPrefix("upper_arm"), rig.joints[main].name)
    }

    func testQuadrupedRigHasFourLegs() throws {
        var m = box(Vec3(-400, -120, 300), Vec3(400, 120, 550))         // corps
        m.append(box(Vec3(400, -80, 450), Vec3(600, 80, 700)))          // tête
        for x in [-350.0, 300] { for y in [-110.0, 50] { m.append(box(Vec3(x, y, 0), Vec3(x + 60, y + 60, 300))) } }
        let rig = try XCTUnwrap(AutoRig.quadruped(m))
        XCTAssertEqual(rig.joints.filter { $0.name.hasPrefix("paw_end") }.count, 4)
        let head = try XCTUnwrap(rig.joints.first { $0.name == "head_end" })
        XCTAssertGreaterThan(head.position.x, 500)
    }

    func testGLBIsWellFormed() throws {
        let mesh = person()
        let painted = PaintedMesh(mesh: mesh, color: RGB(1, 0.5, 0))
        let data = MeshExporter.glb(mesh, vertexColors: painted.vertexColors(), skeleton: AutoRig.humanoid(mesh))
        XCTAssertEqual(data.readLE(UInt32.self, at: 0), 0x4654_6C67)
        XCTAssertEqual(Int(data.readLE(UInt32.self, at: 8)), data.count)
        let jsonLength = Int(data.readLE(UInt32.self, at: 12))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data.subdata(in: 20..<(20 + jsonLength))) as? [String: Any])
        let binLength = Int(data.readLE(UInt32.self, at: 20 + jsonLength))
        XCTAssertEqual(20 + jsonLength + 8 + binLength, data.count)
        let accessors = try XCTUnwrap(json["accessors"] as? [[String: Any]])
        XCTAssertEqual(accessors.first?["count"] as? Int, mesh.vertices.count)
        XCTAssertEqual((json["skins"] as? [[String: Any]])?.count, 1)
        let attributes = try XCTUnwrap(((json["meshes"] as? [[String: Any]])?.first?["primitives"] as? [[String: Any]])?
            .first?["attributes"] as? [String: Int])
        XCTAssertEqual(Set(attributes.keys), ["POSITION", "NORMAL", "COLOR_0", "JOINTS_0", "WEIGHTS_0"])
        // Positions en mètres, y vers le haut.
        let maxY = try XCTUnwrap((accessors[0]["max"] as? [Double])?[1])
        XCTAssertEqual(maxY, 1.7, accuracy: 1e-4)
    }

    func testSimplificationRespectsBudgetAndKeepsColors() {
        let sphere = cylinder(base: Vec3(0, 0, 0), axis: Vec3(0, 0, 1), diameter: 50, length: 80, segments: 400)
        let painted = PaintedMesh(mesh: sphere, color: RGB(0, 0, 1))
        let light = painted.simplified(targetTriangles: 300)
        XCTAssertLessThanOrEqual(light.mesh.triangles.count, 300)
        XCTAssertGreaterThan(light.mesh.triangles.count, 50)
        XCTAssertEqual(light.triangleColors.count, light.mesh.triangles.count)
        XCTAssertEqual(light.mesh.size.z, 80, accuracy: 10)
    }

    func testWalkClipSwingsLegsForwardAndKeepsQuaternionsUnit() throws {
        let rig = try XCTUnwrap(AutoRig.humanoid(person()))
        let clips = AnimationLibrary.clips(for: rig)
        XCTAssertEqual(clips.map(\.name), ["repos", "marche", "salut"])
        let walk = clips[1]
        let thigh = try XCTUnwrap(rig.index(of: "thigh_l"))
        let rotations = try XCTUnwrap(walk.rotations[thigh])
        XCTAssertEqual(rotations.count, walk.times.count)
        // Au quart du cycle, la jambe gauche part vers l'avant.
        let quarter = rotations[walk.times.count / 4]
        let leg = quarter.rotate(Vec3(0, 0, -1))
        XCTAssertGreaterThan(leg.dot(rig.forward), 0.2)
        for list in walk.rotations.values { for q in list {
            XCTAssertEqual(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w, 1, accuracy: 1e-9)
        } }
        // Au repos, les bras descendent le long du corps.
        let idle = clips[0]
        let upper = try XCTUnwrap(rig.index(of: "upper_arm_l"))
        let arm = try XCTUnwrap(idle.rotations[upper]?.first).rotate(Vec3(1, 0, 0))
        XCTAssertLessThan(arm.z, -0.8)
    }

    func testSceneWithDecorAndAnimatedCharactersIsWellFormed() throws {
        let floor = PaintedMesh(mesh: extrude(Contour([Vec2(-3000, -3000), Vec2(3000, -3000), Vec2(3000, 3000), Vec2(-3000, 3000)]),
                                                  from: -50, to: 0), color: RGB(0.5, 0.5, 0.5))
        let decor = SceneItem(name: "decor", mesh: floor.mesh, vertexColors: floor.vertexColors())
        let hero = SceneItem.character(name: "heros", painted: PaintedMesh(mesh: person(), color: RGB(1, 0.8, 0.6)), body: .human)
            .translated(by: Vec3(500, 0, 0))
        let data = MeshExporter.glbScene([decor, hero, hero.translated(by: Vec3(-1500, 0, 0))])
        let jsonLength = Int(data.readLE(UInt32.self, at: 12))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data.subdata(in: 20..<(20 + jsonLength))) as? [String: Any])
        XCTAssertEqual((json["meshes"] as? [Any])?.count, 3)
        XCTAssertEqual((json["skins"] as? [Any])?.count, 2)
        let animations = try XCTUnwrap(json["animations"] as? [[String: Any]])
        XCTAssertEqual(animations.compactMap { $0["name"] as? String }, ["repos", "marche", "salut"])
        let nodes = try XCTUnwrap(json["nodes"] as? [[String: Any]])
        for animation in animations {
            for channel in try XCTUnwrap(animation["channels"] as? [[String: Any]]) {
                let target = try XCTUnwrap(channel["target"] as? [String: Any])
                XCTAssertLessThan(try XCTUnwrap(target["node"] as? Int), nodes.count)
            }
        }
        XCTAssertEqual(Int(data.readLE(UInt32.self, at: 8)), data.count)
        if let path = ProcessInfo.processInfo.environment["GLB_OUT"] { try data.write(to: URL(fileURLWithPath: path)) }
    }
}
