import DesignSystem
import ScanKit
import SwiftUI
import UIKit

/// Aide et « Signaler un problème » (F-43).
struct HelpView: View {
    @Environment(\.openURL) private var openURL

    private let sheets: [(String, String, String)] = [
        ("Comment bien scanner", "viewfinder",
         "Avance lentement, à 20–40 cm, en gardant le bord dans le cadre. Une pièce noire ou chromée se scanne mieux avec un spray matifiant. Si le badge dit « Forme seulement », mesure une cote au pied à coulisse."),
        ("Quelle matière", "flame",
         "Maison : PLA. Voiture à l'ombre : PETG. Voiture au soleil ou dehors : ASA. Joint ou butée : TPU. Le PLA ramollit dans une voiture en plein soleil."),
        ("Ma pièce ne rentre pas", "hand.point.up.left",
         "Ouvre le projet et touche « Ça rentre ? » : dis si c'est forcé ou si ça flotte, la version suivante corrige le jeu. Après 3 essais, Forge te demande une mesure au pied à coulisse."),
        ("Ça frotte à un endroit", "scribble",
         "Dans « Ça rentre ? », choisis « Ça frotte à un endroit » et touche le dessin là où ça frotte : seule cette zone est retouchée."),
        ("Me faire rembourser", "creditcard",
         "Forge est gratuite pendant l'essai. Plus tard, les remboursements passeront par Apple : Réglages de l'iPhone › ton nom › Abonnements."),
    ]

    var body: some View {
        List {
            Section("Fiches") {
                ForEach(sheets, id: \.0) { title, icon, text in
                    DisclosureGroup {
                        Text(text).font(.subheadline)
                    } label: {
                        Label(title, systemImage: icon)
                    }
                }
            }
            Section {
                Button("Signaler un problème", systemImage: "envelope") { report() }
            } footer: {
                Text("Prépare un message avec la version de Forge, le modèle d'iPhone et la fin du journal. Aucun scan n'est joint.")
            }
            Section("Diagnostic") {
                LabeledContent("Lignes du journal (30 jours)", value: "\(journalLines.count)")
                LabeledContent("Erreurs relevées", value: "\(journalLines.filter { $0.localizedStandardContains("erreur") || $0.localizedStandardContains("échec") }.count)")
                Text("Le journal complet est dans Fichiers › Sur mon iPhone › Forge › Journal.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Aide")
    }

    /// Lignes du journal datées de moins de 30 jours (le journal note l'heure, pas le jour : on garde tout si le fichier est récent).
    private var journalLines: [String] {
        let url = ForgeLog.file
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attrs[.modificationDate] as? Date,
              Date().timeIntervalSince(modified) < 30 * 86_400,
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").map(String.init)
    }

    private func report() {
        let device = UIDevice.current
        let tail = journalLines.suffix(40).joined(separator: "\n")
        let body = """
        Décris ce qui s'est passé :


        —
        Forge \(AppInfo.trialVersion) · \(device.model) · iOS \(device.systemVersion)
        Fin du journal :
        \(tail)
        """
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = ""
        c.queryItems = [URLQueryItem(name: "subject", value: "Forge : un problème"), URLQueryItem(name: "body", value: body)]
        if let url = c.url { openURL(url) }
    }
}
