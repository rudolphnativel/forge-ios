import Foundation

/// Brouillons de scan (Documents/Captures) et essais gardés (Documents/Essais).
///
/// Un brouillon garde les photos tant que la pièce n'est pas validée, pour « Relancer » le calcul
/// sans refaire le tour. Ils sont exclus de la sauvegarde de l'iPhone et effacés après 7 jours.
public enum ScanDrafts {
    public static var folder: URL { URL.documentsDirectory.appending(path: "Captures", directoryHint: .isDirectory) }
    public static var takesFolder: URL { URL.documentsDirectory.appending(path: "Essais", directoryHint: .isDirectory) }
    /// Place libre minimale pour lancer un scan.
    public static let minimumFreeBytes: Int64 = 1_000_000_000
    public static let maxAge: TimeInterval = 7 * 24 * 3600

    /// Nouveau dossier de brouillon, exclu de la sauvegarde.
    public static func newDraft() throws -> URL {
        var url = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url.appending(path: "Photos", directoryHint: .isDirectory),
                                                withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return url
    }

    /// Place libre sur l'iPhone (octets), si connue.
    public static var freeBytes: Int64? {
        let values = try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    public static var hasRoom: Bool { (freeBytes ?? .max) >= minimumFreeBytes }

    /// Place prise par un dossier (octets).
    public static func size(of url: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e {
            total += Int64((try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    public static var draftsSize: Int64 { size(of: folder) }
    public static var takesSize: Int64 { size(of: takesFolder) }

    public static var draftCount: Int {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).count
    }

    /// Efface les brouillons de plus de 7 jours.
    public static func purgeOld(now: Date = Date()) {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for url in items {
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? now
            if now.timeIntervalSince(date) > maxAge {
                try? fm.removeItem(at: url)
                ForgeLog.write("Scans : brouillon de plus de 7 jours effacé")
            }
        }
    }

    /// Efface les photos d'un brouillon validé (la pièce calculée reste).
    public static func dropPhotos(of draft: URL) {
        try? FileManager.default.removeItem(at: draft.appending(path: "Photos", directoryHint: .isDirectory))
    }

    /// Tout effacer : brouillons et essais gardés.
    public static func removeAll() {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: takesFolder)
        ForgeLog.write("Scans : tout nettoyé")
    }

    /// Copie l'essai (photos, profondeurs, essai.json) dans Documents/Essais, visible dans Fichiers.
    @discardableResult
    public static func keepTake(from photos: URL) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: takesFolder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let stamp = formatter.string(from: Date())
        let target = takesFolder.appending(path: "essai-\(stamp)", directoryHint: .isDirectory)
        try fm.copyItem(at: photos, to: target)
        ForgeLog.write("Scans : essai gardé dans Essais/\(target.lastPathComponent)")
        return target
    }
}
