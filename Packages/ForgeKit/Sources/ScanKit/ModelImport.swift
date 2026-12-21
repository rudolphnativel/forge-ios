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

#if canImport(ModelIO) && canImport(CoreGraphics)
import CoreGraphics

extension ModelImport {
    /// Charge un scan texturé (USDZ d'Object Capture…) avec une couleur par triangle,
    /// lue dans la texture au centre de chaque triangle. Renvoie nil si le fichier n'a pas de couleur.
    public static func loadPainted(_ url: URL) -> PaintedMesh? {
        let ext = url.pathExtension.lowercased()
        guard !["stl", "obj"].contains(ext) else { return nil }
        let asset = MDLAsset(url: url)
        asset.loadTextures()
        var painted = PaintedMesh(mesh: Mesh(), triangleColors: [])
        var hasColor = false
        for case let m as MDLMesh in asset.childObjects(of: MDLMesh.self) {
            let geometry = convert(m)
            let uvs = m.vertexAttributeData(forAttributeNamed: MDLVertexAttributeTextureCoordinate, as: .float2)
            var colors: [RGB] = []
            var cursor = 0
            for sub in (m.submeshes as? [MDLSubmesh]) ?? [] where sub.geometryType == .triangles {
                let triCount = sub.indexCount / 3
                let sampler = TextureSampler(sub.material)
                if sampler != nil { hasColor = true }
                for k in 0..<triCount {
                    let t = geometry.triangles[cursor + k]
                    if let sampler, let uvs {
                        var u = 0.0, v = 0.0
                        for i in [t.a, t.b, t.c] {
                            let p = uvs.dataStart.advanced(by: i * uvs.stride).assumingMemoryBound(to: Float.self)
                            u += Double(p[0]); v += Double(p[1])
                        }
                        colors.append(sampler.color(u: u / 3, v: v / 3))
                    } else {
                        colors.append(sampler?.flat ?? .gray)
                    }
                }
                cursor += triCount
            }
            guard colors.count == geometry.triangles.count else { continue }
            let offset = painted.mesh.vertices.count
            painted.mesh.vertices += geometry.vertices
            painted.mesh.triangles += geometry.triangles.map { Triangle($0.a + offset, $0.b + offset, $0.c + offset) }
            painted.triangleColors += colors
        }
        guard hasColor, !painted.mesh.isEmpty else { return nil }
        return painted.mapped { $0.scaled(by: 1000) }.welded(tolerance: 0.01)
    }
}

/// Lecture de la couleur de base d'une matière : texture ou couleur unie.
struct TextureSampler {
    let width: Int
    let height: Int
    let pixels: [UInt8]
    let flat: RGB?

    init?(_ material: MDLMaterial?) {
        guard let prop = material?.property(with: .baseColor) else { return nil }
        if prop.type == .texture, let tex = prop.textureSamplerValue?.texture,
           let cg = tex.imageFromTexture()?.takeUnretainedValue() {
            let w = min(cg.width, 1024), h = min(cg.height, 1024)
            var data = [UInt8](repeating: 0, count: w * h * 4)
            let ok = data.withUnsafeMutableBytes { buf -> Bool in
                guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            guard ok else { return nil }
            width = w; height = h; pixels = data; flat = nil
        } else if prop.type == .float3 {
            let c = prop.float3Value
            width = 0; height = 0; pixels = []; flat = RGB(Double(c.x), Double(c.y), Double(c.z))
        } else if prop.type == .color, let cg = prop.color, let comps = cg.components, comps.count >= 3 {
            width = 0; height = 0; pixels = []; flat = RGB(Double(comps[0]), Double(comps[1]), Double(comps[2]))
        } else {
            return nil
        }
    }

    func color(u: Double, v: Double) -> RGB {
        if let flat { return flat }
        let x = min(max(Int((u - floor(u)) * Double(width)), 0), width - 1)
        let y = min(max(Int((1 - (v - floor(v))) * Double(height)), 0), height - 1)
        let p = (y * width + x) * 4
        return RGB(Double(pixels[p]) / 255, Double(pixels[p + 1]) / 255, Double(pixels[p + 2]) / 255)
    }
}
#endif
