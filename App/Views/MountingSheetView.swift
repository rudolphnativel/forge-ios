import DesignSystem
import GeometryKit
import SwiftUI

/// Fiche de pose (F-23) : ce qu'il faut prendre avec soi pendant que la pièce s'imprime.
struct MountingSheetView: View {
    let project: Project
    @AppStorage("usagePiece") private var use: PartUse = .home

    var body: some View {
        List {
            Section("À prendre avec toi") {
                ForEach(tools, id: \.self) { Label($0, systemImage: "wrench.and.screwdriver") }
            }
            Section("Avant de poser") {
                ForEach(steps, id: \.self) { Label($0, systemImage: "checkmark.circle") }
            }
            if let s = project.plugSettings {
                Section("Ta pièce") {
                    LabeledContent("Jeu", value: Measure.mm(s.clearance, decimals: 2))
                    LabeledContent("Recette gravée", value: Recipe.code(version: project.currentVersion.number, clearance: s.clearance))
                    LabeledContent("Matière conseillée", value: use.recommendedMaterial)
                }
            }
            Section {
                Text("Si ça ne rentre pas du premier coup, ouvre le projet et touche « Ça rentre ? » : la version suivante est corrigée pour toi.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Fiche de pose")
    }

    private var snapFit: Bool { project.plugSettings?.snapFit ?? false }

    private var tools: [String] {
        var list = ["Un chiffon et un peu d'alcool ménager", "Un cutter ou du papier de verre fin pour ébavurer"]
        switch project.mode {
        case .fill, .repair:
            if !snapFit { list.append("Une colle adaptée à la matière (colle époxy ou cyanoacrylate)") }
        case .mirror, .copy:
            list.append("Les vis ou les clips de la pièce d'origine : regarde leur taille avant de partir")
            list.append("Un tournevis adapté aux vis")
        case .addOn:
            list.append("Rien d'autre : la pièce se visse ou se clipse à la main")
        default:
            break
        }
        return list
    }

    private var steps: [String] {
        var list = ["Nettoie l'emplacement : poussière et graisse empêchent la pièce de tenir."]
        switch project.mode {
        case .fill, .repair:
            list.append(snapFit ? "Présente la pièce bien droite, puis appuie jusqu'au clic." : "Essaie à sec avant de coller : la pièce doit entrer sans forcer.")
            list.append("Le petit code en relief (s'il est gravé) dit la version et le jeu : garde-le visible pour refaire la pièce.")
        case .mirror, .copy:
            list.append("Compare la pièce imprimée avec l'autre côté avant de la fixer.")
        default:
            list.append("Essaie la pièce à sec avant de forcer.")
        }
        return list
    }
}
