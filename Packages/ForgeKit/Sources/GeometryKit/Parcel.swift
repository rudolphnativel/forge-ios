import Foundation

/// Parcelle cadastrale (F-53), lue sur les services publics de l'IGN (Géoplateforme).
/// Le cadastre n'est pas une limite garantie : seul un géomètre la fixe.
public struct Parcel: Codable, Sendable, Equatable {
    /// Identifiant national, ex. « 75102000AB0048 ».
    public var id: String
    public var section: String
    public var number: String
    /// Surface déclarée au cadastre (m²).
    public var declaredArea: Double
    /// Contour en millimètres, autour du point de l'adresse (x vers l'est, y vers le nord).
    public var outline: Contour

    public init(id: String, section: String, number: String, declaredArea: Double, outline: Contour) {
        self.id = id; self.section = section; self.number = number; self.declaredArea = declaredArea; self.outline = outline
    }

    /// Longueur de chaque limite (mm).
    public var sides: [Double] {
        let p = outline.points
        return p.indices.map { (p[($0 + 1) % p.count] - p[$0]).length }
    }
}

/// Adresse trouvée par le service de géocodage.
public struct GeocodedAddress: Codable, Sendable, Equatable {
    public var label: String
    public var longitude: Double
    public var latitude: Double
}

public enum Cadastre {
    public static let geocodeBase = "https://data.geopf.fr/geocodage/search"
    public static let wfsBase = "https://data.geopf.fr/wfs/ows"

    /// Adresse de géocodage pour une adresse saisie.
    public static func geocodeURL(_ address: String) -> URL? {
        var c = URLComponents(string: geocodeBase)
        c?.queryItems = [URLQueryItem(name: "q", value: address), URLQueryItem(name: "limit", value: "1")]
        return c?.url
    }

    /// Adresse WFS de la parcelle qui contient le point (WFS 2.0 en EPSG:4326 : latitude puis longitude).
    public static func parcelURL(longitude: Double, latitude: Double) -> URL? {
        var c = URLComponents(string: wfsBase)
        c?.queryItems = [
            URLQueryItem(name: "service", value: "WFS"), URLQueryItem(name: "version", value: "2.0.0"),
            URLQueryItem(name: "request", value: "GetFeature"),
            URLQueryItem(name: "typeNames", value: "CADASTRALPARCELS.PARCELLAIRE_EXPRESS:parcelle"),
            URLQueryItem(name: "outputFormat", value: "application/json"), URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "CQL_FILTER", value: "INTERSECTS(geom,POINT(\(latitude) \(longitude)))"),
        ]
        return c?.url
    }

    public static func parseAddress(_ data: Data) -> GeocodedAddress? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let f = (root["features"] as? [[String: Any]])?.first,
              let coords = (f["geometry"] as? [String: Any])?["coordinates"] as? [Double], coords.count >= 2,
              let props = f["properties"] as? [String: Any] else { return nil }
        return GeocodedAddress(label: props["label"] as? String ?? "", longitude: coords[0], latitude: coords[1])
    }

    /// Lit la première parcelle d'une réponse GeoJSON et la projette en millimètres autour de `origin`.
    public static func parseParcel(_ data: Data, origin: GeocodedAddress) -> Parcel? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let f = (root["features"] as? [[String: Any]])?.first,
              let geom = f["geometry"] as? [String: Any],
              let props = f["properties"] as? [String: Any] else { return nil }
        // Polygon : [[[lon, lat]]] ; MultiPolygon : [[[[lon, lat]]]] → premier anneau extérieur.
        var ring: [[Double]]?
        if geom["type"] as? String == "MultiPolygon" {
            ring = ((geom["coordinates"] as? [[[[Double]]]])?.first)?.first
        } else {
            ring = (geom["coordinates"] as? [[[Double]]])?.first
        }
        guard var pts = ring?.compactMap({ $0.count >= 2 ? project(lon: $0[0], lat: $0[1], origin: origin) : nil }),
              pts.count >= 4 else { return nil }
        if pts.first == pts.last { pts.removeLast() }
        return Parcel(id: props["idu"] as? String ?? "",
                      section: props["section"] as? String ?? "",
                      number: props["numero"] as? String ?? "",
                      declaredArea: (props["contenance"] as? Double) ?? Double(props["contenance"] as? Int ?? 0),
                      outline: Contour(pts).counterClockwise)
    }

    /// Projection locale (équirectangulaire) : précise au centimètre sur une parcelle.
    static func project(lon: Double, lat: Double, origin: GeocodedAddress) -> Vec2 {
        let r = 6_371_008.8 * 1000 // rayon moyen de la Terre, en mm
        let k = Double.pi / 180
        return Vec2((lon - origin.longitude) * k * r * cos(origin.latitude * k), (lat - origin.latitude) * k * r)
    }
}
