import DesignSystem
import ScanKit
import SwiftUI

/// Réglages › Scans : place prise par les scans en cours et les essais gardés, et tout nettoyer.
struct ScansSettingsView: View {
    @State private var draftsSize: Int64 = 0
    @State private var takesSize: Int64 = 0
    @State private var draftCount = 0
    @State private var free: Int64?
    @State private var confirm = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Scans en cours", value: "\(draftCount) · \(bytes(draftsSize))")
                LabeledContent("Essais gardés", value: bytes(takesSize))
                if let free {
                    LabeledContent("Place libre sur l'iPhone", value: bytes(free))
                }
            } footer: {
                Text("Un scan en cours garde ses photos pour relancer le calcul sans refaire le tour. Il est effacé quand la pièce est prête, ou au bout de 7 jours. Les essais gardés sont dans Fichiers › Sur mon iPhone › Forge › Essais.")
            }
            Section {
                Button("Tout nettoyer", systemImage: "trash", role: .destructive) { confirm = true }
            }
        }
        .navigationTitle("Scans")
        .onAppear(perform: refresh)
        .confirmationDialog("Effacer les scans en cours et les essais gardés ?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Tout effacer", role: .destructive) {
                ScanDrafts.removeAll()
                refresh()
            }
        }
    }

    private func refresh() {
        draftsSize = ScanDrafts.draftsSize
        takesSize = ScanDrafts.takesSize
        draftCount = ScanDrafts.draftCount
        free = ScanDrafts.freeBytes
    }

    private func bytes(_ n: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }
}
