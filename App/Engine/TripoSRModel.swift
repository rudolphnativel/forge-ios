import CoreML
import Foundation
import GeometryKit

/// Réseau TripoSR (Stability AI et Tripo AI, licence MIT) converti pour Core ML.
/// Le modèle n'est pas livré avec l'app : il est téléchargé au premier usage
/// (ou importé depuis l'app Fichiers), compilé sur l'iPhone et rangé dans Application Support.
enum TripoSRFiles {
    static let encoder = "ImageToTriplane"
    static let query = "NeRFQuery"
    static let packageFiles = ["Manifest.json", "Data/com.apple.CoreML/model.mlmodel",
                               "Data/com.apple.CoreML/weights/weight.bin"]
    /// Taille approximative du téléchargement, en octets.
    static let downloadSize: Int64 = 840_000_000
    static let source = URL(string: "https://huggingface.co/mickeyvanolst/triposr-coreml/resolve/main/")!

    static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "Models/triposr", directoryHint: .isDirectory)
    }

    static func package(_ name: String) -> URL { directory.appending(path: "\(name).mlpackage", directoryHint: .isDirectory) }
    static func compiled(_ name: String) -> URL { directory.appending(path: "\(name).mlmodelc", directoryHint: .isDirectory) }

    static var isInstalled: Bool {
        [encoder, query].allSatisfy { FileManager.default.fileExists(atPath: compiled($0).path) }
    }
}

/// Téléchargement, import et compilation du modèle.
@MainActor @Observable
final class TripoSRModelStore {
    enum State: Equatable {
        case missing
        case downloading(Double)
        case compiling
        case ready
        case failed(String)
    }

    private(set) var state: State = TripoSRFiles.isInstalled ? .ready : .missing
    private var task: Task<Void, Never>?

