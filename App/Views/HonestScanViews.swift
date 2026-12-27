import DesignSystem
import GeometryKit
import SwiftUI

/// Étiquette « ce que vaut ton scan » (F-05).
struct ConfidenceBadge: View {
    let confidence: ScanConfidence

    var body: some View {
        Label(confidence.title, systemImage: icon)
            .font(.subheadline.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .glassEffect(.regular, in: .capsule)
            .accessibilityHint(confidence.explanation)
    }

    private var icon: String {
        switch confidence {
        case .formOnly: "exclamationmark.triangle.fill"
        case .goodToPlace: "hand.thumbsup.fill"
        case .goodToFit: "checkmark.seal.fill"
        }
    }

    private var color: Color {
        switch confidence {
        case .formOnly: Theme.warning
        case .goodToPlace: Theme.accent
        case .goodToFit: Theme.success
        }
    }
}

/// Le scan ne suffit pas : il devient un plan de mesure (F-06). Le dessin montre où poser
/// le pied à coulisse ; la cote saisie remet la forme à la bonne taille.
struct MeasurementPlanView: View {
    let contour: Contour
    let onMeasured: (Contour) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var width: Double?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ContourSketch(contour: contour)
                        .frame(height: 220)
                        .listRowBackground(Color.clear)
                } footer: {
                    Text("Mesure ici : pose les becs du pied à coulisse à l'intérieur du trou, sur la plus grande largeur (flèche orange).")
                }
                Section("Cote mesurée") {
                    HStack {
                        Text("Largeur")
                        Spacer()
                        TextField("mm", value: $width, format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focused)
                            .frame(width: 100)
                        Text("mm").foregroundStyle(.secondary)
                    }
                    LabeledContent("Au scan", value: Measure.mm(contour.size.x))
                }
                Section {
                    Button {
                        if let w = width, w > 1 { onMeasured(contour.scaled(toWidth: w)) }
                        dismiss()
                    } label: {
                        Label("Appliquer la cote", systemImage: "checkmark").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
                    .disabled((width ?? 0) <= 1)
                }
                .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Plan de mesure")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { focused = false }
                }
            }
        }
    }
}

/// Dessin du contour avec la flèche de mesure sur la plus grande largeur.
struct ContourSketch: View {
    let contour: Contour
    var showArrow = true

    var body: some View {
        Canvas { ctx, size in
            let b = contour.bounds
            let w = max(b.max.x - b.min.x, 1), h = max(b.max.y - b.min.y, 1)
            let s = min(size.width * 0.8 / w, size.height * 0.7 / h)
            let cx = size.width / 2, cy = size.height / 2
            func pt(_ p: Vec2) -> CGPoint {
                CGPoint(x: cx + (p.x - (b.min.x + b.max.x) / 2) * s, y: cy - (p.y - (b.min.y + b.max.y) / 2) * s)
            }
            var path = Path()
            if let first = contour.points.first {
                path.move(to: pt(first))
                for p in contour.points.dropFirst() { path.addLine(to: pt(p)) }
                path.closeSubpath()
            }
            ctx.stroke(path, with: .color(.primary), lineWidth: 2)
            guard showArrow else { return }
            let y = cy
            let left = CGPoint(x: cx - w * s / 2, y: y), right = CGPoint(x: cx + w * s / 2, y: y)
            var arrow = Path()
            arrow.move(to: left); arrow.addLine(to: right)
            for (tip, dir) in [(left, 1.0), (right, -1.0)] {
                arrow.move(to: tip); arrow.addLine(to: CGPoint(x: tip.x + 10 * dir, y: tip.y - 6))
                arrow.move(to: tip); arrow.addLine(to: CGPoint(x: tip.x + 10 * dir, y: tip.y + 6))
            }
            ctx.stroke(arrow, with: .color(Theme.accent), lineWidth: 3)
        }
    }
}

/// Vérifier avant d'imprimer (F-19) : le contour de la pièce dessiné à taille réelle sur l'écran.
/// On pose l'objet ou le vieux cache dessus pour comparer, sans rien imprimer.
struct LifeSizeView: View {
    let contour: Contour
    @Environment(\.dismiss) private var dismiss
    /// Points d'écran par millimètre, réglables si la barre de 50 mm ne tombe pas juste.
    @AppStorage("pointsParMm") private var pointsPerMm: Double = LifeSizeView.defaultPointsPerMm

