import Foundation
import Testing
@testable import GeometryKit

@Suite("Niveaux empilés et marge (F-86, F-100)")
struct LevelsTests {
    @Test func stairsStackLevels() throws {
        var ground = Room.rectangle(name: "Entrée", level: 0, length: 4000, width: 3000)
        ground.fixtures = [Fixture(kind: .stairs, center: Vec2(1000, 1500), rotation: 0, width: 900, depth: 3000, height: 2700)]
        // L'étage relevé dans un autre repère : tourné de 90°, déplacé.
        var up = Room.rectangle(name: "Palier", level: 1, length: 4000, width: 3000)
        up.fixtures = [Fixture(kind: .stairs, center: Vec2(1000, 1500), rotation: 0, width: 900, depth: 3000, height: 2700)]
        up = up.rotated(by: 90, around: .zero).translated(by: Vec2(5000, -2000))
        var b = Building(rooms: [ground, up])
        let p = try #require(b.stairsPlacement(level: 1))
        #expect(p.residual == 0 && !p.byHand)
        b.applyPlacement(p, level: 1)
        let stairs = b.rooms(on: 1)[0].fixtures![0]
        #expect(abs(stairs.center.x - 1000) < 1e-6 && abs(stairs.center.y - 1500) < 1e-6)
        let bb = b.rooms(on: 1)[0].outline.bounds
        #expect(abs(bb.min.x) < 1e-6 && abs(bb.max.x - 4000) < 1e-6 && abs(bb.max.y - 3000) < 1e-6)
    }

    @Test func noStairsNoPlacement() {
        let b = Building(rooms: [.rectangle(name: "A", level: 0, length: 3000, width: 3000), .rectangle(name: "B", level: 1, length: 3000, width: 3000)])
        #expect(b.stairsPlacement(level: 1) == nil)
    }

    @Test func marginNearThreshold() {
        // 148 m² en une salle de 14,8 × 10 m : marge 0,15 × (10 + 14,8) = 3,72 m² → chevauche 150.
        var b = Building(rooms: [.rectangle(name: "Grand", level: 0, length: 14800, width: 10000)])
        var m = b.floorMargin()
        #expect(abs(m.total - 148) < 1e-6 && abs(m.margin - 3.72) < 1e-6 && m.warning != nil && m.toMeasure.count == 2)
        let id = b.rooms[0].id
        b.measured["\(id).longueur"] = 14800; b.measured["\(id).largeur"] = 10000
        m = b.floorMargin()
        #expect(m.margin == 0 && m.warning == nil)
    }
}
