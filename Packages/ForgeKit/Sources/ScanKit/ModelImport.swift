import Foundation
import GeometryKit

#if canImport(ModelIO)
import ModelIO
import simd

/// Import d'un modèle 3D existant (scan d'une autre app, Object Capture, fichier STL ou OBJ)
/// pour les modes Copier et Miroir.
public enum ModelImport {
    public static let supportedExtensions = ["stl", "obj", "usdz", "usd", "usda", "usdc", "ply"]

    /// Charge le fichier et renvoie un maillage en millimètres.
    /// Les fichiers USD/PLY (scans) sont en mètres ; STL et OBJ sont supposés en millimètres.
    public static func load(_ url: URL) throws -> Mesh {
        let ext = url.pathExtension.lowercased()
        if ext == "stl" || ext == "obj" {
            let data = try Data(contentsOf: url)
            return try MeshImporter.mesh(from: data, fileExtension: ext)
        }
        let asset = MDLAsset(url: url)
        var mesh = Mesh()
        let meshes = asset.childObjects(of: MDLMesh.self).compactMap { $0 as? MDLMesh }
        for m in meshes { mesh.append(convert(m)) }
        guard !mesh.isEmpty else { throw MeshImportError.unreadable }
        return mesh.scaled(by: 1000).welded(tolerance: 0.01)
    }

    static func convert(_ m: MDLMesh) -> Mesh {
        var out = Mesh()
        guard let positions = m.vertexAttributeData(forAttributeNamed: MDLVertexAttributePosition, as: .float3) else {
            return out
        }
        let matrix = m.transform?.matrix ?? matrix_identity_float4x4
        out.vertices.reserveCapacity(m.vertexCount)
        for i in 0..<m.vertexCount {
            let p = positions.dataStart.advanced(by: i * positions.stride).assumingMemoryBound(to: Float.self)
            let w = matrix * SIMD4<Float>(p[0], p[1], p[2], 1)
            out.vertices.append(Vec3(Double(w.x), Double(w.y), Double(w.z)))
        }
        for sub in (m.submeshes as? [MDLSubmesh]) ?? [] where sub.geometryType == .triangles {
            let map = sub.indexBuffer.map()
            let bytes = map.bytes
            var idx: [Int] = []
            idx.reserveCapacity(sub.indexCount)
            for k in 0..<sub.indexCount {
                switch sub.indexType {
                case .uInt32: idx.append(Int(bytes.load(fromByteOffset: k * 4, as: UInt32.self)))
                case .uInt16: idx.append(Int(bytes.load(fromByteOffset: k * 2, as: UInt16.self)))
                case .uInt8: idx.append(Int(bytes.load(fromByteOffset: k, as: UInt8.self)))
                default: break
                }
            }
            var k = 0
            while k + 2 < idx.count {
                out.triangles.append(Triangle(idx[k], idx[k + 1], idx[k + 2]))
                k += 3
            }
        }
        return out
    }
}
#endif
