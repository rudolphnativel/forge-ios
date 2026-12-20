#if canImport(SwiftUI)
import SwiftUI

/// Couleurs, typographie et animations de Forge. Mode clair par défaut, sombre automatique.
public enum Theme {
    /// Couleur d'accent : réservée à l'action principale et à la pièce générée.
    /// Une seule constante à changer pour passer de l'orange « atelier » au bleu électrique.
    public static let accent = Color(light: 0xF26B1D, dark: 0xFF8A3D)

    /// Fond blanc cassé (clair) / anthracite (sombre).
    public static let background = Color(light: 0xF7F7F5, dark: 0x111113)
    /// Fond des cartes posées sur le fond.
    public static let surface = Color(light: 0xFFFFFF, dark: 0x1C1C1F)
    /// Gris céramique des pièces 3D.
    public static let ceramic = Color(light: 0xC9CACD, dark: 0x9C9EA3)
    public static let textPrimary = Color.primary
    public static let textSecondary = Color.secondary
    public static let success = Color(light: 0x2E9E5B, dark: 0x4CC47D)
    public static let warning = Color(light: 0xD98A00, dark: 0xFFB020)

    public static let cornerRadius: CGFloat = 22
    public static let spacing: CGFloat = 16

    /// Ressort standard de toutes les transitions.
    public static let spring = Animation.spring(response: 0.42, dampingFraction: 0.82)
    public static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.9)
}

public extension Color {
    /// Couleur qui s'adapte au mode clair ou sombre, à partir de deux valeurs hexadécimales.
    init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
        #else
        self.init(hex: light)
        #endif
    }

    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

#if canImport(UIKit)
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
#endif

/// Formatage des cotes à la française : « 18,4 mm ».
public enum Measure {
    public static func mm(_ value: Double, decimals: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)).locale(Locale(identifier: "fr_FR"))) + " mm"
    }

    public static func grams(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value < 10 ? 1 : 0)).locale(Locale(identifier: "fr_FR"))) + " g"
    }
}
#endif
