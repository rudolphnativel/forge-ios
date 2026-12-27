import AIKit
import DesignSystem
import GeometryKit
import SwiftData
import SwiftUI

/// Créer : on décrit la pièce en français, l'assistant embarqué en tire une fiche technique
/// et le moteur géométrique la fabrique aux cotes exactes.
struct CreateView: View {
    @Binding var path: NavigationPath
    @Environment(\.modelContext) private var context

    @State private var request = ""
    @State private var spec: PartSpec?
    @State private var mesh = Mesh()
    @State private var isThinking = false
    @State private var error: String?
    @State private var showExport = false
    @State private var saved = false
    @State private var showOnline = false
    @FocusState private var focused: Bool

    private let examples = [
        "Bouchon rond pour un trou de 18 mm, profondeur 6 mm",
        "Entretoise extérieur 12 mm, intérieur 6,2 mm, hauteur 15 mm",
        "Cache rectangulaire 40 x 20 mm affleurant",
        "Cale de 30 x 50 x 3 mm",
    ]

    var body: some View {
        VStack(spacing: 0) {
            if mesh.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Exemples").font(.headline)
                        ForEach(examples, id: \.self) { ex in
                            Button {
                                request = ex
                                Task { await generate() }
                            } label: {
                                Text(ex).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.glass)
                        }
                        Label(PartAssistant.isOnDeviceModelAvailable
                              ? "Compris par Apple Intelligence, sur ton iPhone, hors ligne."
                              : "Apple Intelligence indisponible : lecture simple de la demande (type de pièce + cotes).",
                              systemImage: "lock.shield")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                    }
                    .padding(20)
                }
            } else {
                ZStack(alignment: .top) {
                    MeshPreview(mesh: mesh, autoRotate: true)
                    if let s = spec {
                        Text(s.summary.isEmpty ? s.kind.displayName : s.summary)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .glassEffect(.regular, in: .capsule)
                            .padding(.top, 8)
                    }
                }
            }

            if let e = error {
                Label(e, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(Theme.warning).padding(.horizontal, 20)
            }
            if !request.trimmingCharacters(in: .whitespaces).isEmpty && !isThinking && (error != nil || !mesh.isEmpty) {
                Button("Demander à l'IA en ligne", systemImage: "network") {
                    if let term = SafetyRules.blockedTerm(in: request) { error = SafetyRules.refusal(for: term) } else { showOnline = true }
                }
                .font(.subheadline)
                .padding(.top, 6)
            }

            HStack(spacing: 10) {
                TextField("Décris la pièce, avec ses cotes", text: $request, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focused)
                    .padding(14)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
                Button {
                    Task { await generate() }
                } label: {
                    Image(systemName: isThinking ? "hourglass" : "arrow.up")
                        .font(.headline)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .disabled(request.trimmingCharacters(in: .whitespaces).isEmpty || isThinking)
            }
            .padding(16)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Créer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !mesh.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(saved ? "Enregistré" : "Enregistrer", systemImage: saved ? "checkmark" : "tray.and.arrow.down") {
                        context.insert(Project(name: spec?.kind.displayName ?? "Pièce", mode: .create, summary: spec?.summary ?? request, mesh: mesh))
                        saved = true
                    }
                    .disabled(saved)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Exporter", systemImage: "square.and.arrow.up") { showExport = true }
                }
            }
        }
        .sheet(isPresented: $showOnline) {
            OnlineAISheet(kind: "creer", instructions: OnlineAssistant.specInstructions, prompt: request) { answer in
                try apply(try OnlineAssistant.spec(fromJSON: answer))
                error = nil
            }
        }
        .sheet(isPresented: $showExport) {
            ExportPanel(mesh: mesh, name: spec?.kind.displayName ?? "Pièce")
                .presentationDetents([.medium, .large])
        }
        .sensoryFeedback(.success, trigger: mesh.triangles.count)
    }

    private func generate() async {
        focused = false
        isThinking = true
        error = nil
        defer { isThinking = false }
        // Pièces de sécurité refusées avant toute IA (F-49).
        if let term = SafetyRules.blockedTerm(in: request) {
            error = SafetyRules.refusal(for: term)
            return
        }
        do {
            try apply(try await PartAssistant().spec(for: request))
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// La fiche (de l'assistant de l'iPhone ou de l'IA en ligne) devient une pièce aux cotes.
    private func apply(_ s: PartSpec) throws {
        var built = try s.build()
        if s.kind == .roundPlug || s.kind == .rectangularPlug { built = PlugBuilder.printable(built) }
        withAnimation(Theme.spring) {
            spec = s
            mesh = built.placedOnBed()
            saved = false
        }
    }
}
