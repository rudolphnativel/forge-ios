import DesignSystem
import SwiftUI

/// Mon compte Forge (F-41) : seulement pour l'IA en ligne. Tout le reste de Forge marche sans compte.
struct AccountView: View {
    @State private var service = OnlineService.shared
    @State private var newAccount = false
    @State private var email = ""
    @State private var password = ""
    @State private var info: String?
    @State private var error: String?
    @State private var busy = false
    @State private var showForgot = false
    @State private var confirmDelete = false

    var body: some View {
        Form {
            if service.isSignedIn, let a = service.account {
                signedIn(a)
            } else {
                signInForm
            }
            if let info {
                Section { Label(info, systemImage: "envelope.badge").foregroundStyle(Theme.accent) }
            }
            if let error {
                Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
        }
        .navigationTitle("Mon compte")
        .disabled(busy)
        .task { await service.refresh() }
        .refreshable { await service.refresh() }
        .sheet(isPresented: $showForgot) {
            ForgotPasswordView(email: email).presentationDetents([.medium, .large])
        }
    }

    // MARK: Pas encore connecté

    @ViewBuilder private var signInForm: some View {
        Section {
            Picker("", selection: $newAccount) {
                Text("Me connecter").tag(false)
                Text("Créer un compte").tag(true)
            }
            .pickerStyle(.segmented)
            TextField("Adresse e-mail", text: $email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField(newAccount ? "Mot de passe (10 caractères au moins)" : "Mot de passe", text: $password)
                .textContentType(newAccount ? .newPassword : .password)
        } header: {
            Text("Compte Forge")
        } footer: {
            Text("Le compte sert seulement à l'IA en ligne. Il garde ton adresse e-mail, jamais tes scans ni tes pièces. Les Mots de passe de l'iPhone peuvent créer et retenir le mot de passe.")
        }
        Section {
            Button { Task { await submit() } } label: {
                HStack {
                    Text(newAccount ? "Créer mon compte" : "Me connecter").bold()
                    Spacer()
                    if busy { ProgressView() }
                }
            }
            .disabled(!email.contains("@") || password.count < (newAccount ? 10 : 1))
            if !newAccount {
                Button("Mot de passe perdu") { showForgot = true }
            }
        }
    }

    // MARK: Connecté

    @ViewBuilder private func signedIn(_ a: OnlineService.Account) -> some View {
        Section("Compte Forge") {
            LabeledContent("Adresse", value: a.email)
            if a.valide {
                Label("Adresse validée", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.success)
            } else {
                Label("Adresse à valider : ouvre le lien reçu par e-mail (pense aux indésirables), puis tire pour actualiser.", systemImage: "envelope.badge")
                    .foregroundStyle(Theme.accent)
            }
            LabeledContent("Offre", value: a.offre.capitalized)
            if let used = a.demandesDuMois, let quota = a.quota {
                LabeledContent("Demandes à l'IA ce mois-ci", value: "\(used) sur \(quota)")
            }
            if a.bloque {
                Label("Ce compte est suspendu. Écris-nous depuis Aide.", systemImage: "hand.raised").foregroundStyle(.red)
            }
        }
        Section {
            Button("Me déconnecter") { service.signOut(); info = nil; error = nil }
            Button("Supprimer mon compte", role: .destructive) { confirmDelete = true }
                .confirmationDialog("Supprimer ton compte Forge ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Supprimer mon compte", role: .destructive) { Task { await deleteAccount() } }
                    Button("Annuler", role: .cancel) {}
                } message: {
                    Text("Ton compte et ses données sont effacés du serveur. Tes projets restent sur ton iPhone.")
                }
        } footer: {
            Text("Les abonnements passeront par l'App Store, plus tard.")
        }
    }

    private func submit() async {
        busy = true
        defer { busy = false }
        error = nil
        info = nil
        let address = email.trimmingCharacters(in: .whitespaces)
        do {
            if newAccount {
                info = try await service.createAccount(email: address, password: password)
            }
            try await service.signIn(email: address, password: password)
            password = ""
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func deleteAccount() async {
        busy = true
        defer { busy = false }
        do {
            info = try await service.deleteAccount()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Mot de passe perdu : un code à 6 chiffres arrive par e-mail, puis on choisit un nouveau mot de passe.
struct ForgotPasswordView: View {
    @State var email: String
    @State private var code = ""
    @State private var password = ""
    @State private var codeSent = false
    @State private var info: String?
    @State private var error: String?
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Adresse e-mail", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(codeSent ? "Renvoyer un code" : "Recevoir un code") { Task { await sendCode() } }
                        .disabled(!email.contains("@") || busy)
                }
                if codeSent {
                    Section {
                        TextField("Code à 6 chiffres", text: $code)
                            .textContentType(.oneTimeCode)
                            .keyboardType(.numberPad)
                        SecureField("Nouveau mot de passe (10 caractères au moins)", text: $password)
                            .textContentType(.newPassword)
                        Button("Changer le mot de passe") { Task { await change() } }
                            .bold()
                            .disabled(code.count != 6 || password.count < 10 || busy)
                    }
                }
                if let info { Section { Text(info).foregroundStyle(Theme.accent) } }
                if let error { Section { Text(error).foregroundStyle(.red) } }
            }
            .navigationTitle("Mot de passe perdu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }

    private func sendCode() async {
        busy = true
        defer { busy = false }
        do {
            info = try await OnlineService.shared.forgotPassword(email: email.trimmingCharacters(in: .whitespaces))
            error = nil
            codeSent = true
        } catch { self.error = error.localizedDescription }
    }

    private func change() async {
        busy = true
        defer { busy = false }
        do {
            let message = try await OnlineService.shared.changePassword(
                email: email.trimmingCharacters(in: .whitespaces), code: code.trimmingCharacters(in: .whitespaces), newPassword: password)
            info = message
            error = nil
            try? await Task.sleep(for: .seconds(1.5))
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