    /// Hypothèse : écran d'environ 460 pixels par pouce et 3 pixels par point, soit environ 6 points par mm.
    static let defaultPointsPerMm = 460.0 / 3.0 / 25.4

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Text("Pose l'objet sur l'écran : le trait orange est la taille réelle du bouchon.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 20)
                Canvas { ctx, size in
                    let b = contour.bounds
                    let c = Vec2((b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2)
                    var path = Path()
                    for (i, p) in contour.points.enumerated() {
                        let q = CGPoint(x: size.width / 2 + (p.x - c.x) * pointsPerMm, y: size.height / 2 - (p.y - c.y) * pointsPerMm)
                        if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
                    }
                    path.closeSubpath()
                    ctx.stroke(path, with: .color(Theme.accent), lineWidth: 2)
                }
                .frame(maxHeight: .infinity)
                VStack(spacing: 6) {
                    Rectangle().fill(.primary).frame(width: 50 * pointsPerMm, height: 3)
                    Text("Cette barre fait 50 mm. Vérifie-la avec une règle.").font(.footnote)
                    Stepper("Ajuster la barre", value: $pointsPerMm, in: 4...9, step: 0.02)
                        .font(.footnote)
                        .padding(.horizontal, 20)
                }
                .padding(.bottom, 16)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Taille réelle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }
}

/// L'empreinte en pâte (F-07) : pour un trou trop petit ou trop caché pour le scan.
struct ImprintGuide: View {
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Label("Trou trop petit ou caché ?", systemImage: "hand.raised.fingers.spread")
                    .font(.headline).foregroundStyle(Theme.accent)
                Text("1. Enfonce un peu de pâte à modeler dans le trou.\n2. Retire-la doucement : elle a pris la forme du trou.\n3. Mesure l'empreinte au pied à coulisse et entre les cotes ci-dessous.")
                    .font(.subheadline)
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
    }
}

/// Le feutre (F-18) : on touche sur le dessin l'endroit où la pièce frotte.
/// Astuce affichée : passe du feutre sur la pièce, essaie-la, et regarde où le feutre s'est effacé.
struct RubSpotView: View {
    let contour: Contour
    let onSpot: (Vec2) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var spot: Vec2?

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Text("Passe du feutre sur le bord de la pièce, essaie-la, puis retire-la : là où le feutre s'est effacé, ça frotte. Touche cet endroit sur le dessin.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 20)
                GeometryReader { geo in
                    let map = SketchMapping(contour: contour, size: geo.size)
                    ZStack {
                        ContourSketch(contour: contour, showArrow: false)
                        if let s = spot {
                            Circle().stroke(Theme.accent, lineWidth: 3)
                                .frame(width: 10 * map.scale, height: 10 * map.scale)
                                .position(map.point(s))
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { location in spot = map.nearestContourPoint(to: location) }
                }
                PrimaryButton("Retirer 0,1 mm ici", systemImage: "scissors") {
                    if let s = spot { onSpot(s) }
                    dismiss()
                }
                .disabled(spot == nil)
                .padding(.horizontal, 20).padding(.bottom, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Où ça frotte ?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }
}

/// Passage des millimètres du contour aux points du dessin (même cadrage que `ContourSketch`).
struct SketchMapping {
    let contour: Contour
    let size: CGSize

    var scale: Double {
        let b = contour.bounds
        let w = max(b.max.x - b.min.x, 1), h = max(b.max.y - b.min.y, 1)
        return min(size.width * 0.8 / w, size.height * 0.7 / h)
    }

    private var center: Vec2 {
        let b = contour.bounds
        return Vec2((b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2)
    }

    func point(_ p: Vec2) -> CGPoint {
        CGPoint(x: size.width / 2 + (p.x - center.x) * scale, y: size.height / 2 - (p.y - center.y) * scale)
    }

    func nearestContourPoint(to location: CGPoint) -> Vec2? {
        let p = Vec2(center.x + (location.x - size.width / 2) / scale, center.y - (location.y - size.height / 2) / scale)
        return contour.points.min { $0.distance(to: p) < $1.distance(to: p) }
    }
}
