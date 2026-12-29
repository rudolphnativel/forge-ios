import Foundation
import Testing
@testable import GeometryKit

@Suite("Façade et salles (v0.030)")
struct FacadeTests {
    @Test func homographyMapsCorners() throws {
        let photo = [Vec2(120, 80), Vec2(900, 140), Vec2(880, 700), Vec2(140, 760)]
        let h = try #require(Homography(from: photo, to: [Vec2(0, 0), Vec2(1, 0), Vec2(1, 1), Vec2(0, 1)]))
        for (p, q) in zip(photo, [Vec2(0, 0), Vec2(1, 0), Vec2(1, 1), Vec2(0, 1)]) {
            let r = h.apply(p)
            #expect(abs(r.x - q.x) < 1e-9 && abs(r.y - q.y) < 1e-9)
        }
        // Aller-retour.
        let back = try #require(Homography(from: [Vec2(0, 0), Vec2(1, 0), Vec2(1, 1), Vec2(0, 1)], to: photo))
        let m = back.apply(h.apply(Vec2(500, 400)))
        #expect(abs(m.x - 500) < 1e-6 && abs(m.y - 400) < 1e-6)
    }

    @Test func alignedPointsGiveNothing() {
        #expect(Homography(from: [Vec2(0, 0), Vec2(1, 0), Vec2(2, 0), Vec2(3, 0)], to: [Vec2(0, 0), Vec2(1, 0), Vec2(1, 1), Vec2(0, 1)]) == nil)
    }

    @Test func doorGivesScale() throws {
        // Façade de 8 m × 6 m ; porte de 0,90 × 2,15 m posée à 3 m du bord gauche.
        var f = Facade(photo: "f.jpg", photoSize: Vec2(1000, 800))
        f.reference = FacadeMark(kind: .door, a: Vec2(3000.0 / 8000, 1 - 2150.0 / 6000), b: Vec2(3900.0 / 8000, 1))
        f.doorWidth = 900; f.doorHeight = 2150
        let s = try #require(f.size)
        #expect(abs(s.x - 8000) < 0.5 && abs(s.y - 6000) < 0.5)
        let window = FacadeMark(kind: .window, a: Vec2(0.1, 0.2), b: Vec2(0.25, 0.4))
        let m = try #require(f.measure(window))
        #expect(abs(m.width - 1200) < 0.5 && abs(m.height - 1200) < 0.5 && abs(m.heightAboveGround - 3600) < 0.5)
        let eaves = FacadeMark(kind: .eaves, a: Vec2(0, 0.1), b: Vec2(1, 0.1))
        #expect(abs((f.measure(eaves)?.heightAboveGround ?? 0) - 5400) < 0.5)
    }

    @Test func deleteThenUndoRestoresRoom() {
        var b = Building(rooms: [.rectangle(name: "Salon", level: 0, length: 5000, width: 4000)])
        let id = b.rooms[0].id
        b.measured["\(id).longueur"] = 5020
        let t = b.deleteRoom(id)
        #expect(b.rooms.isEmpty && b.trash.count == 1 && t?.room.name == "Salon")
        b.restoreRoom(id)
        #expect(b.rooms.first?.id == id && b.trash.isEmpty && b.measured["\(id).longueur"] == 5020)
    }

    @Test func trashPurgedAfter30Days() throws {
        var b = Building(rooms: [.rectangle(name: "A", level: 0, length: 3000, width: 3000)])
        let now = Date()
        b.deleteRoom(b.rooms[0].id, now: now.addingTimeInterval(-31 * 86_400))
        b.purgeTrash(now: now)
        #expect(b.trash.isEmpty)
        let data = try JSONEncoder().encode(b)
        #expect(try JSONDecoder().decode(Building.self, from: data).trash.isEmpty)
    }

