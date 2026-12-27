import SwiftUI
#if canImport(ARKit)
import ARKit
#endif

/// Forge est faite pour les iPhone Pro à partir du 15 (choix du client, 27/12) : LiDAR et puce A17 Pro ou plus récente.
/// Sur un autre iPhone, l'app s'ouvre quand même, mais prévient que le scan ne marchera pas bien.
enum DeviceSupport {
    /// Identifiant du modèle, par exemple « iPhone16,1 » pour l'iPhone 15 Pro.
    static var modelIdentifier: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// Premier nombre de l'identifiant : 16 pour la génération iPhone 15, 17 pour la 16, etc.
    static func generation(of identifier: String) -> Int? {
        guard identifier.hasPrefix("iPhone") else { return nil }
        return Int(identifier.dropFirst("iPhone".count).prefix { $0.isNumber })
    }

    static var hasLiDAR: Bool {
        #if canImport(ARKit) && !targetEnvironment(simulator)
        ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
        #else
        true
        #endif
    }

    /// Vrai sur un iPhone 15 Pro, 15 Pro Max ou un iPhone Pro plus récent (le LiDAR n'existe que sur les Pro).
    static var isSupported: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        guard let g = generation(of: modelIdentifier) else { return false }
        return g >= 16 && hasLiDAR
        #endif
    }
}

/// Prévient une fois, au premier lancement, si l'iPhone n'est pas un Pro à partir du 15.
struct DeviceSupportNotice: ViewModifier {
    @AppStorage("avertissementAppareilVu") private var seen = false
    @State private var show = false

    func body(content: Content) -> some View {
        content
            .onAppear { if !seen && !DeviceSupport.isSupported { show = true } }
            .alert("Forge est faite pour les iPhone Pro", isPresented: $show) {
                Button("J'ai compris") { seen = true }
            } message: {
                Text("Il faut un iPhone 15 Pro ou plus récent, avec son capteur LiDAR. Sur cet iPhone, les scans ne marcheront pas bien. Le reste de Forge reste utilisable.")
            }
    }
}

extension View {
    func deviceSupportNotice() -> some View { modifier(DeviceSupportNotice()) }
}
