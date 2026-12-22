import DesignSystem
import ScanKit
import SwiftUI

/// Choix du mode : de grandes cartes, une par façon de fabriquer la pièce.
struct ModePickerView: View {
    @Binding var path: NavigationPath
    @State private var tapped: WorkMode?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ForEach(WorkMode.allCases) { mode in
                    Button {
                        tapped = mode
                        open(mode)
                    } label: {
                        ModeCard(mode: mode)
                    }
                    .buttonStyle(PressableStyle())
                }
                if !LiDAR.isAvailable {
                    Label("Pas de LiDAR détecté : utilise la saisie des cotes ou l'import d'un fichier.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Que veux-tu faire ?")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .light), trigger: tapped)
    }

    private func open(_ mode: WorkMode) {
        switch mode {
        case .fill, .repair:
            path.append(LiDAR.isAvailable ? Route.scanEdge(mode) : Route.manualPlug)
        case .mirror, .copy:
            path.append(Route.importModel(mode))
        case .create:
            path.append(Route.create)
        case .photo:
            path.append(Route.photo)
        case .body:
            path.append(Route.bodySource)
        case .scene:
            path.append(LiDAR.isAvailable ? Route.sceneScan : Route.importModel(.copy))
        }
    }
}

struct ModeCard: View {
    let mode: WorkMode

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: mode.systemImage)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 56, height: 56)
                .background(Theme.accent.opacity(0.12), in: .rect(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 4) {
                Text(mode.title).font(.title3.bold())
                Text(mode.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(18)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.cornerRadius))
        .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
        .contentShape(.rect)
    }
}

/// Léger enfoncement au toucher, avec un ressort au relâchement.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.snappy, value: configuration.isPressed)
    }
}
