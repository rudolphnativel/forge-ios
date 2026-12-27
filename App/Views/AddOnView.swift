import DesignSystem
import GeometryKit
import SwiftData
import SwiftUI

/// Ajouter à un objet (F-13, F-14, F-15) : on part de l'objet qu'on a (une bouteille, un paquet, un robot),
/// on donne une ou deux cotes, et GeometryKit dessine la pièce qui s'y ajoute.
struct AddOnView: View {
    enum Family: String, CaseIterable, Identifiable {
        case bottleCap = "Bouchon de bouteille"
        case bagClip = "Pince de paquet"
        case fairing = "Carénage de robot"
        case storeBought = "Vis ou rondelle ?"
        var id: String { rawValue }

        var systemImage: String {
            switch self {
            case .bottleCap: "waterbottle"
            case .bagClip: "bag"
            case .fairing: "figure.walk"
            case .storeBought: "screwdriver"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @State private var family: Family = .bottleCap
    // Bouteille
    @State private var neckDiameter: Double = 27.4
    @State private var neckPitch: Double?
    // Paquet
    @State private var bagWidth: Double = 150
    // Robot
    @State private var limbLength: Double = 80
    @State private var limbDiameter: Double = 24
    @State private var jointAngle: Double = 90
    @State private var scaleCount = 3
    // Vis ou rondelle
    @State private var screwDiameter: Double = 4
    @State private var washerOuter: Double?

    @State private var showExport = false
    @State private var saved = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if family != .storeBought {
                MeshPreview(mesh: mesh, autoRotate: true)
                    .frame(maxHeight: .infinity)
                    .background(Theme.background)
            }
            Form {
                Section {
                    Picker("Ce que tu ajoutes", selection: $family) {
                        ForEach(Family.allCases) { Label($0.rawValue, systemImage: $0.systemImage).tag($0) }
                    }
                }
                switch family {
                case .bottleCap: bottleSection
                case .bagClip: bagSection
                case .fairing: fairingSection
                case .storeBought: storeSection
                }
            }
            .frame(height: family == .storeBought ? nil : 330)
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Ajouter à un objet")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: family) { saved = false }
        .toolbar {
            if family != .storeBought {
                ToolbarItem(placement: .bottomBar) {
                    Button(saved ? "Enregistré" : "Enregistrer", systemImage: saved ? "checkmark" : "tray.and.arrow.down") { save() }
                        .disabled(mesh.isEmpty || saved)
                }
                ToolbarSpacer(.flexible, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) {
                    Button("Exporter", systemImage: "square.and.arrow.up") { showExport = true }
                        .buttonStyle(.glassProminent).tint(Theme.accent)
                        .disabled(mesh.isEmpty)
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("OK") { focused = false }
            }
        }
        .sheet(isPresented: $showExport) {
            ExportPanel(mesh: mesh, name: name).presentationDetents([.medium, .large])
        }
    }

    // MARK: Sections

    @ViewBuilder private var bottleSection: some View {
        Section {
            field("Diamètre du filet", value: $neckDiameter)
            optionalField("Pas (si tu le connais)", value: $neckPitch)
            if let neck {
                Label("Goulot reconnu : \(neck.name)", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.success)
            } else {
                Label("Goulot non reconnu : vérifie le diamètre au pied à coulisse, sur le haut du filet.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.warning)
            }
        } header: {
            Text("La bouteille")
        } footer: {
            Text("On ne scanne pas un filet : on reconnaît le goulot normalisé. Le bouchon n'est pas garanti pour le contact alimentaire : les stries d'impression retiennent les bactéries.")
        }
    }

    @ViewBuilder private var bagSection: some View {
        Section {
            field("Largeur du paquet", value: $bagWidth)
        } header: {
            Text("Le paquet")
        } footer: {
            Text("Roule le haut du paquet, glisse-le dans la fente fine : la boucle fait ressort. Imprime en PETG pour qu'elle ne casse pas.")
        }
    }

    @ViewBuilder private var fairingSection: some View {
        Section {
            field("Longueur du segment", value: $limbLength)
            field("Diamètre du segment", value: $limbDiameter)
            HStack {
                Text("Angle de l'articulation")
                Spacer()
                Text("\(Int(jointAngle))°").monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: $jointAngle, in: 0...170, step: 5).tint(Theme.accent)
            Stepper("Écailles : \(scaleCount)", value: $scaleCount, in: 1...6)
            LabeledContent("Laissé libre près de l'articulation", value: Measure.mm(Fairing.freeLength(for: segment)))
        } header: {
            Text("Le segment du robot")
        } footer: {
            Text("Les écailles se chevauchent et s'arrêtent avant l'articulation, avec 3 mm de marge, pour ne jamais gêner le mouvement.")
        }
    }

    @ViewBuilder private var storeSection: some View {
        Section {
            field("Diamètre de la vis", value: $screwDiameter)
            if let advice = StoreBoughtAdvice.advice(forScrewDiameter: screwDiameter) {
                Label(advice, systemImage: "cart").font(.subheadline)
            } else {
                Text("Pas une taille de vis courante : une pièce imprimée peut convenir.").font(.subheadline).foregroundStyle(.secondary)
            }
        } header: {
            Text("Une vis")
        }
        Section {
            optionalField("Diamètre extérieur de la rondelle", value: $washerOuter)
            if let outer = washerOuter, let advice = StoreBoughtAdvice.advice(forWasherInner: screwDiameter + 0.3, outer: outer) {
                Label(advice, systemImage: "cart").font(.subheadline)
            }
        } header: {
            Text("Une rondelle (trou de la vis ci-dessus)")
        } footer: {
            Text("Une vis ou une rondelle du commerce coûte quelques centimes et tient bien mieux qu'une pièce imprimée.")
        }
    }

    // MARK: Pièce

    private var neck: BottleNeck? { BottleNeck.match(threadDiameter: neckDiameter, pitch: neckPitch) }

    private var segment: LimbSegment { LimbSegment(length: limbLength, diameter: limbDiameter, jointAngle: jointAngle) }

    private var mesh: Mesh {
        switch family {
        case .bottleCap:
            guard let neck else { return Mesh() }
            return AddOns.screwCap(for: neck)
        case .bagClip:
            guard bagWidth >= 20, bagWidth <= 240 else { return Mesh() }
            return AddOns.bagClip(bagWidth: bagWidth)
        case .fairing:
            // Les écailles côte à côte sur le plateau, couchées, pour l'impression.
            var plate = Mesh()
            for (i, scale) in Fairing.scales(for: segment, count: scaleCount).enumerated() {
                let flat = scale.mapped { Vec3($0.x, -$0.z, $0.y) }.placedOnBed()
                plate.append(flat.translated(by: Vec3(Double(i) * (limbDiameter + 20), 0, 0)))
            }
            return plate
        case .storeBought:
            return Mesh()
        }
    }

    private var name: String {
        switch family {
        case .bottleCap: "bouchon-bouteille"
        case .bagClip: "pince-paquet-\(Int(bagWidth))mm"
        case .fairing: "carenage-ecailles"
        case .storeBought: "piece"
        }
    }

    private var summary: String {
        switch family {
        case .bottleCap: neck.map { "Bouchon vissé, \($0.name)" } ?? "Bouchon"
        case .bagClip: "Pince pour paquet de \(Measure.mm(bagWidth, decimals: 0))"
        case .fairing: "\(scaleCount) écailles, segment \(Measure.mm(limbLength, decimals: 0)), articulation \(Int(jointAngle))°"
        case .storeBought: ""
        }
    }

    private func save() {
        context.insert(Project(name: family.rawValue, mode: .addOn, summary: summary, mesh: mesh))
        withAnimation(Theme.spring) { saved = true }
    }

    private func field(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                .focused($focused)
            Text("mm").foregroundStyle(.secondary)
        }
    }

    private func optionalField(_ title: String, value: Binding<Double?>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("–", value: value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                .focused($focused)
            Text("mm").foregroundStyle(.secondary)
        }
    }
}