    func download() {
        guard task == nil else { return }
        task = Task {
            defer { task = nil }
            do {
                try Self.prepareDirectory()
                if let free = try? URL.applicationSupportDirectory
                    .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
                    .volumeAvailableCapacityForImportantUsage,
                   free < TripoSRFiles.downloadSize * 2 + 300_000_000 {
                    throw StoreError.noSpace
                }
                // Le poids de l'encodeur fait l'essentiel du téléchargement.
                var jobs: [(String, String, Double)] = []
                for name in [TripoSRFiles.query, TripoSRFiles.encoder] {
                    for file in TripoSRFiles.packageFiles {
                        let share = (name == TripoSRFiles.encoder && file.hasSuffix("weight.bin")) ? 0.99 : 0.002
                        jobs.append((name, file, share))
                    }
                }
                var done = 0.0
                for (name, file, share) in jobs {
                    let target = TripoSRFiles.package(name).appending(path: file)
                    if !FileManager.default.fileExists(atPath: target.path) {
                        let base = done
                        state = .downloading(base)
                        let temp = try await FileDownloader.download(
                            TripoSRFiles.source.appending(path: "\(name).mlpackage/\(file)")
                        ) { p in
                            Task { @MainActor in self.state = .downloading(min(base + share * p, 1)) }
                        }
                        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(),
                                                                withIntermediateDirectories: true)
                        try? FileManager.default.removeItem(at: target)
                        try FileManager.default.moveItem(at: temp, to: target)
                    }
                    done += share
                }
                try await compile()
            } catch is CancellationError {
                state = TripoSRFiles.isInstalled ? .ready : .missing
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        state = TripoSRFiles.isInstalled ? .ready : .missing
    }

    /// Import des deux dossiers `.mlpackage` choisis dans l'app Fichiers.
    func importFiles(_ urls: [URL]) {
        task = Task {
            defer { task = nil }
            do {
                try Self.prepareDirectory()
                for url in urls {
                    let name = url.deletingPathExtension().lastPathComponent
                    guard [TripoSRFiles.encoder, TripoSRFiles.query].contains(name) else { continue }
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let target = TripoSRFiles.package(name)
                    try? FileManager.default.removeItem(at: target)
                    try FileManager.default.copyItem(at: url, to: target)
                }
                try await compile()
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    func remove() {
        try? FileManager.default.removeItem(at: TripoSRFiles.directory)
        state = .missing
    }

    /// Compile les paquets Core ML pour cet iPhone, puis supprime les sources.
    private func compile() async throws {
        state = .compiling
        for name in [TripoSRFiles.query, TripoSRFiles.encoder] {
            let source = TripoSRFiles.package(name)
            guard FileManager.default.fileExists(atPath: source.path) else {
                throw StoreError.missingFiles
            }
            let built = try await MLModel.compileModel(at: source)
            let target = TripoSRFiles.compiled(name)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: built, to: target)
            try? FileManager.default.removeItem(at: source)
        }
        // Chargement en mémoire tout de suite : la première photo n'attend plus.
        state = TripoSRFiles.isInstalled ? .ready : .failed(StoreError.missingFiles.localizedDescription)
    }

    private static func prepareDirectory() throws {
        var dir = TripoSRFiles.directory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
    }

    enum StoreError: LocalizedError {
        case noSpace
        case missingFiles
        var errorDescription: String? {
            switch self {
            case .noSpace: "Il faut environ 2 Go libres sur l'iPhone pour installer le modèle."
            case .missingFiles: "Il manque des fichiers : ImageToTriplane.mlpackage et NeRFQuery.mlpackage."
            }
        }
    }
}

/// Téléchargement d'un gros fichier avec suivi de progression.
final class FileDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private let lock = NSLock()

    private init(onProgress: @escaping @Sendable (Double) -> Void) { self.onProgress = onProgress }

    static func download(_ url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let delegate = FileDownloader(onProgress: progress)
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<URL, Error>) in
                delegate.lock.withLock { delegate.continuation = c }
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    private func finish(_ result: Result<URL, Error>) {
        lock.withLock {
            continuation?.resume(with: result)
            continuation = nil
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            finish(.failure(URLError(.badServerResponse)))
            return
        }
        // Le fichier temporaire disparaît à la fin de cette fonction : on le déplace tout de suite.
        let keep = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        do {
            try FileManager.default.moveItem(at: location, to: keep)
            finish(.success(keep))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { finish(.failure(error)) }
    }
}

/// Reconstruction 3D d'une photo par TripoSR, sur l'iPhone (Neural Engine).
actor TripoSREngine {
    enum EngineError: LocalizedError {
        case missingModel
        case unexpectedModel

        var errorDescription: String? {
            switch self {
            case .missingModel: "Le modèle d'IA n'est pas encore installé."
            case .unexpectedModel: "Le modèle d'IA installé n'a pas la forme attendue. Supprime-le et télécharge-le à nouveau."
            }
        }
    }

    static let shared = TripoSREngine()

    private var encoder: MLModel?

    /// Charge l'encodeur une fois pour toutes. Processeur graphique plutôt que Neural Engine :
    /// la préparation pour le Neural Engine d'un si gros modèle peut prendre plusieurs minutes.
    private func loadedEncoder() throws -> MLModel {
        if let encoder { return encoder }
        let config = MLModelConfiguration()
        config.computeUnits = .cpuAndGPU
        let model = try MLModel(contentsOf: TripoSRFiles.compiled(TripoSRFiles.encoder), configuration: config)
        encoder = model
        return model
    }

    /// Préchargement juste après l'installation, pour que la première photo soit rapide.
    func warmUp() {
        guard TripoSRFiles.isInstalled else { return }
        _ = try? loadedEncoder()
    }

    func unload() { encoder = nil }

    /// `pixels` : image 512 × 512, plans R, V, B entre 0 et 1 (voir `SubjectExtractor.networkInput`).
    /// Rend une pièce colorée dans le repère du réseau (environ ±0,87), z vers le haut, sujet tourné vers +x.
    func reconstruct(pixels: [Float], side: Int = 512, settings: NeuralFieldSettings,
                     progress: @escaping @Sendable (Double) -> Void) throws -> PaintedMesh {
        guard TripoSRFiles.isInstalled else { throw EngineError.missingModel }

        // 1. Photo → triplan. Le modèle (800 Mo) est gardé chargé entre deux photos.
        progress(0.02)
        progress(0.1)
        // L'encodeur (800 Mo) est chargé le temps d'une photo puis libéré : l'iPhone
        // manquait de mémoire quand il restait en place pendant le reste du calcul.
        let triplane: MLFeatureValue = try autoreleasepool {
            let model = try loadedEncoder()
            defer { encoder = nil }
            guard let (inName, inDesc) = model.modelDescription.inputDescriptionsByName.first,
                  let constraint = inDesc.multiArrayConstraint,
                  let outName = model.modelDescription.outputDescriptionsByName.keys.first
            else { throw EngineError.unexpectedModel }
            let image = try MLMultiArray(shape: [1, 3, NSNumber(value: side), NSNumber(value: side)],
                                         dataType: constraint.dataType)
            Self.fill(image, with: pixels)
            let result = try model.prediction(from: MLDictionaryFeatureProvider(
                dictionary: [inName: MLFeatureValue(multiArray: image)]))
            guard let value = result.featureValue(for: outName), value.multiArrayValue != nil else {
                throw EngineError.unexpectedModel
            }
            return value
        }
        progress(0.2)

        // 2. Densité et couleur aux points demandés.
        let config = MLModelConfiguration()
        config.computeUnits = .cpuOnly
        let query = try MLModel(contentsOf: TripoSRFiles.compiled(TripoSRFiles.query), configuration: config)
        let inputs = query.modelDescription.inputDescriptionsByName
        guard let xyzName = inputs.keys.first(where: { $0.lowercased().contains("xyz") })
                ?? inputs.first(where: { $0.value.multiArrayConstraint?.shape.last == 3 })?.key,
              let triName = inputs.keys.first(where: { $0 != xyzName }),
              let xyzConstraint = inputs[xyzName]?.multiArrayConstraint
        else { throw EngineError.unexpectedModel }
        let outputs = Array(query.modelDescription.outputDescriptionsByName.keys)
        guard let densityName = outputs.first(where: { $0.lowercased().contains("dens") }),
              let colorName = outputs.first(where: { $0 != densityName })
        else { throw EngineError.unexpectedModel }
        // Le modèle attend un nombre fixe de points (262 144) : on complète le dernier paquet.
        let fixed = xyzConstraint.shape.first?.intValue ?? 0
        var s = settings
        if fixed > 0 { s.batchSize = fixed }

        return try NeuralField.reconstruct(settings: s, progress: { progress(0.2 + 0.8 * $0) }) { points in
            try autoreleasepool {
                let n = fixed > 0 ? fixed : points.count
                let xyz = try MLMultiArray(shape: [NSNumber(value: n), 3], dataType: xyzConstraint.dataType)
                var flat = [Float](repeating: 0, count: n * 3)
                for (i, p) in points.enumerated() {
                    flat[i * 3] = Float(p.x); flat[i * 3 + 1] = Float(p.y); flat[i * 3 + 2] = Float(p.z)
                }
                Self.fill(xyz, with: flat)
                let result = try query.prediction(from: MLDictionaryFeatureProvider(dictionary: [
                    xyzName: MLFeatureValue(multiArray: xyz), triName: triplane,
                ]))
                guard let density = result.featureValue(for: densityName)?.multiArrayValue,
                      let color = result.featureValue(for: colorName)?.multiArrayValue
                else { throw EngineError.unexpectedModel }
                let d = Self.matrix(density, rows: points.count, columns: 1)
                let rgb = Self.matrix(color, rows: points.count, columns: 3)
                var out = [Float](repeating: 0, count: points.count * 4)
                for i in 0..<points.count {
                    out[i * 4] = d[i]
                    for c in 0..<3 { out[i * 4 + 1 + c] = rgb[i * 3 + c] }
                }
                return out
            }
        }
    }

    /// Remplit un tableau Core ML neuf (donc contigu) avec des valeurs à plat.
    private static func fill(_ array: MLMultiArray, with values: [Float]) {
        let count = min(array.count, values.count)
        switch array.dataType {
        case .float16:
            array.withUnsafeMutableBufferPointer(ofType: Float16.self) { ptr, _ in
                for i in 0..<count { ptr[i] = Float16(values[i]) }
            }
        case .double:
            array.withUnsafeMutableBufferPointer(ofType: Double.self) { ptr, _ in
                for i in 0..<count { ptr[i] = Double(values[i]) }
            }
        default:
            array.withUnsafeMutableBufferPointer(ofType: Float.self) { ptr, _ in
                for i in 0..<count { ptr[i] = values[i] }
            }
        }
    }

    /// Lit les `rows × columns` premières valeurs d'une sortie [N, k] ou [1, N, k], en respectant ses pas.
    private static func matrix(_ array: MLMultiArray, rows: Int, columns: Int) -> [Float] {
        let strides = array.strides.map(\.intValue)
        let rank = strides.count
        let rowStride = rank >= 2 ? strides[rank - 2] : columns
        let colStride = rank >= 2 ? strides[rank - 1] : 1
        var out = [Float](repeating: 0, count: rows * columns)
        func read<T: MLShapedArrayScalar>(_ type: T.Type, _ convert: (T) -> Float) {
            array.withUnsafeBufferPointer(ofType: T.self) { ptr in
                for r in 0..<rows { for c in 0..<columns {
                    out[r * columns + c] = convert(ptr[r * rowStride + c * colStride])
                } }
            }
        }
        switch array.dataType {
        case .float16: read(Float16.self) { Float($0) }
        case .double: read(Double.self) { Float($0) }
        default: read(Float.self) { $0 }
        }
        return out
    }
}
