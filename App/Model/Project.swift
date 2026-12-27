import Foundation
import GeometryKit
import SwiftData

/// Les façons de fabriquer une pièce.
enum WorkMode: String, Codable, CaseIterable, Identifiable {
    case fill      // Combler : bouchon d'un trou
    case repair    // Réparer : scan + consigne écrite, l'IA règle la pièce qui comble
    case mirror    // Miroir : jumeau symétrique d'une pièce
    case copy      // Copier : pièce à l'identique
    case create    // Créer : pièce décrite en français
    case photo     // Ancien mode Photo → 3D, retiré le 27/12 : gardé pour relire les anciens projets
    case body      // Personne ou animal : figurine à imprimer ou personnage à animer
    case scene     // Décor : pièce, garage ou objet scanné pour un jeu vidéo

    var id: String { rawValue }

    /// Les modes proposés à l'accueil.
    static var offered: [WorkMode] { allCases.filter { $0 != .photo } }

    var title: String {
        switch self {
        case .fill: "Combler"
        case .repair: "Réparer"
        case .mirror: "Miroir"
        case .copy: "Copier"
        case .create: "Créer"
        case .photo: "Photo → 3D"
        case .body: "Personne ou animal"
        case .scene: "Décor pour jeu vidéo"
        }
    }

    var subtitle: String {
        switch self {
        case .fill: "Scanne un trou, obtiens le bouchon qui s'emboîte"
        case .repair: "Scanne la zone arrachée et dis ce que tu veux : l'IA règle la pièce"
        case .mirror: "Le cache gauche devient le cache droit"
        case .copy: "Refais une pièce à l'identique à partir d'un scan"
        case .create: "Décris la pièce, elle est fabriquée aux bonnes cotes"
        case .photo: "Une photo devient une figurine en volume, aux couleurs de la photo"
        case .body: "Tourne autour : une figurine à imprimer ou un personnage à animer"
        case .scene: "Scanne une pièce ou un objet, exporte-le pour ton jeu"
        }
    }

    var systemImage: String {
        switch self {
        case .fill: "circle.dashed.inset.filled"
        case .repair: "wand.and.stars"
        case .mirror: "arrow.left.and.right.righttriangle.left.righttriangle.right"
        case .copy: "square.on.square"
        case .create: "text.bubble"
        case .photo: "photo.on.rectangle.angled"
        case .body: "figure.stand"
        case .scene: "gamecontroller"
        }
    }
}

/// Un projet sauvegardé : la pièce finale et ce qu'il faut pour la refaire.
@Model
final class Project {
    var name: String
    var modeRaw: String
    var createdAt: Date
    var summary: String
    /// Pièce au format STL binaire (mm), stockée hors de la base.
    @Attribute(.externalStorage) var meshData: Data

    init(name: String, mode: WorkMode, summary: String, mesh: Mesh) {
        self.name = name
        self.modeRaw = mode.rawValue
        self.createdAt = .now
        self.summary = summary
        self.meshData = MeshExporter.binarySTL(mesh, header: name)
    }

    var mode: WorkMode { WorkMode(rawValue: modeRaw) ?? .fill }

    var mesh: Mesh {
        (try? MeshImporter.mesh(from: meshData, fileExtension: "stl")) ?? Mesh()
    }
}
