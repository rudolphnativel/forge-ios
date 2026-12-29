import Foundation
import Testing
@testable import GeometryKit

@Suite("Fenêtre oubliée et éléments fixes (F-90, F-91)")
struct RoomEditsTests {
    @Test func forgottenWindowWithRevealThickensWall() {
        var r = Room.rectangle(name: "Salon", level: 0, length: 5000, width: 4000)
        let walls = (0..<4).map { _ in Wall(thickness: 200) }
        r.addOpening(.window, wall: 0, offset: 1500, width: 1000, height: 1200, sill: 900, reveal: 980, defaultWalls: walls)
        #expect(r.openings.count == 1 && r.openings[0].addedByHand == true && r.openings[0].reveal == 980)
        #expect(r.walls?[0].thickness == 980 && r.walls?[0].thicknessOrigin == .estimated)
        #expect(r.walls?[1].thickness == 200)
    }

    @Test func openingClampedToWall() {
        var r = Room.rectangle(name: "A", level: 0, length: 3000, width: 3000)
        r.addOpening(.door, wall: 1, offset: 2800, width: 900, height: 2100, sill: 500, reveal: nil, defaultWalls: [])
        #expect(r.openings[0].offset == 2100 && r.openings[0].sill == 0)
    }

    @Test func nicheGoesIntoWall() throws {
        let r = Room.rectangle(name: "Salon", level: 0, length: 5000, width: 4000)
        // Mur 0 : de (0,0) à (5000,0), intérieur vers +y.
        let niche = try #require(r.fixture(.niche, wall: 0, along: 1000, width: 600, depth: 300, height: 800, bottom: 900))
        #expect(abs(niche.center.x - 1300) < 1e-9 && abs(niche.center.y + 150) < 1e-9)
        let stove = try #require(r.fixture(.chimneyBreast, wall: 0, along: 2000, width: 1400, depth: 500, height: 2500))
        #expect(abs(stove.center.y - 250) < 1e-9 && stove.confirmed && !stove.recognized)
        #expect(r.nicheWarning(niche, wallThickness: 200) != nil && r.nicheWarning(niche, wallThickness: 980) == nil)
    }
}

@Suite("La niche devient une pièce (F-102)")
struct HousePieceTests {
    @Test func nicheShelfFitsWithClearance() throws {
        let small = Fixture(kind: .niche, center: .zero, width: 200, depth: 150, height: 300)
        let shelf = try #require(HousePiece.shelf(for: small))
        #expect(shelf.elements[0].width == 196 && shelf.elements[0].length == 148 && shelf.elements[0].height == 18)
        #expect(!(try shelf.build()).isEmpty)
        let niche = Fixture(kind: .niche, center: .zero, width: 600, depth: 300, height: 800)
        let part = try #require(HousePiece.shelf(for: niche))
        #expect(part.name.hasPrefix("Taquets") && HousePiece.board(for: niche)! == (596, 298))
        #expect(HousePiece.shelf(for: Fixture(kind: .stairs, center: .zero, width: 900, depth: 3000, height: 2700)) == nil)
        #expect(!(try part.build()).isEmpty)
    }
}

@Suite("Maquette percée (F-32)")
struct ModelOpeningsTests {
    @Test func windowIsCutThroughWall() {
        var r = Room.rectangle(name: "Salon", level: 0, length: 5000, width: 4000)
        r.openings = [Opening(kind: .window, wall: 0, offset: 1500, width: 1200, height: 1200, sill: 900)]
        let b = Building(rooms: [r])
        let plain = b.model(level: 0, scale: 100, openings: false)
        let cut = b.model(level: 0, scale: 100)
        #expect(!cut.isEmpty && cut.triangles.count != plain.triangles.count)
        #expect(b.openingCuts(r, scale: 100, floor: 1.5).count == 1)
    }
}

@Suite("Porche ou garage (F-33, F-96)")
struct AnnexTests {
    @Test func garageCountsByFootprint() throws {
        var b = Building(rooms: [.rectangle(name: "Séjour", level: 0, length: 8000, width: 6000)])
        let added = b.addExtension("garage de 25 m²")
        let g = try #require(added)
        #expect(g.usage == .garage && g.isProject)
        #expect(b.createdArea == 0 && b.createdFootprint > 25)
        let a = PermitRules.advice(for: WorkQuestions(kind: .extensionOrPorch, protectedSector: false,
                                                      createdArea: b.createdForThresholds, totalAfter: 48, urbanZone: false))
        #expect(a.kind == .buildingPermit)
        #expect(abs(b.surfaces.totalFloorArea / 1e6 - 48) < 0.01)
    }

    @Test func smallPorchIsDeclaration() throws {
        var b = Building(rooms: [.rectangle(name: "Séjour", level: 0, length: 8000, width: 6000)])
        let added = b.addExtension("porche de 4 m²")
        #expect(added != nil)
        let a = PermitRules.advice(for: WorkQuestions(kind: .extensionOrPorch, protectedSector: false,
                                                      createdArea: b.createdForThresholds, totalAfter: 48, urbanZone: false))
        #expect(a.kind == .declaration)
    }
}
