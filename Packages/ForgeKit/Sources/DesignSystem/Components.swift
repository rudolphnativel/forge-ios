#if canImport(SwiftUI)
import SwiftUI

/// Grand bouton d'action principale, en verre teinté de la couleur d'accent.
public struct PrimaryButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    public init(_ title: String, systemImage: String, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.accent)
        .controlSize(.large)
    }
}

/// Bouton secondaire en verre clair.
public struct GlassButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    public init(_ title: String, systemImage: String, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.glass)
        .controlSize(.large)
    }
}

/// Carte posée sur le fond, coins arrondis, ombre douce.
public struct Card<Content: View>: View {
    let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        content
            .padding(Theme.spacing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.cornerRadius))
            .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }
}

/// Cote de contrôle : « Ø 18,4 mm ± 0,5 », toujours visible sur une pièce.
public struct MeasureBadge: View {
    let label: String
    let value: Double
    let tolerance: Double?

    public init(_ label: String, value: Double, tolerance: Double? = nil) {
        self.label = label
        self.value = value
        self.tolerance = tolerance
    }

    public var body: some View {
        HStack(spacing: 6) {
            Text(label).foregroundStyle(.secondary)
            Text(Measure.mm(value)).monospacedDigit().fontWeight(.semibold)
            if let t = tolerance {
                Text("± " + Measure.mm(t)).foregroundStyle(.secondary).font(.caption)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
    }
}

/// Curseur de réglage avec libellé et valeur en millimètres.
public struct MillimeterSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double = 0.1) {
        self.title = title
        self._value = value
        self.range = range
        self.step = step
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(Measure.mm(value, decimals: step < 0.1 ? 2 : 1))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            Slider(value: $value, in: range, step: step)
                .tint(Theme.accent)
        }
        .sensoryFeedback(.selection, trigger: value)
    }
}

/// Bandeau d'aide court pendant le scan (« Approche-toi du bord gauche »).
public struct HintBanner: View {
    let text: String
    let systemImage: String

    public init(_ text: String, systemImage: String = "hand.point.up.left") {
        self.text = text
        self.systemImage = systemImage
    }

    public var body: some View {
        Label(text, systemImage: systemImage)
            .font(.callout.weight(.medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// Anneau de couverture du scan, qui se remplit autour de l'objet.
public struct CoverageRing: View {
    let progress: Double

    public init(progress: Double) { self.progress = progress }

    public var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.25), lineWidth: 8)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(progress >= 1 ? Theme.success : Theme.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(Theme.spring, value: progress)
            if progress >= 1 {
                Image(systemName: "checkmark").font(.title2.bold()).foregroundStyle(Theme.success)
            }
        }
        .frame(width: 64, height: 64)
        .sensoryFeedback(.success, trigger: progress >= 1)
    }
}
#endif
