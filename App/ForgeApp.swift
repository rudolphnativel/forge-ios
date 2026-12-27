import DesignSystem
import SwiftData
import SwiftUI

@main
struct ForgeApp: App {
    @AppStorage("apparence") private var appearance: Appearance = .light
    /// Mode garage (F-50) : textes et boutons plus grands, pour une main, des gants, un garage sombre.
    @AppStorage("modeGarage") private var garage = false

    init() {
        // Le mode Photo → 3D a été retiré : on libère la place de son modèle d'IA (environ 1,7 Go).
        try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "Models/triposr"))
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .tint(Theme.accent)
                .preferredColorScheme(appearance.colorScheme)
                .dynamicTypeSize(garage ? .xxxLarge : .large)
                .controlSize(garage ? .extraLarge : .regular)
                .privacyLock()
                .deviceSupportNotice()
                .task { await OnlineService.shared.refreshContents() }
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
