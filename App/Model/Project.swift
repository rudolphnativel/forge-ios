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
    case addOn     // Ajouter à un objet : bouchon de bouteille, pince de paquet, carénage
    case scene     // Décor : salle, garage ou objet scanné pour un jeu vidéo
    case house     // Ma maison : relevé des salles, cotes, plans, maquette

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
        case .addOn: "Ajouter à un objet"
        case .scene: "Décor pour jeu vidéo"
        case .house: "Ma maison"
        }
    }

    var subtitle: String {
        switch self {
        case .fill: "Scanne un trou, obtiens le bouchon qui s'emboîte"
        case .repair: "Scanne la zone arrachée et dis ce que tu veux : l'IA règle la pièce"
        case .mirror: "Le cache gauche devient le cache droit"
        case .copy: "Refais une pièce à l'identique à partir de ton objet"
        case .create: "Pars de rien ou d'une pièce scannée, dis ce que tu veux : formes, trous, pas de vis"
        case .photo: "Une photo devient une figurine en volume, aux couleurs de la photo"
        case .body: "Tourne autour : une figurine à imprimer ou un personnage à animer"
        case .addOn: "Un bouchon pour ta bouteille, une pince pour ton paquet, un carénage pour ton robot"
        case .scene: "Scanne une salle ou un objet, exporte-le pour ton jeu"
        case .house: "Relève tes salles, niveau par niveau : plans cotés, surfaces et maquette"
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
        case .addOn: "plus.square.on.square"
        case .scene: "gamecontroller"
        case .house: "house"
        }
    }
}

/// Une version d'un projet : chaque export ou correction en crée une, sans écraser la précédente (F-38).
struct ProjectVersion: Codable, Identifiable, Equatable {
    var number: Int
    var date: Date
    /// Pourquoi cette version existe : « Création », « Forcé : jeu élargi… ».
    var reason: String
    /// Réglages du bouchon à cette version (projets Combler et Réparer).
    var settings: PlugSettings?
    /// Retour « Ça rentre ? » qui a mené à cette version.
    var feedback: FitFeedback?

    var id: Int { number }
}

/// Un projet sauvegardé : la pièce finale et tout ce qu'il faut pour la refaire et la corriger.
@Model
final class Project {
    var name: String
    var modeRaw: String
    var createdAt: Date
    var summary: String
    /// Pièce au format STL binaire (mm), stockée hors de la base : la dernière version.
    @Attribute(.externalStorage) var meshData: Data
    /// Contour du trou (JSON, mm), pour reconstruire le bouchon à chaque correction.
    var contourData: Data?
    /// Lissage utilisé pour construire le bouchon (0 = saisie exacte).
    var smoothing: Int?
    /// Historique des versions (JSON).
    var versionsData: Data?
    /// Matière choisie dans Mon atelier au moment de la création.
    var material: String?
    /// Carnet du véhicule (F-26) : la voiture, la moto ou le client à qui appartient la pièce.
    var vehicle: String?
    /// Maison (F-29) : salles, niveaux et cotes confirmées.
    var buildingData: Data?
    /// Création libre (F-55) : la liste des formes, pour retravailler la pièce plus tard.
    var recipeData: Data?
    /// Création libre sur une pièce de départ (scan, fichier) : la pièce de départ, pour la retrouver en rouvrant.
    @Attribute(.externalStorage) var startData: Data?
    var startName: String?

    init(name: String, mode: WorkMode, summary: String, mesh: Mesh) {
        self.name = name
        self.modeRaw = mode.rawValue
        self.createdAt = .now
        self.summary = summary
        self.meshData = MeshExporter.binarySTL(mesh, header: name)
        self.versionsData = try? JSONEncoder().encode([ProjectVersion(number: 1, date: .now, reason: "Création")])
        self.material = Workshop.current.material.rawValue
    }

