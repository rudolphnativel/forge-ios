import CoreLocation
import DesignSystem
import GeometryKit
import SwiftUI

/// Terrain (F-53) : adresse → parcelle du cadastre, et nord à la boussole.
struct TerrainSection: View {
    @Binding var building: Building
    let onChange: () -> Void
    @State private var address = ""
    @State private var searching = false
    @State private var message: String?
    @State private var compass = Compass()
    @State private var askSend = false
    @AppStorage("adresseCadastreAcceptee") private var addressAccepted = false

    var body: some View {
        Section {
            if let p = building.parcel {
                LabeledContent("Parcelle", value: "\(p.section) \(p.number)")
                LabeledContent("Surface au cadastre", value: "\(Int(p.declaredArea)) m²")
                Text("Limites : " + p.sides.map { String(format: "%.2f m", $0 / 1000).replacingOccurrences(of: ".", with: ",") }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            HStack {
                TextField("Adresse du terrain", text: $address).textContentType(.fullStreetAddress)
                if searching { ProgressView() } else {
                    Button("Chercher") {
                        if addressAccepted { Task { await search() } } else { askSend = true }
                    }
                    .disabled(address.count < 5)
                }
            }
            if let message { Text(message).font(.footnote).foregroundStyle(Theme.accent) }
            HStack {
                Label(building.north.map { "Nord : \(Int($0))°" } ?? "Nord non relevé", systemImage: "location.north.line")
                Spacer()
                Button("Boussole") {
                    compass.read { heading in
                        // Le téléphone vise le haut du plan : le nord est à −cap dans le sens horaire.
                        building.north = (360 - heading).truncatingRemainder(dividingBy: 360)
                        onChange()
                    }
                }
                .buttonStyle(.glass)
            }
        } header: {
            Text("Terrain")
        } footer: {
            Text("Pour le nord : tiens l'iPhone à plat, le haut pointé vers le haut du plan (le premier mur relevé), puis touche Boussole. L'adresse est envoyée seulement au cadastre public (IGN). Le cadastre n'est pas une limite garantie.")
        }
        .alert("Ce qui part de ton iPhone", isPresented: $askSend) {
            Button("Envoyer l'adresse") {
                addressAccepted = true
                Task { await search() }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Seule l'adresse tapée part au cadastre public (IGN), pour trouver ta parcelle. Tes plans, tes photos et tes relevés restent sur ton iPhone.")
        }
    }

    private func search() async {
        searching = true; defer { searching = false }
        message = nil
        do {
            guard let u = Cadastre.geocodeURL(address) else { return }
            let (d, _) = try await URLSession.shared.data(from: u)
            guard let a = Cadastre.parseAddress(d) else { message = "Adresse introuvable."; return }
            guard let pu = Cadastre.parcelURL(longitude: a.longitude, latitude: a.latitude) else { return }
            let (pd, _) = try await URLSession.shared.data(from: pu)
            guard let p = Cadastre.parseParcel(pd, origin: a) else { message = "Aucune parcelle à cette adresse : \(a.label)."; return }
            building.parcel = p
            message = "Trouvé : \(a.label)."
            onChange()
        } catch {
            message = "Pas de réseau : réessaie plus tard."
        }
    }
}

/// Lecture ponctuelle du cap magnétique.
@MainActor final class Compass: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var done: ((Double) -> Void)?

    func read(_ completion: @escaping (Double) -> Void) {
        guard CLLocationManager.headingAvailable() else { return }
        done = completion
        manager.delegate = self
        manager.startUpdatingHeading()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard newHeading.headingAccuracy >= 0 else { return }
        manager.stopUpdatingHeading()
        done?(newHeading.magneticHeading)
        done = nil
    }
}

/// Maison neuve (F-52) et extension (F-33) : une description en français devient des salles.
struct ImagineSection: View {
    @Binding var building: Building
    let onChange: () -> Void
    @State private var description = ""
    @State private var program = HouseProgram()
    @State private var showProgram = false
    @State private var extensionText = ""
    @State private var message: String?

    var body: some View {
        Section {
            if building.rooms.isEmpty {
                TextField("Ex. plain-pied, 3 chambres, garage, toit 2 pans", text: $description, axis: .vertical)
                Button("Préparer le programme", systemImage: "wand.and.stars") {
                    program = HouseProgram.parse(description); showProgram = true
                }
                .disabled(description.isEmpty)
                if showProgram {
                    Stepper("Niveaux : \(program.levels)", value: $program.levels, in: 1...3)
                    Stepper("Chambres : \(program.bedrooms)", value: $program.bedrooms, in: 0...8)
                    Stepper("Salles de bain : \(program.bathrooms)", value: $program.bathrooms, in: 1...4)
                    Toggle("Garage", isOn: $program.garage).tint(Theme.accent)
                    Toggle("Bureau", isOn: $program.office).tint(Theme.accent)
                    Picker("Toit", selection: $program.roof) {
                        ForEach(HouseProgram.Roof.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Button("Dessiner la maison", systemImage: "pencil.and.ruler") {
                        let name = building.name
                        building = program.layout(wallThickness: building.wallThickness)
                        building.name = name == "Ma maison" ? "Maison imaginée" : name
                        onChange()
                    }
                }
            } else {
                TextField("Ex. une chambre de 12 m², un garage de 20 m², un porche de 4 m²", text: $extensionText)
                Button("Ajouter l'extension", systemImage: "plus.square.dashed") {
                    if building.addExtension(extensionText) != nil {
                        extensionText = ""; message = nil; onChange()
                    } else {
                        message = "Donne la surface, par exemple « bureau de 10 m² »."
                    }
                }
                .disabled(extensionText.isEmpty)
                if building.createdFootprint > 0 {
                    LabeledContent("Emprise au sol créée", value: String(format: "%.1f m²", building.createdFootprint).replacingOccurrences(of: ".", with: ","))
                }
                if building.createdArea > 0 {
                    LabeledContent("Surface de plancher créée", value: String(format: "%.1f m²", building.createdArea).replacingOccurrences(of: ".", with: ","))
                }
                if let message { Text(message).font(.footnote).foregroundStyle(Theme.accent) }
            }
        } header: {
            Text(building.rooms.isEmpty ? "Imaginer une maison neuve" : "Imaginer une extension")
        } footer: {
            Text("Les salles du projet sont en orange sur le plan, l'existant en gris. Retouche-les ensuite comme les autres salles.")
        }
    }
}

/// Dossier de mairie (F-34) : type probable, pièces, relecture de forme, case « J'ai vérifié ».
struct DossierView: View {
    @Binding var building: Building
    @State private var newHouse = false
    @State private var urban: Int = 2   // 0 oui, 1 non, 2 je ne sais pas
    @State private var checked = false
    @State private var file: URL?

    var body: some View {
        let advice = PermitRules.advice(newHouse: newHouse,
                                        created: newHouse ? building.totalFloorArea : building.createdForThresholds,
                                        totalAfter: building.totalFloorArea,
                                        urbanZone: urban == 2 ? nil : urban == 0)
        List {
            Section("Trois questions") {
                Picker("Projet", selection: $newHouse) {
                    Text("Extension").tag(false); Text("Maison neuve").tag(true)
                }
                Picker("Zone urbaine du plan local d'urbanisme ?", selection: $urban) {
                    Text("Oui").tag(0); Text("Non").tag(1); Text("Je ne sais pas").tag(2)
                }
                LabeledContent(newHouse ? "Surface de plancher" : "Surface créée (plancher ou emprise, la plus grande)", value: String(format: "%.1f m²", newHouse ? building.totalFloorArea : building.createdForThresholds).replacingOccurrences(of: ".", with: ","))
            }
            Section {
                Text(advice.kind.label).font(.title3.bold())
                Text(advice.reason)
                if advice.architectRequired {
                    Label("Plus de 150 m² au total : un architecte doit signer le dossier. Forge s'arrête là.", systemImage: "exclamationmark.octagon")
                        .foregroundStyle(.red)
                }
                Text("Dossier probable : vérifie en mairie, c'est elle qui fait foi.").font(.footnote).foregroundStyle(.secondary)
            }
            let issues = PermitRules.formIssues(building)
            if !issues.isEmpty {
                Section("À compléter") {
                    ForEach(issues, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.accent) }
                }
            }
            Section("Pièces du dossier") {
                ForEach(PermitRules.documents(for: advice.kind), id: \.code) { doc in
                    LabeledContent("\(doc.code) \(doc.title)", value: state(doc.code))
                }
            }
            if !advice.architectRequired, advice.kind != .none {
                Section {
                    Toggle("J'ai vérifié ce plan (moi ou un professionnel)", isOn: $checked).tint(Theme.accent)
                    if checked, let file {
                        HouseShareButton(title: "Exporter le plan de masse (SVG au 1/200)", file: file)
                    }
                } footer: {
                    Text("Forge aide à préparer les plans, sans responsabilité sur leur contenu : ils doivent être relus et validés par toi ou un professionnel avant tout dépôt.")
                }
            }
        }
        .navigationTitle("Dossier de mairie")
        .task(id: checked) { write() }
    }

    private func state(_ code: String) -> String {
        if code.hasSuffix("2") { return building.parcel == nil ? "Parcelle manquante" : "Prêt à relire" }
        if code == "PCMI4" { return "À rédiger" }
        if code.hasSuffix("7") || code.hasSuffix("8") { return "Photo à prendre" }
        return "À faire"
    }

    private func write() {
        guard checked, let svg = building.siteSVG(scale: 200) else { file = nil; return }
        let url = FileManager.default.temporaryDirectory.appending(path: "\(building.name) plan de masse 1-200.svg")
        try? svg.data(using: .utf8)?.write(to: url, options: .atomic)
        file = url
    }
}
