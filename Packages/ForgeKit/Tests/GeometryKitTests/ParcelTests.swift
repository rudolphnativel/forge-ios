import XCTest
@testable import GeometryKit

final class ParcelTests: XCTestCase {
    let address = #"{"type":"FeatureCollection","features":[{"type":"Feature","geometry":{"type":"Point","coordinates":[2.33115,48.868989]},"properties":{"label":"10 Rue de la Paix 75002 Paris"}}]}"#
    let parcel = #"{"type":"FeatureCollection","features":[{"type":"Feature","geometry":{"type":"MultiPolygon","coordinates":[[[[2.33106032,48.86891494],[2.33164668,48.8686583],[2.33186944,48.86856251],[2.33179271,48.86848626],[2.33170804,48.86840233],[2.33128949,48.86858535],[2.33090164,48.86875604],[2.33106032,48.86891494]]]]},"properties":{"numero":"0048","section":"AB","idu":"75102000AB0048","contenance":1510}}]}"#

    func testAddressAndParcelAreRead() throws {
        let a = try XCTUnwrap(Cadastre.parseAddress(Data(address.utf8)))
        XCTAssertEqual(a.label, "10 Rue de la Paix 75002 Paris")
        let p = try XCTUnwrap(Cadastre.parseParcel(Data(parcel.utf8), origin: a))
        XCTAssertEqual(p.id, "75102000AB0048")
        XCTAssertEqual(p.outline.count, 7)
        // La surface calculée tombe à quelques % de la contenance cadastrale.
        XCTAssertEqual(p.outline.area / 1e6, 1510, accuracy: 1510 * 0.05)
    }

    func testURLsPutLatitudeFirst() {
        let u = Cadastre.parcelURL(longitude: 2.33, latitude: 48.86)!.absoluteString
        XCTAssertTrue(u.contains("POINT(48.86%202.33)"), u)
        XCTAssertNotNil(Cadastre.geocodeURL("10 rue de la Paix, Paris"))
    }
}
