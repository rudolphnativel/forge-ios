import DesignSystem
import SwiftData
import SwiftUI

@main
struct ForgeApp: App {
    @AppStorage("apparence") private var appearance: Appearance = .light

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
