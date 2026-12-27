import Foundation
import GeometryKit

#if canImport(Vision) && canImport(CoreGraphics)
import CoreGraphics
import CoreVideo
import Vision

public enum SubjectExtractionError: Error, LocalizedError {
    case noSubject
    case unreadableImage

    public var errorDescription: String? {
        switch self {
        case .noSubject: "Aucun sujet détecté. Prends l'objet bien en entier, sur un fond simple."
        case .unreadableImage: "Image illisible."
        }
    }
}

/// Profondeur mesurée par le LiDAR, dans le même sens que la photo (redressée).
public struct DepthMap: Sendable {
    public var width: Int
    public var height: Int
    /// Distance caméra → surface en mètres, ligne par ligne du haut vers le bas (0 = inconnu).
    public var meters: [Float]
    /// Distance focale en pixels de la photo (pas de la carte de profondeur).
    public var focalPixels: Double
    /// Largeur de la photo correspondante (pixels).
    public var imageWidth: Int

    public init(width: Int, height: Int, meters: [Float], focalPixels: Double, imageWidth: Int) {
        self.width = width
        self.height = height
        self.meters = meters
        self.focalPixels = focalPixels
        self.imageWidth = imageWidth
    }

    /// Profondeur au point (u, v) donné en fractions de la photo (0 à 1).
    func sample(_ u: Double, _ v: Double) -> Float {
        let x = min(max(Int(u * Double(width)), 0), width - 1)
        let y = min(max(Int(v * Double(height)), 0), height - 1)
        return meters[y * width + x]
    }
}

/// Détourage du sujet principal d'une photo, sur l'iPhone (Vision, hors ligne).
public enum SubjectExtractor {
    /// Détourage plus relief : avec le LiDAR, la face visible du sujet est mesurée
    /// et sa taille réelle connue. La face cachée reste extrapolée (reflet de la face visible).
    public static func extract(from image: CGImage, depth: DepthMap, resolution: Int = 160) throws -> SubjectImage {
        var subject = try extract(from: image, resolution: resolution)
        let w = subject.width, h = subject.height
        var d = [Double](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w where subject.mask[y * w + x] {
            d[y * w + x] = Double(depth.sample((Double(x) + 0.5) / Double(w), (Double(y) + 0.5) / Double(h)))
        } }
        // Plan médian du sujet : profondeur juste à l'intérieur du bord (la silhouette en fait le tour).
        func inside(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < w && y < h && subject.mask[y * w + x] }
        var rim: [Double] = []
        for y in 0..<h { for x in 0..<w where inside(x, y) && d[y * w + x] > 0 {
            let nearEdge = !(inside(x - 3, y) && inside(x + 3, y) && inside(x, y - 3) && inside(x, y + 3))
            let onEdge = !(inside(x - 1, y) && inside(x + 1, y) && inside(x, y - 1) && inside(x, y + 1))
            if nearEdge && !onEdge { rim.append(d[y * w + x]) }
        } }
        let valid = d.filter { $0 > 0 }.sorted()
        guard !valid.isEmpty else { return subject }
        let mid = rim.isEmpty ? valid[valid.count * 3 / 4] : rim.sorted()[rim.count / 2]
        // Taille d'un pixel de la grille (mm) au niveau du plan médian.
        let focalGrid = depth.focalPixels * Double(w) / Double(depth.imageWidth)
        let pixel = mid * 1000 / focalGrid
        var relief = [Double](repeating: 0, count: w * h)
        for i in relief.indices where subject.mask[i] {
            let di = d[i] > 0 ? d[i] : mid
            relief[i] = max(mid - di, 0) * 1000 / pixel
        }
        subject.relief = relief
        subject.pixelSize = pixel
        return subject
    }

    /// Renvoie le masque et les couleurs du sujet, réduits à `resolution` pixels sur le plus grand côté.
    public static func extract(from image: CGImage, resolution: Int = 160) throws -> SubjectImage {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
        try handler.perform([request])
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
            throw SubjectExtractionError.noSubject
        }
        let maskBuffer = try observation.generateScaledMaskForImage(forInstances: observation.allInstances, from: handler)

        let scale = Double(resolution) / Double(max(image.width, image.height))
        let w = max(Int(Double(image.width) * scale), 8)
        let h = max(Int(Double(image.height) * scale), 8)
        let rgba = try pixels(of: image, width: w, height: h)

