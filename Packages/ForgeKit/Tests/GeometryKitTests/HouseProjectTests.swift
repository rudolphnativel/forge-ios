import XCTest
@testable import GeometryKit

final class HouseProjectTests: XCTestCase {
    func testDescriptionGivesProgram() {
        let p = HouseProgram.parse("Plain-pied, 3 chambres, garage, toit 2 pans")
        XCTAssertEqual(p.levels, 1)
        XCTAssertEqual(p.bedrooms, 3)
        XCTAssertTrue(p.garage)
        XCTAssertEqual(p.roof, .gable)
        let q = HouseProgram.parse("maison à étage, quatre chambres, deux salles de bain, toit plat, bureau")
        XCTAssertEqual(q.levels, 2)
        XCTAssertEqual(q.bedrooms, 4)
        XCTAssertEqual(q.bathrooms, 2)
        XCTAssertEqual(q.roof, .flat)
        XCTAssertTrue(q.office)
    }

    func testLayoutHasThreeBedroomsAndStairsOnTwoLevels() {
        let one = HouseProgram.parse("plain-pied, 3 chambres").layout()
        XCTAssertEqual(one.rooms.filter { $0.name.hasPrefix("Chambre") }.count, 3)
        XCTAssertEqual(one.levels, [0])
        let two = HouseProgram.parse("2 niveaux, 3 chambres").layout()
        XCTAssertEqual(two.levels, [0, 1])
        XCTAssertEqual(two.rooms.filter { $0.name == "Escalier" }.count, 2)
        // Pas de salles qui se chevauchent sur un niveau.
        for l in two.levels {
            let rs = two.rooms(on: l)
            for i in rs.indices { for j in rs.indices where j > i {
                let a = rs[i].outline.bounds, b = rs[j].outline.bounds
                XCTAssertFalse(a.min.x < b.max.x - 1 && b.min.x < a.max.x - 1 && a.min.y < b.max.y - 1 && b.min.y < a.max.y - 1, "\(rs[i].name) / \(rs[j].name)")
            } }
        }
    }

    func testExtensionAddsCreatedArea() {
        var b = Building(rooms: [.rectangle(name: "Séjour", level: 0, length: 8000, width: 6000)])
        let r = b.addExtension("une chambre de 12 m² côté jardin")
        XCTAssertEqual(r?.name, "Chambre")
        XCTAssertEqual(b.createdArea, 12, accuracy: 1e-6)
        XCTAssertEqual(b.totalFloorArea, 60, accuracy: 1e-6)
        XCTAssertGreaterThan(r!.outline.bounds.min.x, 8000)
        XCTAssertNil(b.addExtension("une chambre"))
    }

    func testPermitAdvice() {
        XCTAssertEqual(PermitRules.advice(newHouse: false, created: 12, totalAfter: 100, urbanZone: true).kind, .declaration)
        XCTAssertEqual(PermitRules.advice(newHouse: false, created: 30, totalAfter: 100, urbanZone: false).kind, .buildingPermit)
        XCTAssertEqual(PermitRules.advice(newHouse: false, created: 30, totalAfter: 100, urbanZone: true).kind, .declaration)
        let big = PermitRules.advice(newHouse: false, created: 30, totalAfter: 160, urbanZone: true)
        XCTAssertEqual(big.kind, .buildingPermit)
        XCTAssertTrue(big.architectRequired)
        XCTAssertEqual(PermitRules.advice(newHouse: false, created: 4, totalAfter: 90, urbanZone: nil).kind, .none)
        XCTAssertEqual(PermitRules.advice(newHouse: true, created: 120, totalAfter: 120, urbanZone: nil).kind, .buildingPermit)
        XCTAssertEqual(PermitRules.documents(for: .buildingPermit).first?.code, "PCMI1")
    }

    func testMissingNorthIsFlagged() {
        var b = Building(rooms: [.rectangle(name: "Séjour", level: 0, length: 8000, width: 6000)])
        XCTAssertTrue(PermitRules.formIssues(b).contains { $0.contains("nord") })
        b.north = 15
        XCTAssertFalse(PermitRules.formIssues(b).contains { $0.contains("nord") })
        XCTAssertTrue(b.planSVG(level: 0).contains(">N<"))
    }

    func testSitePlanNeedsParcel() {
        var b = Building(rooms: [.rectangle(name: "Séjour", level: 0, length: 8000, width: 6000)])
        XCTAssertNil(b.siteSVG())
        b.parcel = Parcel(id: "X", section: "AB", number: "12", declaredArea: 600,
                          outline: Contour([Vec2(0, 0), Vec2(30000, 0), Vec2(30000, 20000), Vec2(0, 20000)]))
        let svg = b.siteSVG(scale: 200)
        XCTAssertNotNil(svg)
        XCTAssertTrue(svg!.contains("Parcelle AB 12"))
        XCTAssertTrue(svg!.contains("30,00"))
    }
}
