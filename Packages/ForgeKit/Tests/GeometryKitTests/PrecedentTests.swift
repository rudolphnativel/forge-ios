import Foundation
import Testing
@testable import GeometryKit

@Suite("Les portes de la rue (R-24, R-26)")
struct PrecedentTests {
    @Test func noticeCitesRetainedOnly() {
        let list = [
            Precedent(place: .endOfStreet, streetNumber: "21", authorized: .unknown),
            Precedent(place: .opposite, streetNumber: "8", authorized: .yes, authorizedYear: 2021),
            Precedent(place: .nextDoor, streetNumber: "12 bis", authorized: .no),
        ]
        let s = PrecedentText.sentences(list)
        #expect(s == [
            "Menuiserie de même aspect au n° 8 de la rue (en face, autorisée en 2021).",
            "Menuiserie de même aspect au n° 21 de la rue (au bout de la rue, autorisation non vérifiée).",
            PrecedentText.warning,
        ])
        #expect(list[2].retained == false)
    }

    @Test func withoutNumberAndLikeness() {
        let p = Precedent(place: .nextDoor, authorized: .yes, likeness: "porte alu gris anthracite vitrée")
        #expect(PrecedentText.sentences([p]).first == "Menuiserie de même aspect (porte alu gris anthracite vitrée) chez la voisine (autorisée).")
        #expect(PrecedentText.sentences([]).isEmpty)
    }

    @Test func elsewhereWithNumberDropsPlace() {
        var c = DateComponents(); c.year = 2019; c.month = 3; c.day = 5
        let d = Calendar(identifier: .gregorian).date(from: c)!
        let p = Precedent(place: .elsewhere, streetNumber: "3", authorized: .yes, authorizedDate: d)
        #expect(PrecedentText.sentences([p]).first == "Menuiserie de même aspect au n° 3 de la rue (autorisée le 05/03/2019).")
    }

    @Test func numberRules() {
        #expect(Precedent.isValidNumber("12 bis") && Precedent.isValidNumber("7") && !Precedent.isValidNumber("rue") && !Precedent.isValidNumber(""))
    }

    @Test func doorDifferences() {
        var r = OpeningReplacement(productPhoto: "p.png", productPhotoSize: Vec2(10, 10), materialBefore: "Bois", materialAfter: "Aluminium", colorAfter: "gris anthracite")
        #expect(r.differences(colorBefore: "marron") == ["la matière change : Bois → Aluminium", "la couleur change : marron → gris anthracite"])
        r.materialAfter = "Bois"; r.colorAfter = "Gris  Anthracite"
        #expect(r.differences(colorBefore: "gris anthracite").isEmpty)
    }

    @Test func precedentsSurviveJSON() throws {
        var b = Building()
        b.precedents = [Precedent(place: .opposite, authorized: .no)]
        b.dossierPhotos = ["DPC7": "Photos/a.jpg"]
        let back = try JSONDecoder().decode(Building.self, from: JSONEncoder().encode(b))
        #expect(back.precedents.count == 1 && back.precedents[0].retained == false && back.dossierPhotos["DPC7"] == "Photos/a.jpg")
    }
}
