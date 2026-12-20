import Foundation

/// Formats de fichier imprimables.
public enum ExportFormat: String, CaseIterable, Sendable, Identifiable {
    case stl
    case threeMF = "3mf"
    case obj

    public var id: String { rawValue }
    public var fileExtension: String { rawValue }
    public var displayName: String {
        switch self {
        case .stl: "STL"
        case .threeMF: "3MF"
        case .obj: "OBJ"
        }
    }
}

public enum MeshExporter {
    public static func data(for mesh: Mesh, format: ExportFormat, name: String = "Forge") -> Data {
        switch format {
        case .stl: binarySTL(mesh, header: name)
        case .threeMF: threeMF(mesh, name: name)
        case .obj: Data(obj(mesh).utf8)
        }
    }

    // MARK: STL

    /// STL binaire, le format que tous les trancheurs lisent.
    public static func binarySTL(_ mesh: Mesh, header: String = "Forge") -> Data {
        var data = Data(capacity: 84 + mesh.triangles.count * 50)
        var head = Array(("Forge STL - " + header).utf8.prefix(80))
        head += [UInt8](repeating: 0, count: 80 - head.count)
        data.append(contentsOf: head)
        data.appendLE(UInt32(mesh.triangles.count))
        for t in mesh.triangles {
            let n = mesh.normal(of: t)
            for v in [n, mesh.vertices[t.a], mesh.vertices[t.b], mesh.vertices[t.c]] {
                data.appendLE(Float(v.x)); data.appendLE(Float(v.y)); data.appendLE(Float(v.z))
            }
            data.appendLE(UInt16(0))
        }
        return data
    }

    public static func asciiSTL(_ mesh: Mesh, name: String = "forge") -> String {
        var s = "solid \(name)\n"
        for t in mesh.triangles {
            let n = mesh.normal(of: t)
            s += "  facet normal \(n.x) \(n.y) \(n.z)\n    outer loop\n"
            for v in [mesh.vertices[t.a], mesh.vertices[t.b], mesh.vertices[t.c]] {
                s += "      vertex \(v.x) \(v.y) \(v.z)\n"
            }
            s += "    endloop\n  endfacet\n"
        }
        return s + "endsolid \(name)\n"
    }

    // MARK: OBJ

    public static func obj(_ mesh: Mesh) -> String {
        var s = "# Forge\n"
        for v in mesh.vertices { s += "v \(v.x) \(v.y) \(v.z)\n" }
        for t in mesh.triangles { s += "f \(t.a + 1) \(t.b + 1) \(t.c + 1)\n" }
        return s
    }

    // MARK: 3MF

