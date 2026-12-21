import Foundation
import GeometryKit
#if canImport(OnnxRuntimeBindings)
import OnnxRuntimeBindings
#endif

/// Fichiers du réseau SF3D (Stability AI) convertis pour ONNX Runtime.
/// Le modèle n'est pas livré avec l'app : il est téléchargé au premier usage
/// (ou importé depuis l'app Fichiers) et rangé dans Application Support.
enum SF3DFiles {
    static let encoder = "sf3d_encoder.onnx"
    static let encoderData = "sf3d_encoder.onnx.data"
    static let decoder = "sf3d_decoder.onnx"
    static let all = [decoder, encoder, encoderData]
    /// Taille approximative du téléchargement, en octets.
    static let downloadSize: Int64 = 1_680_000_000
    static let source = URL(string: "https://huggingface.co/jc-builds/sf3d-ios/resolve/main/")!

    static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "Models/sf3d", directoryHint: .isDirectory)
    }

    static func url(_ name: String) -> URL { directory.appending(path: name) }

    static var isInstalled: Bool {
        all.allSatisfy { FileManager.default.fileExists(atPath: url($0).path) }
    }

    /// Le moteur ONNX est-il compilé dans l'app ?
    static var engineAvailable: Bool {
        #if canImport(OnnxRuntimeBindings)
        true
        #else
        false
        #endif
    }
}

/// Téléchargement et import des fichiers du modèle.
@MainActor @Observable
final class SF3DModelStore {
    enum State: Equatable {
        case missing
        case downloading(Double)
        case ready
        case failed(String)
    }

    private(set) var state: State = SF3DFiles.isInstalled ? .ready : .missing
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
                   free < SF3DFiles.downloadSize + 500_000_000 {
                    throw StoreError.noSpace
                }
                let sizes: [String: Double] = [SF3DFiles.decoder: 0.0001, SF3DFiles.encoder: 0.001, SF3DFiles.encoderData: 0.9989]
                var done = 0.0
                for name in SF3DFiles.all where !FileManager.default.fileExists(atPath: SF3DFiles.url(name).path) {
                    let share = sizes[name] ?? 0
                    let base = done
                    state = .downloading(base)
                    let temp = try await FileDownloader.download(SF3DFiles.source.appending(path: name)) { p in
                        Task { @MainActor in self.state = .downloading(base + share * p) }
                    }
                    try Self.install(temp, as: name)
                    done += share
                }
                state = SF3DFiles.isInstalled ? .ready : .failed("Téléchargement incomplet.")
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        state = SF3DFiles.isInstalled ? .ready : .missing
    }

    /// Import des fichiers choisis dans l'app Fichiers (déjà téléchargés sur un ordinateur).
    func importFiles(_ urls: [URL]) {
        do {
            try Self.prepareDirectory()
            for url in urls where SF3DFiles.all.contains(url.lastPathComponent) {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
                try FileManager.default.copyItem(at: url, to: temp)
                try Self.install(temp, as: url.lastPathComponent)
            }
            state = SF3DFiles.isInstalled ? .ready : .failed("Il manque des fichiers : \(SF3DFiles.all.joined(separator: ", ")).")
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func remove() {
        try? FileManager.default.removeItem(at: SF3DFiles.directory)
        state = .missing
    }

    private static func prepareDirectory() throws {
        var dir = SF3DFiles.directory  // setResourceValues est mutating
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
    }

    private static func install(_ temp: URL, as name: String) throws {
        let target = SF3DFiles.url(name)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: temp, to: target)
    }

    enum StoreError: LocalizedError {
        case noSpace
        var errorDescription: String? { "Il faut environ 2,2 Go libres sur l'iPhone pour le modèle." }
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

/// Reconstruction 3D d'une photo par SF3D, sur l'iPhone.
actor SF3DEngine {
    enum EngineError: LocalizedError {
        case unavailable
        case missingModel
        case badOutput

        var errorDescription: String? {
            switch self {
            case .unavailable: "Le moteur d'IA n'est pas inclus dans cette version de l'app."
            case .missingModel: "Le modèle d'IA n'est pas encore téléchargé."
            case .badOutput: "Le modèle d'IA a rendu une réponse inattendue."
            }
        }
    }

    static let shared = SF3DEngine()

    /// `pixels` : image 512 × 512, plans R, V, B entre 0 et 1 (voir `SubjectExtractor.networkInput`).
    /// Rend une pièce colorée dans le repère du réseau (environ ±0,87), z vers le haut.
    func reconstruct(pixels: [Float], side: Int = 512, settings: NeuralFieldSettings,
                     progress: @escaping @Sendable (Double) -> Void) throws -> PaintedMesh {
        #if canImport(OnnxRuntimeBindings)
        guard SF3DFiles.isInstalled else { throw EngineError.missingModel }
        let env = try ORTEnv(loggingLevel: .warning)
        let options = try ORTSessionOptions()
        try options.setGraphOptimizationLevel(.all)
        try options.setIntraOpNumThreads(Int32(max(ProcessInfo.processInfo.activeProcessorCount - 2, 2)))

        // 1. Encodeur : photo → triplan. La session est libérée aussitôt (1,7 Go).
        progress(0.02)
        let triplane: Triplane = try autoreleasepool {
            let encoder = try ORTSession(env: env, modelPath: SF3DFiles.url(SF3DFiles.encoder).path, sessionOptions: options)
            guard let input = try encoder.inputNames().first, let output = try encoder.outputNames().first else {
                throw EngineError.badOutput
            }
            let tensor = try Self.tensor(pixels, shape: [1, 3, side, side])
            let result = try encoder.run(withInputs: [input: tensor], outputNames: [output], runOptions: nil)
            guard let value = result[output] else { throw EngineError.badOutput }
            let shape = try value.tensorTypeAndShapeInfo().shape.map(\.intValue)
            guard shape.count >= 4 else { throw EngineError.badOutput }
            let floats = try Self.floats(value)
            return try Triplane(channels: shape[shape.count - 3], resolution: shape[shape.count - 1], values: floats)
        }
        progress(0.25)

        // 2. Décodeur : densité et couleur en chaque point.
        let decoder = try ORTSession(env: env, modelPath: SF3DFiles.url(SF3DFiles.decoder).path, sessionOptions: options)
        guard let input = try decoder.inputNames().first, let output = try decoder.outputNames().first else {
            throw EngineError.badOutput
        }
        let width = triplane.featureCount
        return try NeuralField.reconstruct(triplane: triplane, settings: settings,
                                           progress: { progress(0.25 + 0.75 * $0) }) { features, count in
            try autoreleasepool {
                let tensor = try Self.tensor(features, shape: [1, count, width])
                let result = try decoder.run(withInputs: [input: tensor], outputNames: [output], runOptions: nil)
                guard let value = result[output] else { throw EngineError.badOutput }
                return try Self.floats(value)
            }
        }
        #else
        throw EngineError.unavailable
        #endif
    }

    #if canImport(OnnxRuntimeBindings)
    private static func tensor(_ values: [Float], shape: [Int]) throws -> ORTValue {
        let data = values.withUnsafeBufferPointer { NSMutableData(bytes: $0.baseAddress, length: $0.count * MemoryLayout<Float>.size) }
        return try ORTValue(tensorData: data, elementType: .float, shape: shape.map { NSNumber(value: $0) })
    }

    private static func floats(_ value: ORTValue) throws -> [Float] {
        let data = try value.tensorData() as Data
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
    #else
    #warning("ONNX Runtime absent : Photo → 3D par IA désactivée")
    #endif
}
