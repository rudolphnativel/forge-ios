import Foundation
import Testing
@testable import GeometryKit

@Suite("Lucarnes, règles du PLU et vues (F-104, F-105, F-107)")
struct RoofTests {
    @Test func widerThanTallIsRed() throws {
        var roof = RoofSide(rule: PLURule())
        let d = Dormer(axisX: 3000, width: 1200, height: 1100, bayBelowAxis: 3080)
        roof.dormers = [d]
        let r = roof.results(for: d)
        #expect(r.first { $0.check == .tallerThanWide }?.message == "Ne respecte pas : plus large que haute (120 × 110 cm)")
        #expect(r.first { $0.check == .alignedOnBayBelow }?.message == "Ne respecte pas : 8 cm d'écart avec l'axe de la baie du dessous")
    }

    @Test func alignedAndTallerIsGreen() {
        var roof = RoofSide(rule: PLURule())
        let d = Dormer(axisX: 3000, width: 900, height: 1200, bayBelowAxis: 3020)
        roof.dormers = [d]
        #expect(roof.results(for: d).allSatisfy { $0.state == .respected })
    }

    @Test func noBayBelowIsNotCheckable() {
        var roof = RoofSide(rule: PLURule())
        let d = Dormer(axisX: 3000)
        roof.dormers = [d]
        #expect(roof.results(for: d).first?.state == .notCheckable)
    }

    @Test func spacingCountAndHalfRoof() {
        var rule = PLURule(checks: [.minSpacing, .maxCount, .halfRoof])
        rule.minSpacing = 1500; rule.maxCount = 1
        var roof = RoofSide(length: 4000, rule: rule)
        let a = Dormer(axisX: 1000, width: 1000), b = Dormer(axisX: 2800, width: 1200)
        roof.dormers = [a, b]
        let r = roof.results(for: a)
        #expect(r[0].message == "Ne respecte pas : 70 cm entre lucarnes, au moins 150 cm")
        #expect(r[1].state == .notRespected)
        #expect(r[2].message == "Ne respecte pas : 220 cm de lucarnes sur 400 cm de toit")
    }

    @Test func obliqueViewNearPartyWall() {
        var roof = RoofSide(length: 8000, partyLeft: true)
        roof.dormers = [Dormer(axisX: 850, width: 900)]
        #expect(roof.viewWarnings.first?.message == "À vérifier : vue sur le voisin. Vue oblique : 0,40 m, repère 0,60 m.")
        roof.partyLeft = false
        #expect(roof.viewWarnings.isEmpty)
    }

    @Test func createdAreaAndRidge() {
        // Pente 45°, jambette 30 cm : bande de 1,50 m dégagée sous 1,80 m ; lucarne de 90 cm → 1,35 m².
        let roof = RoofSide(pitch: 45, eavesHeight: 3000, atticFloor: 2700, depth: 7000)
        let d = Dormer(axisX: 2000, width: 900, height: 1200, sill: 900)
        #expect(abs(roof.createdFloorArea(d) - 1_350_000) < 1)
        #expect(abs(roof.ridgeHeight - 6500) < 1e-6)
        #expect(RoofSide(pitch: 70).pitchWarning != nil && roof.pitchWarning == nil)
    }

    @Test func roofSurvivesJSON() throws {
        var b = Building()
        b.roofSide = RoofSide(windows: [RoofWindow(axisX: 2000, alongSlope: 600)], dormers: [Dormer(axisX: 2000)], rule: PLURule(commune: "Janzé"))
        let back = try JSONDecoder().decode(Building.self, from: JSONEncoder().encode(b))
        #expect(back.roofSide == b.roofSide)
    }
}
