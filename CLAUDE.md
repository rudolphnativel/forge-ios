# Forge — règles pour Claude

App iPhone (LiDAR) qui fabrique des pièces imprimables en 3D : bouchons (Combler), pièce de comblement réglée par une consigne écrite (Réparer), jumeau symétrique (Miroir), copie (Copier), pièce décrite en français (Créer).

## Règles
- Swift 6, SwiftUI, iOS 26 minimum, iPhone uniquement. Design Liquid Glass, **mode clair par défaut**, accent orange atelier (`Theme.accent`).
- Textes de l'interface **en français**, tutoiement, phrases courtes, pas de jargon 3D.
- Toutes les cotes en **millimètres** dans GeometryKit. ScanKit convertit les mètres d'ARKit.
- L'IA ne dessine pas la forme : elle remplit une fiche technique (AIKit) et **GeometryKit construit la pièce aux cotes**. Pas de maillage génératif pour une pièce qui doit s'emboîter.
- Compte Apple Developer **gratuit** jusqu'à la phase 5 : pas d'achats intégrés, pas de Sign in with Apple, pas d'iCloud, pas de capacité payante. Export vers l'app Fichiers.
- Aucune dépendance externe non listée dans docs/DECISIONS.md.
- GeometryKit reste pur Swift (pas d'import Apple hors Foundation) : ses tests tournent sur Mac et Linux. Tout nouveau calcul géométrique a son test.
- Code propre à l'iPhone (ARKit, RealityKit, UIKit) derrière `#if os(iOS)` ou `#if canImport(...)` dans le paquet.

## Arborescence
- `App/` : cible iOS (dossier synchronisé : un fichier ajouté ici est compilé automatiquement).
- `Packages/ForgeKit/` : `GeometryKit` (contours, bouchons, miroir, export STL/3MF/OBJ), `ScanKit` (session LiDAR, relevé du bord, import de modèles), `AIKit` (assistant Foundation Models + lecture par règles), `DesignSystem` (couleurs, composants verre).
- `Config/Info.plist` : clés non générées (capacité ARKit, partage de fichiers).
- `docs/PLAN.md`, `docs/DECISIONS.md`.

## Commandes
- Tests : `cd Packages/ForgeKit && swift test`
- Compilation : `xcodebuild build -project Forge.xcodeproj -scheme Forge -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO`
- Installation sur l'iPhone : `xcodebuild -project Forge.xcodeproj -scheme Forge -destination 'platform=iOS,name=<nom de l'iPhone>' -allowProvisioningUpdates build` puis `xcrun devicectl device install app ...` (voir README).

## Consigne type
« Lis docs/PLAN.md et CLAUDE.md. Réalise la phase N. Termine par la liste de ce que je dois tester sur l'iPhone. »
