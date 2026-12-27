import DesignSystem
import SwiftUI

/// « Demander à l'IA en ligne » (F-28) : jamais automatique. L'écran montre exactement ce qui part et vers qui,
/// et rien ne part sans « Envoyer ». La réponse remplit une fiche ; la pièce est ensuite construite aux cotes.
struct OnlineAISheet: View {
    let kind: String
    let instructions: String
    let prompt: String
    let onAnswer: (String) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var service = OnlineService.shared
    @State private var sending = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if !service.isSignedIn {
                    Section {
                        Text("L'IA en ligne demande un compte Forge. Il ne garde que ton adresse e-mail.")
                        NavigationLink("Créer un compte ou me connecter") { AccountView() }
                    }
                } else if service.account?.valide == false {
                    Section {
                        Label("Valide d'abord ton adresse : ouvre le lien reçu par e-mail.", systemImage: "envelope.badge")
                            .foregroundStyle(Theme.accent)
                    }
                }
                Section("Ce qui part") {
                    Text(prompt).font(.callout)
                }
                Section {
                    Label("Le service de Forge, puis DeepSeek (Chine), qui répond. Aucun scan, aucune photo, aucun fichier 3D.", systemImage: "network")
                } header: {
                    Text("Vers qui")
                } footer: {
                    Text("Sans ton « Envoyer », rien ne part. L'assistant de l'iPhone reste disponible.")
                }
                Section {
                    Button {
                        Task { await send() }
                    } label: {
                        HStack {
                            Text("Envoyer").bold()
                            Spacer()
                            if sending { ProgressView() }
                        }
                    }
                    .disabled(!service.isSignedIn || sending)
                    Button("Ne pas envoyer", role: .cancel) { dismiss() }
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                }
            }
            .navigationTitle("Demander à l'IA en ligne")
            .navigationBarTitleDisplayMode(.inline)
            .task { await service.refresh() }
        }
    }

    private func send() async {
        sending = true
        defer { sending = false }
        error = nil
        do {
            let answer = try await service.ask([.init(role: "system", content: instructions), .init(role: "user", content: prompt)],
                                               kind: kind, json: true)
            try onAnswer(answer)
            dismiss()
        } catch {
            // La demande reste à l'écran : un nouveau toucher la renvoie.
            self.error = error.localizedDescription
        }
    }
}
