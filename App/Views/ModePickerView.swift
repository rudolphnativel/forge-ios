import DesignSystem
import ScanKit
import SwiftUI

/// Choix du mode : de grandes cartes, une par façon de fabriquer la pièce.
struct ModePickerView: View {
    @Binding var path: NavigationPath
    @State private var tapped: WorkMode?
    @State private var showMore = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Une seule porte (F-67) : on dit ce qu'on veut, la pièce de départ est un détail.
                Button {
                    tapped = .create
                    path.append(Route.create)
                } label: {
                    EntryCard(title: "Dis ce que tu veux", subtitle: "Décris la pièce avec ses cotes, ou pars d'une pièce scannée et dis ce qu'il faut lui ajouter.",
                              systemImage: "wand.and.stars", prominent: true)
                }
                .buttonStyle(PressableStyle())

                Text("Ou pars de…").font(.headline).foregroundStyle(.secondary).padding(.top, 6)
                entry("Une pièce que je scanne", "Scanne-la sous tous ses côtés, puis crée ce que tu veux dessus.", "camera.viewfinder", mode: .copy) {
                    path.append(LiDAR.isAvailable ? Route.capture(.copy) : Route.importModel(.copy))
                }
                entry("Un trou à boucher", "Bouchon, cache, pièce qui manque : aux cotes du trou, réglable en phrase.", WorkMode.fill.systemImage, mode: .fill) {
                    path.append(LiDAR.isAvailable ? Route.scanEdge(.fill) : Route.manualPlug)
                }
                entry("Un objet à refaire pareil", "Une copie, ou son jumeau retourné pour l'autre côté.", WorkMode.copy.systemImage, mode: .mirror) {
                    path.append(Route.importModel(.copy))
                }

                DisclosureGroup(isExpanded: $showMore) {
                    VStack(spacing: 12) {
                        ForEach([WorkMode.mirror, .addOn, .house, .body, .scene]) { mode in
                            Button {
                                tapped = mode
                                open(mode)
                            } label: {
                                ModeCard(mode: mode)
                            }
                            .buttonStyle(PressableStyle())
                        }
                        Text("Ces fonctions sont en essai : elles ne vont pas encore toutes jusqu'au bout.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.top, 10)
                } label: {
                    Label("Plus", systemImage: "ellipsis.circle").font(.headline)
                }
                .padding(.top, 10)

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
        .navigationTitle("Créer une pièce")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .light), trigger: tapped)
    }

    private func entry(_ title: String, _ subtitle: String, _ icon: String, mode: WorkMode, action: @escaping () -> Void) -> some View {
        Button {
            tapped = mode
            action()
        } label: {
            EntryCard(title: title, subtitle: subtitle, systemImage: icon, prominent: false)
        }
        .buttonStyle(PressableStyle())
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
            break
        case .body:
            path.append(Route.bodySource)
        case .scene:
            path.append(LiDAR.isAvailable ? Route.sceneScan : Route.importModel(.copy))
        case .addOn:
            path.append(Route.addOn)
        case .house:
            path.append(Route.house(nil))
        }
    }
}

/// Une porte de « Créer une pièce ».
struct EntryCard: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let prominent: Bool

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: prominent ? 32 : 26, weight: .medium))
                .foregroundStyle(prominent ? .white : Theme.accent)
                .frame(width: 56, height: 56)
                .background(prominent ? Theme.accent : Theme.accent.opacity(0.12), in: .rect(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(prominent ? .title2.bold() : .title3.bold())
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(prominent ? 22 : 18)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.cornerRadius))
        .overlay {
            if prominent { RoundedRectangle(cornerRadius: Theme.cornerRadius).stroke(Theme.accent.opacity(0.5), lineWidth: 1.5) }
        }
        .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
        .contentShape(.rect)
    }
}

/// Les cinq envies de l'accueil.
enum Intent: CaseIterable {
    case missing, same, addOn, describe, building, leisure

    var title: String {
        switch self {
        case .missing: "Il manque quelque chose"
        case .same: "Je veux le même"
        case .addOn: "Ajouter à un objet"
        case .describe: "Je décris une pièce"
        case .building: "Bâtiment"
        case .leisure: "Loisirs"
        }
    }

    var modes: [WorkMode] {
        switch self {
        case .missing: [.fill, .repair]
        case .same: [.copy, .mirror]
        case .addOn: [.addOn]
        case .describe: [.create]
        case .building: [.house]
        case .leisure: [.body, .scene]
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