        CVPixelBufferLockBaseAddress(maskBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(maskBuffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(maskBuffer) else { throw SubjectExtractionError.unreadableImage }
        let mw = CVPixelBufferGetWidth(maskBuffer), mh = CVPixelBufferGetHeight(maskBuffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(maskBuffer)

        var mask = [Bool](repeating: false, count: w * h)
        var colors = [RGB](repeating: .gray, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let mx = min(Int((Double(x) + 0.5) / Double(w) * Double(mw)), mw - 1)
                let my = min(Int((Double(y) + 0.5) / Double(h) * Double(mh)), mh - 1)
                let value = base.load(fromByteOffset: my * rowBytes + mx * MemoryLayout<Float32>.size, as: Float32.self)
                let i = y * w + x
                mask[i] = value > 0.5
                let p = i * 4
                colors[i] = RGB(Double(rgba[p]) / 255, Double(rgba[p + 1]) / 255, Double(rgba[p + 2]) / 255)
            }
        }
        guard mask.contains(true) else { throw SubjectExtractionError.noSubject }
        return SubjectImage(width: w, height: h, mask: mask, colors: colors)
    }

    /// Image carrée prête pour un réseau « image → 3D » (SF3D, TripoSR) :
    /// sujet détouré, centré, occupant `fill` du cadre, sur fond gris moyen.
    /// Rend `3 × side × side` valeurs entre 0 et 1, plan rouge puis vert puis bleu.
    public static func networkInput(from image: CGImage, side: Int = 512, fill: Double = 0.85) throws -> [Float] {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
        try handler.perform([request])
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
            throw SubjectExtractionError.noSubject
        }
        let maskBuffer = try observation.generateScaledMaskForImage(forInstances: observation.allInstances, from: handler)
        let w = image.width, h = image.height
        let rgba = try pixels(of: image, width: w, height: h)

        CVPixelBufferLockBaseAddress(maskBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(maskBuffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(maskBuffer) else { throw SubjectExtractionError.unreadableImage }
        let mw = CVPixelBufferGetWidth(maskBuffer), mh = CVPixelBufferGetHeight(maskBuffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(maskBuffer)
        func alpha(_ x: Int, _ y: Int) -> Float {
            let mx = min(max(x * mw / w, 0), mw - 1), my = min(max(y * mh / h, 0), mh - 1)
            return base.load(fromByteOffset: my * rowBytes + mx * MemoryLayout<Float32>.size, as: Float32.self)
        }

        // Cadre du sujet.
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in stride(from: 0, to: h, by: 2) {
            for x in stride(from: 0, to: w, by: 2) where alpha(x, y) > 0.5 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX > minX, maxY > minY else { throw SubjectExtractionError.noSubject }
        let boxSide = Double(max(maxX - minX, maxY - minY) + 1)
        let scale = boxSide / (Double(side) * fill)           // pixels photo par pixel réseau
        let cx = Double(minX + maxX) / 2, cy = Double(minY + maxY) / 2

        var out = [Float](repeating: 0.5, count: 3 * side * side)
        let plane = side * side
        for j in 0..<side {
            for i in 0..<side {
                let sx = cx + (Double(i) + 0.5 - Double(side) / 2) * scale
                let sy = cy + (Double(j) + 0.5 - Double(side) / 2) * scale
                let x = Int(sx), y = Int(sy)
                guard x >= 0, y >= 0, x < w, y < h else { continue }
                let a = min(max(alpha(x, y), 0), 1)
                guard a > 0 else { continue }
                let p = (y * w + x) * 4
                // Couleurs prémultipliées par l'alpha de la photo : on les ramène.
                let pa = max(Float(rgba[p + 3]) / 255, 1e-3)
                for c in 0..<3 {
                    let v = min(Float(rgba[p + c]) / 255 / pa, 1)
                    out[c * plane + j * side + i] = v * a + 0.5 * (1 - a)
                }
            }
        }
        return out
    }

    /// Pixels RVBA 8 bits de l'image redimensionnée.
    static func pixels(of image: CGImage, width: Int, height: Int) throws -> [UInt8] {
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let ok = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else { throw SubjectExtractionError.unreadableImage }
        return data
    }
}
#endif
