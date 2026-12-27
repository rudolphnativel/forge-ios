import XCTest
@testable import GeometryKit

final class BuildingTests: XCTestCase {
    private func sample() -> Building {
        Building(rooms: [
            .rectangle(name: "Séjour", level: 0, length: 6000, width: 4250),
            .rectangle(name: "Cuisine", level: 0, x: 6200, length: 3000, width: 4250),
            .rectangle(name: "Chambre", level: 1, length: 4000, width: 3500),
        ])
    }

    func testThreeRoomsOnTwoLevels() {
        let b = sample()
        XCTAssertEqual(b.levels, [0, 1])
        XCTAssertEqual(b.rooms(on: 0).count, 2)
        XCTAssertEqual(Building.levelName(1), "1er étage")
    }

    func testFloorAreaAndThresholds() {
        let b = sample()
        XCTAssertEqual(b.floorArea(level: 0), 25.5 + 12.75, accuracy: 1e-6)
        XCTAssertEqual(b.totalFloorArea, 38.25 + 14, accuracy: 1e-6)
        XCTAssertEqual(AreaStatus.of(squareMeters: 128), .normal)
        XCTAssertEqual(AreaStatus.of(squareMeters: 145), .nearLimit)
        XCTAssertEqual(AreaStatus.of(squareMeters: 151), .overLimit)
        var low = b
        low.rooms[2].height = 1500
        XCTAssertEqual(low.floorArea(level: 1), 0, accuracy: 1e-9)
    }

    func testMeasuredDimensionWinsAndGapIsFlagged() {
        var b = sample()
        let id = "\(b.rooms[0].id).largeur"
        XCTAssertFalse(b.dimensions.first { $0.id == id }!.isMeasured)
        b.confirm(id, value: 4370)
        let d = b.dimensions.first { $0.id == id }!
        XCTAssertTrue(d.isMeasured)
        XCTAssertTrue(d.isSuspicious, "12 cm d'écart")
        XCTAssertEqual(b.rooms[0].outline.size.y, 4370, accuracy: 1e-6)
        XCTAssertEqual(b.confirmedCount, 1)
    }

    func testPlanIsAtScale() {
        let svg = sample().planSVG(level: 0, scale: 100)
        XCTAssertTrue(svg.contains("Séjour"))
        XCTAssertTrue(svg.contains("4,25"))
        XCTAssertTrue(svg.contains("1/100"))
        // Largeur du dessin : (6 + 0,2 + 3 + 2 × 0,2 m) / 100 + 2 × 15 mm de marge.
        XCTAssertTrue(svg.contains("width=\"126.00mm\""), svg.prefix(200).description)
    }

    func testModelFitsPlateAndWallsAreThickened() {
        let house = Building(rooms: [.rectangle(name: "Maison", level: 0, length: 10000, width: 12000, height: 2500)])
        let m = house.model(level: 0, scale: 100)
        XCTAssertEqual(m.size.x, 100 + 2 * 2, accuracy: 0.01)
        XCTAssertEqual(m.size.y, 120 + 2 * 2, accuracy: 0.01)
        XCTAssertEqual(m.size.z, 1.5 + 25, accuracy: 0.02)
        XCTAssertTrue(house.wallsThickened(scale: 200))
        XCTAssertFalse(house.wallsThickened(scale: 100))
        XCTAssertFalse(house.roof(scale: 100).isEmpty)
    }
}

final class BuildingScanTests: XCTestCase {
    func testHullOfWallEnds() {
        let hull = Building.convexHull([Vec2(0, 0), Vec2(4000, 0), Vec2(4000, 3000), Vec2(0, 3000), Vec2(2000, 1500), Vec2(4000, 0)])
        XCTAssertEqual(hull.count, 4)
        XCTAssertEqual(hull.area, 12_000_000, accuracy: 1)
    }

    func testOpeningSnapsToNearestWall() {
        let room = Room.rectangle(name: "Chambre", level: 0, length: 4000, width: 3000)
        let o = Building.opening(.door, center: Vec2(1000, 40), width: 900, height: 2040, sill: 0, in: room.outline)
        XCTAssertEqual(o?.wall, 0)
        XCTAssertEqual(o?.offset ?? 0, 550, accuracy: 1e-6)
    }
}
