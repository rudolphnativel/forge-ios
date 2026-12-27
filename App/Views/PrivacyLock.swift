import DesignSystem
import LocalAuthentication
import SwiftData
import SwiftUI

/// Protéger les données (F-48) : l'app peut se verrouiller par Face ID. Rien ne quitte l'iPhone.
struct PrivacyLock: ViewModifier {
    @AppStorage("verrouFaceID") private var enabled = false
    @Environment(\.scenePhase) private var phase
    @State private var unlocked = false

    func body(content: Content) -> some View {
        ZStack {
            content
            if enabled && !unlocked {
                VStack(spacing: 18) {
                    Image(systemName: "lock.fill").font(.system(size: 48)).foregroundStyle(Theme.accent)
                    Text("Forge est verrouillée").font(.title2.bold())
                    Text("Tes scans de personnes et de maisons sont protégés.").foregroundStyle(.secondary)
                    PrimaryButton("Déverrouiller", systemImage: "faceid") { unlock() }
                        .padding(.horizontal, 40)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background)
                .onAppear { unlock() }
            }
        }
        .onChange(of: phase) { _, p in if p == .background { unlocked = false } }
    }

    private func unlock() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            unlocked = true
            return
        }
        Task {
            let ok = (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Ouvre Forge")) ?? false
            unlocked = ok
        }
    }
}

extension View {
    func privacyLock() -> some View { modifier(PrivacyLock()) }
}

/// Réglages de confidentialité : verrou Face ID et « Tout effacer ».
struct PrivacySettings: View {
    @AppStorage("verrouFaceID") private var lock = false
    @Environment(\.modelContext) private var context
    @State private var confirmErase = false
    @State private var erased = false

    var body: some View {
        Section {
            Toggle(isOn: $lock) {
                Label("Verrouiller Forge par Face ID", systemImage: "faceid")
            }
            .tint(Theme.accent)
            Button(role: .destructive) { confirmErase = true } label: {
                Label(erased ? "Tout est effacé" : "Tout effacer", systemImage: "trash")
            }
            .disabled(erased)
            .confirmationDialog("Effacer tous les projets, personnages et réglages d'atelier ?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Tout effacer", role: .destructive) { eraseAll() }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("C'est définitif. Les fichiers déjà exportés dans Fichiers ne sont pas touchés.")
            }
        } header: {
            Text("Confidentialité")
        } footer: {
            Text("Tes scans restent sur ton iPhone. Rien n'est envoyé sans ton accord.")
        }
    }

    private func eraseAll() {
        try? context.delete(model: Project.self)
        try? context.save()
        try? FileManager.default.removeItem(at: CharacterStore.directory)
        UserDefaults.standard.removeObject(forKey: "atelier")
        erased = true
    }
}
