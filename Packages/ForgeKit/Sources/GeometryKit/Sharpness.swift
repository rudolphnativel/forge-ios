import Foundation

/// Netteté d'une photo (F-72) : variance du laplacien de l'image en gris.
/// Une photo nette a des contours francs, donc un laplacien très variable ; un flou l'écrase.
///
/// La note dépend du motif de la pièce (un bol blanc uni reste bas, même net) : on ne la compare
/// jamais à un seuil fixe, seulement aux autres photos du même tour (`isSharp`).
public enum Sharpness {
    /// Zone de l'image à regarder, en pixels (la boîte de l'objet, pour ignorer le décor).
    public struct Region: Sendable, Equatable {
        public var x: Int
        public var y: Int
        public var width: Int
        public var height: Int
        public init(x: Int, y: Int, width: Int, height: Int) {
            self.x = x; self.y = y; self.width = width; self.height = height
        }
    }

    /// Une photo est floue si sa note tombe sous cette part de la note habituelle du tour. À régler sur un essai gardé.
    public static let sharpShare = 0.5
    /// Nombre de photos à avoir avant de juger.
    public static let minimumHistory = 3
    /// La zone mesurée est ramenée à cette taille au plus : le grain du capteur ne passe pas pour de la netteté.
    public static let workingSize = 640

    /// Variance du laplacien. `luma` : gris sur un octet, ligne par ligne ; `bytesPerRow` si les lignes
    /// ont une marge (images de la caméra). Nil si la zone fait moins de 3 × 3 pixels ou si l'image est incomplète.
    public static func score(luma: UnsafeBufferPointer<UInt8>, width: Int, height: Int,
                             bytesPerRow: Int? = nil, region: Region? = nil) -> Double? {
        let stride = bytesPerRow ?? width
        guard width > 0, height > 0, stride >= width, luma.count >= stride * (height - 1) + width else { return nil }
        let r = region ?? Region(x: 0, y: 0, width: width, height: height)
        guard r.width > 0, r.height > 0 else { return nil }
        let x0 = min(max(r.x, 0), width), x1 = max(min(r.x + r.width, width), x0)
        let y0 = min(max(r.y, 0), height), y1 = max(min(r.y + r.height, height), y0)

        // Réduction par moyenne de pavés.
        let block = max(1, Int((Double(max(x1 - x0, y1 - y0)) / Double(workingSize)).rounded(.up)))
        let w = (x1 - x0) / block, h = (y1 - y0) / block
        guard w >= 3, h >= 3 else { return nil }
        var small = [Double](repeating: 0, count: w * h)
        for j in 0..<h {
            for i in 0..<w {
                var sum = 0
                for dy in 0..<block {
                    let row = (y0 + j * block + dy) * stride + x0 + i * block
                    for dx in 0..<block { sum += Int(luma[row + dx]) }
                }
                small[j * w + i] = Double(sum) / Double(block * block)
            }
        }

        var sum = 0.0, squares = 0.0
        for j in 1..<(h - 1) {
            for i in 1..<(w - 1) {
                let k = j * w + i
                let l = small[k - 1] + small[k + 1] + small[k - w] + small[k + w] - 4 * small[k]
                sum += l
                squares += l * l
            }
        }
        let n = Double((w - 2) * (h - 2))
        return max(0, squares / n - (sum / n) * (sum / n))
    }

    /// Même mesure sur un tableau.
    public static func score(luma: [UInt8], width: Int, height: Int,
                             bytesPerRow: Int? = nil, region: Region? = nil) -> Double? {
        luma.withUnsafeBufferPointer {
            score(luma: $0, width: width, height: height, bytesPerRow: bytesPerRow, region: region)
        }
    }

    /// Vrai si la photo est aussi nette que d'habitude sur ce tour. `recent` : notes des dernières photos
    /// examinées, floues comprises (sinon un changement de fond pourrait tout faire refuser).
    /// Tant qu'il y en a trop peu, on garde la photo.
    public static func isSharp(_ score: Double, recent: [Double]) -> Bool {
        guard recent.count >= minimumHistory else { return true }
        let sorted = recent.sorted()
        return score >= sorted[sorted.count / 2] * sharpShare
    }
}
