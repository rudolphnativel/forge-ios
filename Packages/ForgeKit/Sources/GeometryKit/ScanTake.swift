import Foundation

/// Un essai de scan gardé, pour le rejouer sans l'iPhone (tests, réglage des seuils).
///
/// Un dossier : `essai.json` (ce fichier), et pour chaque prise `NNNN.jpg` (photo),
/// `NNNN.depth` (profondeur Float32 en mètres), `NNNN.conf` (confiance UInt8).
/// Positions en millimètres, z vers le haut (repère GeometryKit).
public struct ScanTake: Codable, Sendable, Equatable {
    public static let fileName = "essai.json"
    public static let currentVersion = 1

    public struct Shot: Codable, Sendable, Equatable {
        public var index: Int
        /// Secondes depuis le début du scan.
        public var time: Double
        /// Caméra de la photo (taille de la photo).
        public var camera: PinholeCamera
        public var depthWidth: Int
        public var depthHeight: Int
        /// État du suivi d'ARKit (« normal », « limité : … »).
        public var tracking: String
        /// Gravité dans le repère de la caméra, d'après ARKit (x à droite, y en haut, z vers l'arrière).
        public var gravityARKit: [Double]
        /// Gravité lue par CoreMotion (repère de l'appareil), en g, si disponible.
        public var gravityMotion: [Double]?
        /// Netteté mesurée, si calculée.
        public var sharpness: Double?
        /// Message affiché à ce moment.
        public var message: String?
        /// Prise gardée pour le recalcul, ou refusée (avec la raison).
        public var accepted: Bool
        public var reason: String?

        public init(index: Int, time: Double, camera: PinholeCamera, depthWidth: Int, depthHeight: Int,
                    tracking: String, gravityARKit: [Double], gravityMotion: [Double]? = nil, sharpness: Double? = nil,
                    message: String? = nil, accepted: Bool = true, reason: String? = nil) {
            self.index = index; self.time = time; self.camera = camera
            self.depthWidth = depthWidth; self.depthHeight = depthHeight; self.tracking = tracking
            self.gravityARKit = gravityARKit; self.gravityMotion = gravityMotion; self.sharpness = sharpness
            self.message = message; self.accepted = accepted; self.reason = reason
        }

        public var baseName: String { String(format: "%04d", index) }
    }

    public var version: Int
    public var appVersion: String
    public var device: String
    public var createdAt: Date
    public var box: ObjectBox?
    public var shots: [Shot]
    /// Feu vert : verdict et mesures des premières secondes.
    public var seeVerdict: String?
    public var seeMeasures: [String: Double]?
    /// Réponse « creuse · pleine · je ne sais pas ».
    public var hollow: String?

    public init(appVersion: String, device: String, createdAt: Date = Date(), box: ObjectBox? = nil, shots: [Shot] = []) {
        version = Self.currentVersion
        self.appVersion = appVersion; self.device = device; self.createdAt = createdAt
        self.box = box; self.shots = shots
    }

    public var acceptedShots: [Shot] { shots.filter(\.accepted) }

    // MARK: Fichiers

    public func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(self).write(to: folder.appendingPathComponent(Self.fileName), options: .atomic)
    }

    public static func read(from folder: URL) throws -> ScanTake {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ScanTake.self, from: Data(contentsOf: folder.appendingPathComponent(fileName)))
    }

    public static func writeDepth(_ depth: [Float], to url: URL) throws {
        try depth.withUnsafeBufferPointer { try Data(buffer: $0).write(to: url, options: .atomic) }
    }

    public static func readDepth(from url: URL, count: Int) throws -> [Float] {
        let data = try Data(contentsOf: url)
        guard data.count == count * MemoryLayout<Float>.size else { throw MeshImportError.unreadable }
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    /// Carte de profondeur d'une prise, relue depuis le dossier de l'essai.
    public func depthFrame(_ shot: Shot, in folder: URL) throws -> DepthFrame {
        let n = shot.depthWidth * shot.depthHeight
        let depth = try Self.readDepth(from: folder.appendingPathComponent(shot.baseName + ".depth"), count: n)
        let confURL = folder.appendingPathComponent(shot.baseName + ".conf")
        let conf = (try? Data(contentsOf: confURL)).flatMap { $0.count == n ? [UInt8]($0) : nil }
        return DepthFrame(camera: shot.camera.resized(width: shot.depthWidth, height: shot.depthHeight), depth: depth, confidence: conf)
    }
}