    @Test func rescanKeepsNameAndFlagsContradiction() {
        var b = Building(rooms: [.rectangle(name: "Cuisine", level: 0, length: 4000, width: 3000)])
        let old = b.rooms[0]
        b.measured["\(old.id).longueur"] = 4000
        let new = Room.rectangle(name: "Salle", level: 0, length: 4200, width: 3000)
        let c = RoomComparison(old: old, new: new, measured: b.measured)
        #expect(c.contradicted == ["Longueur"])
        b.replaceRoom(old.id, with: new)
        #expect(b.rooms[0].id == old.id && b.rooms[0].name == "Cuisine" && b.measured["\(old.id).longueur"] == 4000)
    }
}

@Suite("Nouveau relevé posé sur l'ancien")
struct RescanAlignTests {
    @Test func rotatedRescanLandsOnOldRoom() {
        let old = Room(name: "L", level: 0, outline: Contour([Vec2(1000, 1000), Vec2(5000, 1000), Vec2(5000, 3000), Vec2(3000, 3000), Vec2(3000, 5000), Vec2(1000, 5000)]))
        // Même salle relevée dans un autre repère : tournée de 37°, déplacée.
        let new = old.rotated(by: 37, around: Vec2(0, 0)).translated(by: Vec2(-8000, 2500))
        let back = new.aligned(onto: old)
        for p in old.outline.points {
            let d = back.outline.points.map { ($0 - p).length }.min() ?? .infinity
            #expect(d < 1)
        }
    }
}

@Suite("Formalité par projet (F-106) et porte posée (F-103)")
struct WorkPermitTests {
    @Test func streetDoorNeedsDeclaration() {
        let a = PermitRules.advice(for: WorkQuestions(kind: .doorOrWindow, visibleFromStreet: true, protectedSector: false))
        #expect(a.kind == .declaration && a.documents == ["DPC1", "DPC4", "DPC5", "DPC6", "DPC7", "DPC8"] && a.form == "cerfa 16702*03")
        #expect(!a.needsArchitectOfFrance)
    }

    @Test func protectedDoorAddsNoticeAndTwoMonths() {
        let a = PermitRules.advice(for: WorkQuestions(kind: .doorOrWindow, protectedSector: true))
        #expect(a.documents.contains("DPC11") && a.needsArchitectOfFrance && a.delay?.hasPrefix("2 mois") == true)
    }

    @Test func identicalDoorNeedsNothing() {
        let a = PermitRules.advice(for: WorkQuestions(kind: .doorOrWindow, identical: true, protectedSector: false))
        #expect(a.kind == .none && a.documents.isEmpty && a.source.contains("F31473"))
    }

    @Test func dormersAddSitePlan() {
        let a = PermitRules.advice(for: WorkQuestions(kind: .roof, protectedSector: true))
        #expect(a.documents.contains("DPC2") && a.kind == .declaration)
    }

    @Test func doorFitWarning() {
        var r = OpeningReplacement(productPhoto: "p.jpg", productPhotoSize: Vec2(800, 1200))
        r.width = 900; r.height = 2150
        #expect(r.fitWarning(bayWidth: 850, bayHeight: 2050) == "Ta porte fait 90 × 215, la baie 85 × 205 : vérifie avec le magasin avant de déposer.")
        #expect(r.fitWarning(bayWidth: 890, bayHeight: 2140) == nil)
        #expect(!r.isIdentical)
    }

    @Test func bayCornersFollowPhoto() throws {
        var f = Facade(photo: "f.jpg", photoSize: Vec2(1000, 800), corners: [Vec2(100, 100), Vec2(900, 100), Vec2(900, 700), Vec2(100, 700)])
        f.reference = FacadeMark(kind: .door, a: Vec2(0.5, 0.5), b: Vec2(0.75, 1))
        let c = try #require(f.bayCornersOnPhoto)
        #expect(abs(c[0].x - 500) < 1e-6 && abs(c[0].y - 400) < 1e-6 && abs(c[2].x - 700) < 1e-6 && abs(c[2].y - 700) < 1e-6)
    }
}