    /// 3MF : archive ZIP contenant le modèle en XML, unité millimètre.
    public static func threeMF(_ mesh: Mesh, name: String = "Forge") -> Data {
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/>
        </Types>
        """
        let rels = """
        <?xml version="1.0" encoding="UTF-8"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Target="/3D/3dmodel.model" Id="rel0" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/>
        </Relationships>
        """
        var model = """
        <?xml version="1.0" encoding="UTF-8"?>
        <model unit="millimeter" xml:lang="fr-FR" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">
        <metadata name="Title">\(xmlEscape(name))</metadata>
        <metadata name="Application">Forge</metadata>
        <resources>
        <object id="1" type="model">
        <mesh>
        <vertices>

        """
        for v in mesh.vertices {
            model += "<vertex x=\"\(fmt(v.x))\" y=\"\(fmt(v.y))\" z=\"\(fmt(v.z))\"/>\n"
        }
        model += "</vertices>\n<triangles>\n"
        for t in mesh.triangles {
            model += "<triangle v1=\"\(t.a)\" v2=\"\(t.b)\" v3=\"\(t.c)\"/>\n"
        }
        model += """
        </triangles>
        </mesh>
        </object>
        </resources>
        <build>
        <item objectid="1"/>
        </build>
        </model>
        """
        return ZipWriter.archive([
            ("[Content_Types].xml", Data(contentTypes.utf8)),
            ("_rels/.rels", Data(rels.utf8)),
            ("3D/3dmodel.model", Data(model.utf8)),
        ])
    }

    static func fmt(_ x: Double) -> String { String(format: "%.4f", x) }

    static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

public enum MeshImportError: Error, LocalizedError {
    case unreadable
    public var errorDescription: String? { "Fichier 3D illisible (STL ou OBJ attendu)." }
}

public enum MeshImporter {
    /// Lit un STL (binaire ou texte) ou un OBJ et fusionne les sommets en double.
    public static func mesh(from data: Data, fileExtension: String) throws -> Mesh {
        let ext = fileExtension.lowercased()
        let raw: Mesh
        if ext == "obj" {
            raw = try obj(String(decoding: data, as: UTF8.self))
        } else if isBinarySTL(data) {
            raw = try binarySTL(data)
        } else {
            raw = try asciiSTL(String(decoding: data, as: UTF8.self))
        }
        guard !raw.isEmpty else { throw MeshImportError.unreadable }
        return raw.welded(tolerance: 1e-4)
    }

    static func isBinarySTL(_ data: Data) -> Bool {
        guard data.count >= 84 else { return false }
        let n = Int(data.readLE(UInt32.self, at: 80))
        return data.count == 84 + n * 50
    }

    static func binarySTL(_ data: Data) throws -> Mesh {
        let n = Int(data.readLE(UInt32.self, at: 80))
        guard data.count >= 84 + n * 50 else { throw MeshImportError.unreadable }
        var m = Mesh()
        m.vertices.reserveCapacity(n * 3)
        for i in 0..<n {
            let base = 84 + i * 50 + 12
            for k in 0..<3 {
                let o = base + k * 12
                m.vertices.append(Vec3(Double(data.readLE(Float.self, at: o)),
                                       Double(data.readLE(Float.self, at: o + 4)),
                                       Double(data.readLE(Float.self, at: o + 8))))
            }
            m.triangles.append(Triangle(3 * i, 3 * i + 1, 3 * i + 2))
        }
        return m
    }

    static func asciiSTL(_ text: String) throws -> Mesh {
        var m = Mesh()
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.first == "vertex", parts.count >= 4,
                  let x = Double(parts[1]), let y = Double(parts[2]), let z = Double(parts[3]) else { continue }
            m.vertices.append(Vec3(x, y, z))
            if m.vertices.count % 3 == 0 {
                let i = m.vertices.count - 3
                m.triangles.append(Triangle(i, i + 1, i + 2))
            }
        }
        return m
    }

    static func obj(_ text: String) throws -> Mesh {
        var m = Mesh()
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            if parts.first == "v", parts.count >= 4,
               let x = Double(parts[1]), let y = Double(parts[2]), let z = Double(parts[3]) {
                m.vertices.append(Vec3(x, y, z))
            } else if parts.first == "f", parts.count >= 4 {
                // Indices « v/vt/vn », négatifs possibles ; polygones découpés en éventail.
                let idx: [Int] = parts.dropFirst().compactMap { token in
                    guard let first = token.split(separator: "/").first, let i = Int(first) else { return nil }
                    return i > 0 ? i - 1 : m.vertices.count + i
                }
                guard idx.count >= 3 else { continue }
                for k in 1..<(idx.count - 1) { m.triangles.append(Triangle(idx[0], idx[k], idx[k + 1])) }
            }
        }
        guard m.triangles.allSatisfy({ [$0.a, $0.b, $0.c].allSatisfy { $0 >= 0 && $0 < m.vertices.count } }) else {
            throw MeshImportError.unreadable
        }
        return m
    }
}

// MARK: - ZIP minimal (stockage sans compression) pour le 3MF

enum ZipWriter {
    static func archive(_ entries: [(name: String, data: Data)]) -> Data {
        var out = Data()
        var central = Data()
        for (name, data) in entries {
            let nameBytes = Data(name.utf8)
            let crc = CRC32.checksum(data)
            let offset = UInt32(out.count)
            // En-tête local.
            out.appendLE(UInt32(0x04034b50))
            out.appendLE(UInt16(20))      // version
            out.appendLE(UInt16(0x0800))  // drapeaux : noms UTF-8
            out.appendLE(UInt16(0))       // méthode : stockage
            out.appendLE(UInt16(0)); out.appendLE(UInt16(0x21)) // heure, date (1980-01-01)
            out.appendLE(crc)
            out.appendLE(UInt32(data.count)); out.appendLE(UInt32(data.count))
            out.appendLE(UInt16(nameBytes.count)); out.appendLE(UInt16(0))
            out.append(nameBytes)
            out.append(data)
            // Entrée du répertoire central.
            central.appendLE(UInt32(0x02014b50))
            central.appendLE(UInt16(20)); central.appendLE(UInt16(20))
            central.appendLE(UInt16(0x0800)); central.appendLE(UInt16(0))
            central.appendLE(UInt16(0)); central.appendLE(UInt16(0x21))
            central.appendLE(crc)
            central.appendLE(UInt32(data.count)); central.appendLE(UInt32(data.count))
            central.appendLE(UInt16(nameBytes.count))
            central.appendLE(UInt16(0)); central.appendLE(UInt16(0)) // extra, commentaire
            central.appendLE(UInt16(0)); central.appendLE(UInt16(0)) // disque, attributs internes
            central.appendLE(UInt32(0))                              // attributs externes
            central.appendLE(offset)
            central.append(nameBytes)
        }
        let centralOffset = UInt32(out.count)
        out.append(central)
        out.appendLE(UInt32(0x06054b50))
        out.appendLE(UInt16(0)); out.appendLE(UInt16(0))
        out.appendLE(UInt16(entries.count)); out.appendLE(UInt16(entries.count))
        out.appendLE(UInt32(central.count))
        out.appendLE(centralOffset)
        out.appendLE(UInt16(0))
        return out
    }
}

enum CRC32 {
    static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for b in data { crc = table[Int((crc ^ UInt32(b)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }
}

// MARK: - Lecture et écriture little-endian

extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }

    mutating func appendLE(_ value: Float) { appendLE(value.bitPattern) }

    func readLE<T: FixedWidthInteger>(_: T.Type, at offset: Int) -> T {
        var v: T = 0
        for i in 0..<MemoryLayout<T>.size {
            v |= T(self[self.startIndex + offset + i]) << (8 * i)
        }
        return v
    }

    func readLE(_: Float.Type, at offset: Int) -> Float {
        Float(bitPattern: readLE(UInt32.self, at: offset))
    }
}
