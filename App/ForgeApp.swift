import DesignSystem
import SwiftData
import SwiftUI

@main
struct ForgeApp: App {
    @AppStorage("apparence") private var appearance: Appearance = .light

    init() {
        // Le mode Photo → 3D a été retiré : on libère la place de son modèle d'IA (environ 1,7 Go).
        try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "Models/triposr"))
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .tint(Theme.accent)
                .preferredColorScheme(appearance.colorScheme)
        }
        .modelContainer(for: Project.self)
    }
}

/// Apparence choisie dans les réglages : clair par défaut.
enum Appearance: String, CaseIterable, Identifiable {
    case light, automatic, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .light: "Clair"
        case .automatic: "Automatique"
        case .dark: "Sombre"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .light: .light
        case .automatic: nil
        case .dark: .dark
        }
    }
}