    /// Projet de bouchon : garde le contour et les réglages pour pouvoir le corriger après impression.
    convenience init(name: String, mode: WorkMode, summary: String, mesh: Mesh, contour: Contour, settings: PlugSettings, smoothing: Int) {
        self.init(name: name, mode: mode, summary: summary, mesh: mesh)
        self.contourData = try? JSONEncoder().encode(contour)
        self.smoothing = smoothing
        self.versionsData = try? JSONEncoder().encode([ProjectVersion(number: 1, date: .now, reason: "Création", settings: settings)])
    }

    var mode: WorkMode { WorkMode(rawValue: modeRaw) ?? .fill }

    var freePart: FreePart? {
        get { recipeData.flatMap { try? JSONDecoder().decode(FreePart.self, from: $0) } }
        set { recipeData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    var building: Building? {
        get { buildingData.flatMap { try? JSONDecoder().decode(Building.self, from: $0) } }
        set { buildingData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    /// Pièce de départ gardée (création libre sur un scan), posée et centrée.
    var startMesh: Mesh? {
        startData.flatMap { try? MeshImporter.mesh(from: $0, fileExtension: "stl") }
    }

    func setStart(_ mesh: Mesh?, name: String?) {
        startData = mesh.map { MeshExporter.binarySTL($0, header: name ?? self.name) }
        startName = mesh == nil ? nil : name
    }

    /// Reconstruit la pièce créée (F-55) : la pièce de départ, creusée par les formes creuses, et les formes ajoutées.
    func rebuiltFreeMesh(_ part: FreePart) throws -> Mesh {
        var m = Mesh()
        if let start = startMesh {
            m = part.elements.contains(where: \.isCut) ? try MeshEdit.carve(start, with: part) : start
        }
        if !(part.isOnlyCuts && startData != nil) { m.append(try part.build()) }
        return m.placedOnBed()
    }

    var mesh: Mesh {
        (try? MeshImporter.mesh(from: meshData, fileExtension: "stl")) ?? Mesh()
    }

    var contour: Contour? {
        contourData.flatMap { try? JSONDecoder().decode(Contour.self, from: $0) }
    }

    /// Versions du projet ; un ancien projet sans historique compte une version.
    var versions: [ProjectVersion] {
        let decoded = versionsData.flatMap { try? JSONDecoder().decode([ProjectVersion].self, from: $0) } ?? []
        return decoded.isEmpty ? [ProjectVersion(number: 1, date: createdAt, reason: "Création")] : decoded
    }

    var currentVersion: ProjectVersion { versions.last! }

    /// Réglages actuels du bouchon, si le projet peut être corrigé.
    var plugSettings: PlugSettings? { currentVersion.settings }

    /// Vrai si « Ça rentre ? » peut reconstruire la pièce.
    var canAdjustFit: Bool { contour != nil && plugSettings != nil }

    /// Nom de fichier parlant : « bouchon-20-mm_v2 ».
    var fileName: String { "\(name)_v\(currentVersion.number)" }

    /// Remplace le contour du trou (retouche au feutre) ; la version précédente reste dans l'historique.
    func updateContour(_ c: Contour) {
        contourData = try? JSONEncoder().encode(c)
    }

    /// Enregistrement automatique (F-67) : la pièce de la version en cours est remplacée, sans nouvelle version.
    func replaceCurrentMesh(_ mesh: Mesh) {
        meshData = MeshExporter.binarySTL(mesh, header: name)
    }

    /// Ajoute une version : la pièce et ses réglages changent, l'historique reste.
    func addVersion(reason: String, settings: PlugSettings?, feedback: FitFeedback?, mesh: Mesh) {
        var list = versions
        list.append(ProjectVersion(number: list.count + 1, date: .now, reason: reason, settings: settings, feedback: feedback))
        versionsData = try? JSONEncoder().encode(list)
        meshData = MeshExporter.binarySTL(mesh, header: name)
    }
}
