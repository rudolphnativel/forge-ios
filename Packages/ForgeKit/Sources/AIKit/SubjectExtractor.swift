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

/// Détourage du sujet principal d'une photo, sur l'iPhone (Vision, hors ligne).
public enum SubjectExtractor {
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
