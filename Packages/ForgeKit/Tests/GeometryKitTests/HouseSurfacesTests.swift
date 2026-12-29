import XCTest
@testable import GeometryKit

/// Maison relevée (F-85, F-89, F-108) : murs un par un, cloisons déduites, deux surfaces.
final class HouseSurfacesTests: XCTestCase {
    /// Deux salles de 4 × 3 m côte à côte, séparées par une cloison de 10 cm.
    private func twoRooms(gap: Double = 100) -> Building {
        var b = Building(wallThickness: 500)
        b.rooms.append(.rectangle(name: "Salon", level: 0, x: 0, y: 0, length: 4000, width: 3000))
        b.rooms.append(.rectangle(name: "Cuisine", level: 0, x: 4000 + gap, y: 0, length: 4000, width: 3000))
        b.deduceWalls()
        return b
    }

    func testPartitionThicknessIsDeducedBetweenNeighbours() {
        let b = twoRooms(gap: 100)
        let salon = b.walls(of: b.rooms[0])
        // Côté droit du salon (x = 4000) : la cloison de 10 cm, « calculée ».
        let partitions = salon.filter { $0.kind == .partition }
        XCTAssertEqual(partitions.count, 1)
        XCTAssertEqual(partitions[0].thickness, 100, accuracy: 1e-6)
        XCTAssertEqual(partitions[0].thicknessOrigin, .computed)
        XCTAssertEqual(partitions[0].thicknessClass, .thin)
        // Les trois autres murs restent extérieurs, à l'épaisseur par défaut (50 cm, « estimée »).
        XCTAssertEqual(salon.filter { $0.kind == .facade }.count, 3)
        XCTAssertEqual(b.walls(of: b.rooms[1]).filter { $0.kind == .partition }.count, 1)
    }

    func testThickWallBetweenRoomsIsKept() {
        let b = twoRooms(gap: 980)
        let w = b.walls(of: b.rooms[0]).first { $0.kind == .partition }
        XCTAssertEqual(w?.thickness ?? 0, 980, accuracy: 1e-6)
        XCTAssertEqual(w?.thicknessClass, .thick)
    }

    func testTouchingRoomsGetEstimatedTenCentimetrePartition() {
        let b = twoRooms(gap: 0)
        let w = b.walls(of: b.rooms[0]).first { $0.kind == .partition }
        XCTAssertEqual(w?.thickness ?? 0, 100, accuracy: 1e-6)
        XCTAssertEqual(w?.thicknessOrigin, .estimated)
    }

    func testMeasuredThicknessIsNeverReplaced() {
        var b = twoRooms(gap: 100)
        let k = b.rooms[0].walls!.firstIndex { $0.kind == .partition }!
        b.rooms[0].walls![k] = Wall(kind: .partition, thickness: 120, thicknessOrigin: .measured)
        b.deduceWalls()
        XCTAssertEqual(b.rooms[0].walls![k].thickness, 120, accuracy: 1e-6)
        XCTAssertEqual(b.rooms[0].walls![k].thicknessOrigin, .measured)
    }

    func testFootprintCountsOuterWallsAndHalfPartitions() {
        let b = twoRooms(gap: 100)
        let s = b.surfaces
        // Plancher : 2 × 12 m².
        XCTAssertEqual(s.totalFloorArea, 24_000_000, accuracy: 1)
        // Emprise : (4 + 0,5 + 0,05) × (3 + 1) × 2 = 36,4 m².
        XCTAssertEqual(s.footprint, 2 * 4550 * 4000, accuracy: 1)
        XCTAssertEqual(SurfaceReport.m2(s.footprint), "36,4 m²")
    }

    func testLowRoomsAndGaragesLeaveFloorArea() {
        var b = Building()
        var attic = Room.rectangle(name: "Grenier", level: 1, length: 4000, width: 3000, height: 1700)
        attic.usage = .atticSpace
        var garage = Room.rectangle(name: "Garage", level: 0, x: 10_000, length: 6000, width: 3000)
        garage.usage = .garage
        b.rooms = [attic, garage, .rectangle(name: "Salon", level: 0, length: 5000, width: 4000)]
        let s = b.surfaces
        XCTAssertEqual(s.totalFloorArea, 20_000_000, accuracy: 1)
        XCTAssertEqual(s.perRoom.first { $0.name == "Garage" }?.removed.first?.reason, .parking)
        XCTAssertEqual(s.perRoom.first { $0.name == "Grenier" }?.removed.first?.reason, .lowHeight)
        // Le garage compte dans l'emprise au sol, pas dans la surface de plancher.
        XCTAssertGreaterThan(s.footprint, 38_000_000)
    }

    func testLShapedRoomKeepsItsArea() {
        // Un L de 6 × 4 m amputé d'un carré de 2 × 2 m : 20 m², pas 24.
        let l = Contour([Vec2(0, 0), Vec2(6000, 0), Vec2(6000, 2000), Vec2(4000, 2000), Vec2(4000, 4000), Vec2(0, 4000)])
        var b = Building(wallThickness: 200)
        b.rooms = [Room(name: "Séjour", level: 0, outline: l)]
        XCTAssertEqual(b.surfaces.totalFloorArea, 20_000_000, accuracy: 1)
        // Emprise : le L décalé de 20 cm sur chaque côté.
        let outer = b.outer(b.rooms[0])
        XCTAssertEqual(outer.points.count, 6)
        XCTAssertEqual(outer.area, 6400.0 * 4400 - 2000.0 * 2000, accuracy: 1)
    }

    func testOffsetEdgesWithDifferentThicknesses() {
        let square = Contour([Vec2(0, 0), Vec2(1000, 0), Vec2(1000, 1000), Vec2(0, 1000)])
        let o = square.offsetEdges([100, 0, 0, 0])
        XCTAssertEqual(o.area, 1000.0 * 1100, accuracy: 1e-6)
        // Même contour donné dans l'autre sens : les distances suivent les côtés.
        let cw = Contour(square.points.reversed())
        // Côté 0 du contour inversé = (0,1000)→(1000,1000)… les valeurs se réordonnent seules.
        XCTAssertEqual(cw.offsetEdges([0, 0, 100, 0]).area, 1000.0 * 1100, accuracy: 1e-6)
    }

    func testOldBuildingsStillDecode() throws {
        // Une maison enregistrée avant le 29/12 : une seule épaisseur, ni murs ni identifiant.
        let json = """
        {"name":"Ma maison","rooms":[{"id":"6F1C2C2E-0000-4000-8000-000000000001","name":"Salon","level":0,
        "outline":{"points":[{"x":0,"y":0},{"x":4000,"y":0},{"x":4000,"y":3000},{"x":0,"y":3000}]},
        "height":2500,"openings":[{"kind":"window","wall":0,"offset":1000,"width":1200,"height":1300,"sill":900}]}],
        "wallThickness":450,"measured":{}}
        """
        var b = try JSONDecoder().decode(Building.self, from: Data(json.utf8))
        XCTAssertEqual(b.rooms[0].openings[0].kind, .window)
        XCTAssertNil(b.rooms[0].walls)
        XCTAssertEqual(b.walls(of: b.rooms[0]).first?.thickness ?? 0, 450, accuracy: 1e-6)
        let id = b.id
        XCTAssertEqual(b.id, id)
        let again = try JSONDecoder().decode(Building.self, from: JSONEncoder().encode(b))
        XCTAssertEqual(again.existingID, id)
    }
}
