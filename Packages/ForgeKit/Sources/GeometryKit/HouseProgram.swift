import Foundation

/// Programme d'une maison (F-52) ou d'une extension (F-33) : ce que l'utilisateur décrit,
/// en cartes modifiables. La lecture par règles marche sans réseau ; l'assistant peut la compléter.
public struct HouseProgram: Codable, Sendable, Equatable {
    public enum Roof: String, Codable, Sendable, CaseIterable {
        case gable, hip, flat
        public var label: String {
            switch self { case .gable: "Toit 2 pans"; case .hip: "Toit 4 pans"; case .flat: "Toit plat" }
        }
    }

    public var levels: Int
    public var bedrooms: Int
    public var bathrooms: Int
    public var garage: Bool
    public var office: Bool
    public var roof: Roof

    public init(levels: Int = 1, bedrooms: Int = 3, bathrooms: Int = 1, garage: Bool = false, office: Bool = false, roof: Roof = .gable) {
        self.levels = min(max(levels, 1), 3); self.bedrooms = min(max(bedrooms, 0), 8)
        self.bathrooms = min(max(bathrooms, 1), 4); self.garage = garage; self.office = office; self.roof = roof
    }

    static let numbers: [String: Int] = ["un": 1, "une": 1, "deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6]

    /// Nombre écrit en chiffres ou en lettres juste avant `word` (« 3 chambres », « trois chambres »).
    static func count(before word: String, in text: String) -> Int? {
        let pattern = "(\\d+|un|une|deux|trois|quatre|cinq|six)\\s+\(word)"
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        let token = String(text[r])
        return Int(token) ?? numbers[token]
    }

    /// Lit une description en français : « plain-pied, 3 chambres, garage, toit 2 pans ».
    public static func parse(_ description: String) -> HouseProgram {
        let t = description.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
        var p = HouseProgram()
        if t.contains("plain-pied") || t.contains("plain pied") { p.levels = 1 }
        else if let n = count(before: "niveaux?", in: t) { p.levels = min(max(n, 1), 3) }
        else if t.contains("etage") || t.contains("r+1") { p.levels = 2 }
        if let n = count(before: "chambres?", in: t) { p.bedrooms = min(n, 8) }
        if let n = count(before: "salles? de (bain|douche)", in: t) { p.bathrooms = min(max(n, 1), 4) }
        p.garage = t.contains("garage")
        p.office = t.contains("bureau")
        if t.contains("4 pans") || t.contains("quatre pans") { p.roof = .hip }
        else if t.contains("toit plat") || t.contains("toit-terrasse") || t.contains("toit terrasse") { p.roof = .flat }
        return p
    }

    /// Dessine un premier plan : les salles rangées en bandes, niveau par niveau, avec un escalier dès 2 niveaux.
    public func layout(wallThickness: Double = 200, maxLength: Double = 12_000) -> Building {
        typealias Item = (name: String, length: Double, width: Double)
        var perLevel: [[Item]] = Array(repeating: [], count: levels)
        perLevel[0].append(("Séjour-cuisine", 7000, 5000))
        perLevel[0].append(("WC", 1500, 1000))
        perLevel[0].append(("Entrée", 2500, 2000))
        if garage { perLevel[0].append(("Garage", 6000, 3000)) }
        let night = levels > 1 ? 1 : 0
        for i in 0..<bedrooms { perLevel[night].append(("Chambre \(i + 1)", 3500, 3200)) }
        for i in 0..<bathrooms { perLevel[night].append((bathrooms > 1 ? "Salle de bain \(i + 1)" : "Salle de bain", 3000, 2000)) }
        if office { perLevel[levels > 2 ? 2 : night].append(("Bureau", 3000, 3000)) }
        if levels > 1 { for l in 0..<levels { perLevel[l].append(("Escalier", 3000, 1000)) } }

        var b = Building(name: "Maison imaginée", wallThickness: wallThickness)
        for (level, items) in perLevel.enumerated() {
            var x = 0.0, y = 0.0, rowDepth = 0.0
            for item in items.sorted(by: { $0.width > $1.width }) {
                if x > 0, x + item.length > maxLength { x = 0; y += rowDepth + wallThickness; rowDepth = 0 }
                var r = Room.rectangle(name: item.name, level: level, x: x, y: y, length: item.length, width: item.width)
                r.isProject = true
                b.rooms.append(r)
                x += item.length + wallThickness
                rowDepth = max(rowDepth, item.width)
            }
        }
        b.deduceWalls()
        return b
    }
}

extension Building {
    /// Surface créée par le projet (m²) : salles marquées « projet ».
    /// Emprise au sol créée (m²) : salles du projet, murs compris (garage, porche).
    public var createdFootprint: Double {
        rooms.filter(\.isProject).reduce(0) { $0 + outer($1).area } / 1_000_000
    }

    /// Surface qui compte pour les seuils de 5, 20 et 40 m² : la plus grande des deux (service-public F20568).
    public var createdForThresholds: Double { max(createdArea, createdFootprint) }

    public var createdArea: Double {
        rooms.filter { $0.isProject && $0.height >= 1800 && $0.usage != .garage }.reduce(0) { $0 + $1.area } / 1_000_000
    }

    /// Extension (F-33) : « chambre de 12 m² côté jardin » → une salle accolée à droite de l'existant.
    @discardableResult
    public mutating func addExtension(_ description: String, level: Int = 0) -> Room? {
        let t = description.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
        guard let re = try? NSRegularExpression(pattern: "(\\d+(?:[.,]\\d+)?)\\s*(m2|m²|metres? carres?)"),
              let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
              let r = Range(m.range(at: 1), in: t),
              let area = Double(t[r].replacingOccurrences(of: ",", with: ".")), area >= 2, area <= 100 else { return nil }
        let names = ["chambre": "Chambre", "bureau": "Bureau", "salle de bain": "Salle de bain", "garage": "Garage",
                     "cuisine": "Cuisine", "sejour": "Séjour", "veranda": "Véranda", "atelier": "Atelier",
                     "porche": "Porche", "abri": "Abri de voiture", "carport": "Abri de voiture"]
        let name = names.first { t.contains($0.key) }?.value ?? "Extension"
        let existing = rooms(on: level)
        var lo = Vec2(0, 0), hi = Vec2(0, 0)
        if let first = existing.first {
            lo = first.outline.bounds.min; hi = first.outline.bounds.max
            for e in existing { let bb = e.outline.bounds; lo = Vec2(min(lo.x, bb.min.x), min(lo.y, bb.min.y)); hi = Vec2(max(hi.x, bb.max.x), max(hi.y, bb.max.y)) }
        }
        let depth = min((area * 1e6).squareRoot(), max(hi.y - lo.y, 2500))
        let length = area * 1e6 / depth
        var room = Room.rectangle(name: name, level: level, x: existing.isEmpty ? 0 : hi.x + wallThickness, y: lo.y, length: length, width: depth)
        room.isProject = true
        // Garage et porche : emprise au sol, pas de surface de plancher (F-96).
        if ["Garage", "Porche", "Abri de voiture"].contains(name) { room.usage = .garage }
        if name == "Porche" || name == "Abri de voiture" { room.height = 2300 }
        rooms.append(room)
        deduceWalls()
        return room
    }
}
