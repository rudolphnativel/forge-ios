import Foundation
#if canImport(os)
import os
#endif

/// Journal de l'app : une ligne par événement utile (état du scan, erreurs), écrite dans
/// Documents/Journal/journal.txt, visible dans l'app Fichiers (Sur mon iPhone › Forge).
/// Sert à comprendre un essai raté sans câble ni Xcode.
public enum ForgeLog {
    private static let queue = DispatchQueue(label: "forge.journal")
    #if canImport(os)
    private static let logger = Logger(subsystem: "fr.rudolphnativel.forge", category: "journal")
    #endif

    public static var file: URL {
        URL.documentsDirectory.appending(path: "Journal/journal.txt")
    }

    public static func write(_ message: String) {
        #if canImport(os)
        logger.notice("\(message, privacy: .public)")
        #endif
        let line = "\(Date().formatted(.iso8601.time(includingFractionalSeconds: false))) \(message)\n"
        queue.async {
            let url = file
            let fm = FileManager.default
            if !fm.fileExists(atPath: url.path) {
                try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                fm.createFile(atPath: url.path, contents: nil)
            }
            // Au-delà de 2 Mo, on repart d'un journal vide.
            if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size > 2_000_000 {
                try? Data().write(to: url)
            }
            guard let handle = try? FileHandle(forWritingTo: url) else { return }
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        }
    }
}
