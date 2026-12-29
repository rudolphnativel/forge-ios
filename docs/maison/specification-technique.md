# Spécification technique : Forge, complément « maison relevée, extérieur, dossier de mairie, chauffe du scan »

État : rédigée le 29/12/2026 à partir de `specification.md` (parties 7, 8, 13, 14 ; F-29 à F-34, F-52, F-53, F-68, F-85 à F-110, F-97 ; parcours P4 et P4 bis), des échanges du cycle 4, de `materiaux/regles-janze.md` et du code de `main` (commit 85c42f8). À relire par le client. Mise à jour le 29/12/2026 (précision du client de 12 h 10) : deux maisons, à Janzé et à Saint-Pol-de-Léon, plusieurs bâtiments par utilisateur (2.3, R-25), les portes de la rue (F-111 : 2.19, R-24, E-41, T-24, M-57 à M-63). Mise à jour du 29/12/2026 (essai d'exactitude, cycle 4) : trous comblés pour la revue d'une salle, la porte posée et le contrôle des lucarnes (2.11, 2.13, R-26 à R-31, partie 5, M-64 à M-77, 13.1) ; maquettes dans `maquettes/`.

**Organisation.** Ce complément couvre 38 fonctionnalités : il est découpé en un **socle** (ce fichier) et trois lots.
- Ce fichier : parties 1 à 7 (noms, données, droits, règles, style, écrans, messages), 10, 12 et 13. Toute information n'est écrite qu'ici ; les lots la citent par son code (R-xx, M-xx, E-xx, T-xx, nom de structure).
- `specification-technique-lot-1-releve.md` : fiches d'écran, fiches de traitement et tests du relevé et de la maison revue (F-29, F-30, F-31, F-32, F-85 à F-91, F-96, F-98, F-100, F-102, F-108).
- `specification-technique-lot-2-exterieur-dossier.md` : idem pour l'extérieur et le dossier de mairie (F-33, F-34, F-52, F-53, F-93 à F-95, F-99, F-101, F-103 à F-107, F-109, F-110, F-111).
- `specification-technique-lot-3-chauffe.md` : idem pour la chauffe du scan de pièce et l'essai gardé (F-68, F-97).
Les parties 8, 9 et 11 sont dans les lots ; leur sommaire est plus bas, à leur place.

Conventions : « choix » = décision prise sans le client et qu'il verra ; « à vérifier » = version, limite ou comportement d'un service ou d'une API Apple non lu dans une documentation datée. Les textes entre « » sont affichés **exactement**. Les noms en `code` sont les noms Swift à utiliser.

---

## 1. Vue d'ensemble

### 1.1 Les morceaux

```
┌──────────────────────────── iPhone (15 Pro et suivants, iOS 26) ─────────────────────────────┐
│  App/Views/House/*  (SwiftUI, écrans E-01 à E-38)                                            │
│        │                                                                                     │
│        ├── Relevé Apple : RoomPlan (RoomCaptureView, StructureBuilder) + ARKit (ARWorldMap)  │
│        │     → ScanKit/HouseCapture.swift (nouveau)                                          │
│        ├── Images : Vision (rectangles, texte, visages), Core Image (redressement)           │
│        │     → App/Model/HouseImaging.swift (nouveau)                                        │
│        ├── Voix : Speech (SpeechTranscriber) → texte → AIKit/SpokenNumbers.swift (nouveau)   │
│        ├── Capteurs : CoreMotion (pente), CoreLocation (position et cap des photos)          │
│        ├── Moteur : GeometryKit (pur Swift, testé sur Linux et Mac)                          │
│        │     Building, Room, Wall, Opening, Fixture, Level, Facade, Roof, Dormer,           │
│        │     SurfaceReport, PermitRules, PLURule, PDFWriter, Homography                      │
│        └── Stockage local : Application Support/Maisons/<id>/ (fichiers protégés)            │
│                                                                                              │
└──────────────── seule l'adresse saisie sort de l'iPhone, en HTTPS ───────────────────────────┘
          │                                              │
          ▼                                              ▼
  IGN Géoplateforme (déjà utilisé)              API Carto IGN, module Géoportail de l'urbanisme
  data.geopf.fr/geocodage/search                apicarto.ign.fr/api/gpu (servitudes AC1 :
  data.geopf.fr/wfs/ows (parcelle)              abords de monuments historiques) — à vérifier
```

Le scan de pièce (FreeScanner, DepthFusion) n'est touché que par T-19 et T-20 (lot 3).

### 1.2 Outils et versions
| Outil | Version | Source |
|---|---|---|
| Swift | 6.0 (`SWIFT_VERSION = 6.0`), paquet `swift-tools-version: 6.2` | lu dans `Forge.xcodeproj/project.pbxproj` et `Packages/ForgeKit/Package.swift` le 29/12/2026 |
| Cible | iOS 26.0, iPhone seul, portrait | `IPHONEOS_DEPLOYMENT_TARGET = 26.0`, `UISupportedInterfaceOrientations = Portrait` |
| Xcode | 26 (numéro mineur : à vérifier sur le Mac du client) | — |
| RoomPlan `CapturedRoom` (Codable, `floors`, `story`, `openings`, `objects`, `export(to:exportOptions:)`) | iOS 16.0 et plus | [capturedroom.md](https://developer.apple.com/documentation/roomplan/capturedroom.md), lu le 29/12/2026 |
| RoomPlan `StructureBuilder`, `CapturedStructure` (Codable, export USDZ) | iOS 17.0 et plus | [structurebuilder.md](https://developer.apple.com/documentation/roomplan/structurebuilder.md), [capturedstructure.md](https://developer.apple.com/documentation/roomplan/capturedstructure.md), lus le 29/12/2026 |
| `RoomCaptureSession.stop(pauseARSession:)`, `init(arSession:)` | iOS 16.0 et plus | [roomcapturesession.md](https://developer.apple.com/documentation/roomplan/roomcapturesession.md), lu le 29/12/2026 |
| Plusieurs salles dans un repère commun, relocalisation par `ARWorldMap` | article Apple | [scanning-the-rooms-of-a-single-structure.md](https://developer.apple.com/documentation/roomplan/scanning-the-rooms-of-a-single-structure.md), lu le 29/12/2026 |
| Export USDZ `.mesh` (murs en polygone, ouvertures découpées, creux de cheminée) | iOS 16.0 et plus | [capturedroom/usdexportoptions.md](https://developer.apple.com/documentation/roomplan/capturedroom/usdexportoptions.md), lu le 29/12/2026 |
| Catégories d'objets RoomPlan (16 : bathtub, bed, chair, dishwasher, fireplace, oven, refrigerator, sink, sofa, stairs, storage, stove, table, television, toilet, washerDryer) | iOS 16.0 et plus | [category-swift.enum.md](https://developer.apple.com/documentation/roomplan/capturedroom/object/category-swift.enum.md), lu le 29/12/2026 |
| `ARWorldMap` (NSSecureCoding, `initialWorldMap`) | iOS 12.0 et plus | [arworldmap.md](https://developer.apple.com/documentation/arkit/arworldmap.md), lu le 29/12/2026 |
| `ProcessInfo.ThermalState` (nominal, fair, serious, critical) et `thermalStateDidChangeNotification` (lire `thermalState` avant de s'abonner) | iOS 11.0 et plus | [thermalstate-swift.enum.md](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.enum.md), [thermalstatedidchangenotification.md](https://developer.apple.com/documentation/foundation/processinfo/thermalstatedidchangenotification.md), lus le 29/12/2026 |
| Vision `VNDetectRectanglesRequest` | iOS 11.0 et plus | [vndetectrectanglesrequest.md](https://developer.apple.com/documentation/vision/vndetectrectanglesrequest.md), lu le 29/12/2026 |
| Core Image `CIPerspectiveCorrection` | disponibilité non indiquée sur la page : à vérifier | [ciperspectivecorrection.md](https://developer.apple.com/documentation/coreimage/ciperspectivecorrection.md), lu le 29/12/2026 |
| Vision `VNGenerateForegroundInstanceMaskRequest` (détourage) | iOS 17.0 et plus | [vngenerateforegroundinstancemaskrequest.md](https://developer.apple.com/documentation/vision/vngenerateforegroundinstancemaskrequest.md), lu le 29/12/2026 |
| Vision `VNRecognizeTextRequest` (texte d'une photo) ; français dans `supportedRecognitionLanguages()` : à vérifier sur l'iPhone | iOS 13.0 et plus | [vnrecognizetextrequest.md](https://developer.apple.com/documentation/vision/vnrecognizetextrequest.md), lu le 29/12/2026 |
| Speech `SpeechTranscriber` (fr-FR dans `supportedLocales` : à vérifier sur l'iPhone ; clé d'autorisation exigée : à vérifier) | iOS 26.0 et plus | [speechtranscriber.md](https://developer.apple.com/documentation/speech/speechtranscriber.md), lu le 29/12/2026 |
| `FileProtectionType` (`complete`, `completeUntilFirstUserAuthentication`) | iOS 2.0 et plus | [fileprotectiontype.md](https://developer.apple.com/documentation/foundation/fileprotectiontype.md), lu le 29/12/2026 |
| RealityKit `LowLevelMesh` (filet mis à jour sur place) | iOS 18.0 et plus | [lowlevelmesh.md](https://developer.apple.com/documentation/realitykit/lowlevelmesh.md), lu le 29/12/2026 |
| Détection de visages (`VNDetectFaceRectanglesRequest`), `CGImageDestination` (retrait de la position), `LAContext`, `CMMotionManager`, `CLLocationManager` | non relus pour ce document : à vérifier | — |
| Protection des données sur un compte Apple gratuit (attribut de fichier posé par l'app, sans capacité payante) | à vérifier sur l'iPhone du client (critère TI de F-99) | — |

Aucune dépendance externe nouvelle. À inscrire dans `docs/DECISIONS.md` (seul autre fichier du dépôt modifié par ce complément, en plus du code) : RoomPlan multi-salles + `ARWorldMap` ; API Carto GPU (servitudes) ; PDF écrit par GeometryKit sans bibliothèque ; Speech `SpeechTranscriber`.

### 1.3 Dossiers du code
| Dossier ou fichier | Rôle dans ce complément | Nouveau ou changé |
|---|---|---|
| `Packages/ForgeKit/Sources/GeometryKit/Building.swift` | `Building` v2, `Room`, `Wall`, `Opening`, `Fixture`, `Level`, `MeasuredValue` ; redessin par cote (T-06) ; épaisseurs (T-05) ; plan SVG/PDF par mur | changé |
| `GeometryKit/BuildingMigration.swift` | lecture de `Building` v1 (T-21) | nouveau |
| `GeometryKit/Surfaces.swift` | `SurfaceReport`, marges, seuils (T-08, T-09) | nouveau |
| `GeometryKit/Permit.swift` | `PermitRules` v2 : deux surfaces, travaux sans surface, pièces DPC (T-10) | changé |
| `GeometryKit/Parcel.swift` | parcelles voisines pour DPC1, `SitePlacement` (T-18, E-24) | changé |
| `GeometryKit/Facade.swift` | `Facade`, `Homography`, mise à l'échelle (T-12) | nouveau |
| `GeometryKit/Roof.swift` | `Roof`, `RoofWindow`, `Dormer`, surface créée par une lucarne (T-14, T-15) | nouveau |
| `GeometryKit/PLU.swift` | `PLURule`, `PLUCheck`, contrôles, vues sur le voisin (T-16) | nouveau |
| `GeometryKit/PDFWriter.swift` | PDF vectoriel A4/A3 à l'échelle, photos JPEG incluses (T-18) | nouveau |
| `GeometryKit/HouseProgram.swift` | `layout()` rend un `Building` v2 (F-52) | changé |
| `ScanKit/HouseCapture.swift` | session de relevé d'un niveau, carte du monde, `StructureBuilder`, conversion (T-01, T-02, T-03) — derrière `#if canImport(RoomPlan)` | nouveau |
| `ScanKit/FreeScanner.swift`, `GeometryKit/DepthFusion.swift` | réglages de chauffe (T-19) | changé |
| `ScanKit/TrialRecorder.swift` | journal « mesures seules » (T-20) | nouveau |
| `ScanKit/ThermalWatch.swift` | état de chaleur partagé, R-20 | nouveau |
| `AIKit/SpokenNumbers.swift` | lecture des cotes dictées (T-07) | nouveau |
| `AIKit/RoomInventory.swift` | lecture de l'inventaire dicté (« Salon, deux fenêtres, une cheminée ») | nouveau |
| `App/Model/HouseStore.swift` | fichiers de la maison, protection, corbeille (T-22) | nouveau |
| `App/Model/HouseImaging.swift` | redressement, pose de la porte, netteté, floutage, retrait de position (T-12, T-13, T-17) | nouveau |
| `App/Model/Project.swift` | champ `houseID` ; `building` lu depuis `HouseStore` | changé |
| `App/Views/House/HouseView.swift` | devient E-01 | changé |
| `App/Views/House/RoomScanSheet.swift` | remplacé par `LevelScanView.swift` (E-03) ; `RoomScanner.room(from:)` remplacé par T-02 | supprimé |
| `App/Views/House/DimensionsView.swift` | devient E-15 | changé |
| `App/Views/House/PlanView.swift` | devient E-19 ; le dessin passe dans `FloorPlanCanvas.swift` (E-08) | changé |
| `App/Views/House/HouseModelSheet.swift` | E-20, maquette par épaisseur de mur | changé |
| `App/Views/House/HouseProjectViews.swift` | `TerrainSection` → E-23 ; `DossierView` → E-33 et E-36 ; `ImagineSection` → E-38 | changé |
| `App/Views/House/*.swift` (nouveaux) | un fichier par écran E-02 à E-38 non listé ci-dessus | nouveau |
| `App/Views/FreeCaptureView.swift` | E-39 (bandeau de chaleur, pause) | changé |
| `Packages/ForgeKit/Sources/DesignSystem/Theme.swift`, `Components.swift` | couleurs et composants de la partie 5 | changé |
| `Config/Info.plist` | textes des autorisations (partie 3) | changé |
| `Forge.xcodeproj/project.pbxproj` | retrait de `INFOPLIST_KEY_NSCameraUsageDescription` et `INFOPLIST_KEY_NSFaceIDUsageDescription` (déplacés dans Info.plist, un seul endroit) | changé |
| `Packages/ForgeKit/Tests/GeometryKitTests/` | un fichier de tests par fichier nouveau de GeometryKit (tests TG de la partie 11) | nouveau |

### 1.4 Réglages
- Aucune clé secrète, aucun compte, aucun service payant pour ce complément.
- Adresses des services publics : constantes dans `GeometryKit` (`Cadastre.geocodeBase`, `Cadastre.wfsBase` existent ; `UrbanismeAPI.base = "https://apicarto.ign.fr/api/gpu"` à ajouter).
- Seuils du bâtiment : table de la partie 4 (R-11), livrée avec l'app ; mise à jour depuis la console par la clé existante `contenu.seuils_batiment` (`OnlineService.buildingThresholds`), qui gagne les champs de R-11. L'alerte fixe `alerte_m2` (140 m²) est retirée (remplacée par R-12).
- Réglage caché « Essai des surfaces » (E-18) : 7 touchers sur la ligne « Version » des Réglages (choix : même geste que les autres écrans d'essai, à vérifier dans le code existant ; sinon ce geste).

---

## 2. Données

### 2.1 Règles communes
- Toutes les longueurs en **millimètres** (`Double`), les angles en **degrés** (`Double`), les surfaces calculées en mm² et affichées en m² (R-21).
- Repère du plan : x vers la droite, y vers le haut du plan, vu de dessus ; un relevé RoomPlan se convertit par x = x ARKit × 1000, y = −z ARKit × 1000, hauteur = y ARKit × 1000 (convention déjà dans `RoomScanSheet.swift`, gardée).
- Chaque structure est `Codable, Sendable, Equatable`, pur Swift, dans GeometryKit, sauf `RoomScanRecord` (GeometryKit aussi : il ne contient que des noms de fichiers).
- Identifiants : `UUID`. Dates : `Date`, affichées en Europe/Paris (R-22).

### 2.2 `MeasuredValue` (nouveau) — une cote et son origine
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `value` | Double | oui | — | > 0 pour une longueur ; 0 à 90 pour une pente | 4250 |
| `origin` | `ValueOrigin` | oui | — | voir ci-dessous | `.measured` |
| `sources` | [String] | non | [] | identifiants des cotes noires d'où vient une cote `.deduced` | ["mur-3.longueur"] |
| `updatedAt` | Date | oui | maintenant | — | 29/12/2026 |

`ValueOrigin` et affichage (R-01) :
| Cas | Mot affiché après la valeur | Couleur | Écrit par |
|---|---|---|---|
| `.scanned` | (rien) | `Theme.scanned` (gris) | T-02 |
| `.photo` | « lue sur la photo » | `Theme.scanned` | T-12 |
| `.computed` | « calculée » | `Theme.scanned` | T-05, T-14 |
| `.estimated` | « estimée » | `Theme.scanned` | E-11 (mur mitoyen), T-21 |
| `.measured` | (rien) | `Theme.measured` (noir) | E-15, E-11, E-12, E-13, E-26, E-29 |
| `.deduced` | « déduite » | `Theme.deduced` | T-05, T-14 |

Une `MeasuredValue` `.measured` n'est jamais remplacée par un relevé (T-01, T-02, E-10) ; seule une saisie de l'utilisateur la change.

### 2.3 `Building` (changé : v2)
| Champ | Type | Obligatoire | Défaut | Limites | Exemple | Écrit par |
|---|---|---|---|---|---|---|
| `schemaVersion` | Int | oui | 2 | 2 | 2 | T-21 |
| `id` | UUID | oui | nouveau | — | — | E-01 |
| `name` | String | oui | « Ma maison » | 1 à 40 caractères | « Maison de Janzé » | E-01 |
| `address` | `PostalAddress?` : `street` String (jamais affiché dans « Mes projets »), `postcode` String, `city` String | non | nil | `city` 1 à 60 | `city` « Saint-Pol-de-Léon » | E-23 (résultat du géocodage) |
| `levels` | [`Level`] | oui | [] | 0 à 5 | — | E-02, E-14 |
| `rooms` | [`Room`] | oui | [] | 0 à 60 | — | T-02, E-08 |
| `facades` | [`Facade`] | oui | [] | 0 à 4 | — | E-25 à E-27 |
| `roof` | `Roof?` | non | nil | — | — | E-29 |
| `parcel` | `Parcel?` (existant) | non | nil | — | — | E-23 |
| `placement` | `SitePlacement?` | non | nil | — | — | E-24 |
| `north` | Double? (existant) | non | nil | 0 à 360 | 12 | E-24 |
| `urbanZone` | `Answer` (.yes, .no, .unknown) | oui | .unknown | — | .yes | E-23 |
| `protectedArea` | `Answer` | oui | .unknown | — | .yes | E-23 |
| `protectedLookup` | `ProtectedAreaLookup?` | non | nil | — | — | T-11 |
| `pluRules` | [`PLURule`] | oui | [] | 0 à 20 | — | E-31 |
| `projects` | [`PermitProject`] | oui | [] | 0 à 10 | — | E-22 |
| `photos` | [`DossierPhoto`] | oui | [] | 0 à 60 | — | E-35, E-28 |
| `trash` | [`TrashedRoom`] | oui | [] | purge à 30 jours (R-18) | — | E-09, E-21 |
| `undo` | [`BuildingSnapshot`] | oui | [] | 20 derniers (R-18) | — | toute correction |
| `scanRecords` | [`RoomScanRecord`] | oui | [] | — | — | T-01 |

Retirés de v1 : `wallThickness` (une par mur désormais), `measured` et `scannedValues` (dans chaque `MeasuredValue`). `Room.level: Int` devient `Room.levelID: UUID`. Migration : T-21.
Une maison est un projet (`Project.mode == .house`) ; l'existant relevé est la base, chaque `PermitProject` en est une variante (spécification partie 7).
**Plusieurs bâtiments** (F-29, R-25) : un utilisateur a autant de `Building` qu'il veut, chacun dans son dossier `Maisons/<id>/` et son `Project` `.house`. Adresse, `protectedArea`, `protectedLookup`, `pluRules`, photos et précédents appartiennent à un seul bâtiment ; rien n'est partagé ni copié de l'un à l'autre.

### 2.4 `Level` (nouveau)
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id` | UUID | oui | nouveau | — | — |
| `kind` | `LevelKind` : `.cellar` « Cave », `.ground` « Rez-de-chaussée », `.first` « 1er », `.second` « 2e », `.attic` « Combles » | oui | — | un seul niveau par `kind` | `.first` |
| `elevation` | Double (mm, plancher au-dessus du plancher du rez-de-chaussée) | oui | cave −2500, rdc 0, 1er 2700, 2e 5400, combles 8100 | −6000 à 15000 | 2700 |
| `floorToFloor` | `MeasuredValue` | oui | 2700 `.estimated` | 1800 à 6000 | 2650 `.measured` |
| `offset` | `Vec2` (mm) | oui | (0, 0) | — | (120, −40) |
| `rotation` | Double (degrés) | oui | 0 | −180 à 180 | 1,5 |
| `alignment` | `.reference`, `.sameSession`, `.stairs`, `.twoPoints`, `.byHand`, `.none` | oui | `.reference` pour le premier niveau, `.none` sinon | — | `.stairs` |
| `alignmentGap` | Double? (mm) | non | nil | — | 80 |
| `scanRecordIDs` | [UUID] | oui | [] | — | — |

Un niveau `.byHand` affiche « calé à la main » (E-14). Demi-niveau : `elevation` libre dans ses limites.

### 2.5 `Room` (changé)
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id`, `name` | UUID, String | oui | —, nom proposé (`Building.suggestedName`, existant) ou dicté | nom 1 à 30 caractères | « Salon » |
| `levelID` | UUID | oui | — | un `Level` existant | — |
| `outline` | `Contour` (existant), sens anti-horaire, **nu intérieur** | oui | — | 3 à 40 sommets ; surface ≥ 0,5 m² | L de 6 sommets |
| `outlineSource` | `.floorPolygon`, `.wallChain`, `.convexHull`, `.manual`, `.legacy` | oui | — | — | `.floorPolygon` |
| `height` | `MeasuredValue` | oui | relevée | 1000 à 6000 | 2480 `.scanned` |
| `usage` | `.habitable`, `.garage`, `.atticSpace`, `.other` | oui | `.habitable` | — | `.garage` |
| `walls` | [`Wall`] | oui | un par côté du contour | `walls.count == outline.count` ; `walls[i]` = côté i → i+1 | — |
| `openings` | [`Opening`] | oui | [] | 0 à 20 | — |
| `fixtures` | [`Fixture`] | oui | [] | 0 à 20 | — |
| `slope` | `AtticSlope?` | non | nil | — | — |
| `inventory` | [`InventoryItem`] (`kind`, `count`) | oui | [] | dicté ou coché sur le seuil (E-03) | fenêtre × 2 |
| `scanRecordID` | UUID? | non | nil | — | — |
| `roomPlanID` | UUID? (`CapturedRoom.identifier`) | non | nil | — | — |
| `needsReview` | Bool | oui | false | true : badge « à revoir » | — |
| `isProject` | Bool (existant) | oui | false | — | — |

`AtticSlope` (F-108) : `wallIndex` Int (mur au pied du rampant), `lowHeight` `MeasuredValue` (hauteur au pied), `highHeight` `MeasuredValue` (hauteur au point haut), `run` Double (distance horizontale du pied au point haut, mm ; défaut : profondeur de la salle perpendiculaire au mur), ou `line180` (segment posé au doigt, `[Vec2]` de 2 points) qui prime s'il existe.

### 2.6 `Wall` (nouveau)
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `kind` | `.facade` (mur extérieur), `.partition` (entre deux salles relevées), `.party` « Mur mitoyen », `.unreachable` « Je ne peux pas y aller » | oui | `.facade` puis T-05 | — | `.party` |
| `thickness` | `MeasuredValue` | oui | 200 `.estimated` | 30 à 1500 (R-05) | 980 `.measured` |
| `length` | `MeasuredValue?` | non | nil (longueur lue sur le contour) | 100 à 30000 | 4250 `.measured` |
| `partner` | `WallRef?` (`roomID`, `index`) | non | nil | réciproque | — |
| `wallClass` | `.thin` « cloison », `.normal` « mur », `.thick` « mur épais » | calculé (R-06) | — | — | `.thick` |

### 2.7 `Opening` (changé)
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id` | UUID | oui | nouveau | — | — |
| `kind` | `.door` « porte », `.window` « fenêtre », `.passage` « passage », `.pending` (attend « Passage ou fenêtre ? ») | oui | — | — | `.window` |
| `wall` | Int (existant) | oui | — | index valide | 2 |
| `offset` | Double (existant) | oui | — | 0 à longueur − largeur | 1200 |
| `width`, `height`, `sill` | `MeasuredValue` (étaient Double) | oui | relevées | largeur 300 à 6000 ; hauteur 300 à 3500 ; allège 0 à 2500 | 1150 `.measured` |
| `reveal` | `MeasuredValue?` (profondeur d'embrasure) | non | nil | 0 à 1500 | 820 `.measured` |
| `addedByHand` | Bool | oui | false | true : « ajoutée à la main » | true |
| `facadeFeatureID` | UUID? | non | nil | lien avec la façade (E-27) | — |

Une ouverture est « sur l'extérieur » si son mur est `.facade`, `.party` ou `.unreachable` (calcul, pas un champ).

### 2.8 `Fixture` (nouveau) — élément fixe
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id` | UUID | oui | — | — | — |
| `kind` | `.chimneyBreast` « Corps de cheminée », `.stove` « Insert ou poêle », `.radiator` « Radiateur », `.niche` « Niche », `.tallFurniture` « Meuble haut », `.stairs` « Escalier », `.other` « Autre » | oui | — | — | `.niche` |
| `label` | String? | si `.other` | nil | 1 à 30 caractères | « Évier en pierre » |
| `wall` | Int? | non | mur le plus proche | — | 1 |
| `center` | `Vec2` | oui | — | dans la salle (ou dans le mur pour une niche) | — |
| `rotation` | Double | oui | parallèle au mur | — | 0 |
| `width`, `depth`, `height` | `MeasuredValue` | oui | relevées ou saisies | 50 à 6000 chacune | 600, 300, 800 |
| `bottom` | Double (mm au-dessus du sol) | oui | 0 | 0 à 3000 | 900 |
| `inside` | UUID? (insert dans un corps de cheminée) | non | nil | doit viser un `.chimneyBreast` de la même salle | — |
| `recognized` | Bool | oui | false | true : trouvé par RoomPlan, gris, « Vérifie-le » jusqu'à `confirmed` | true |
| `confirmed` | Bool | oui | true pour un ajout à la main | — | false |
| `stairsUp` | Bool? | si `.stairs` | true | — | true |

### 2.9 `RoomScanRecord` (nouveau) — relevé brut d'Apple, jamais écrasé
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id` | UUID | oui | — | — | — |
| `levelID` | UUID | oui | — | — | — |
| `kind` | `.level` (session d'un niveau), `.singleRoom`, `.rescan` | oui | — | — | `.level` |
| `createdAt` | Date | oui | — | — | — |
| `folder` | String (chemin relatif à `Maisons/<id>/Releves/`) | oui | `<id>` | — | — |
| `files` | [`ScanFile`] : `name`, `role` (`.room` = CapturedRoom JSON, `.structure` = CapturedStructure JSON, `.usdz`, `.worldMap`), `bytes` | oui | [] | — | `salle-<uuid>.json` |
| `roomIDs` | [UUID] | oui | [] | — | — |
| `state` | `.inProgress`, `.finished`, `.interrupted` | oui | `.inProgress` | — | `.finished` |

Fichiers d'un relevé, dans `Application Support/Maisons/<id-maison>/Releves/<id-relevé>/` :
| Fichier | Contenu | Poids attendu (supposé, cycle 4 tour 1) |
|---|---|---|
| `salle-<roomPlanID>.json` | `CapturedRoom` encodé (JSONEncoder) | 20 à 300 Ko |
| `niveau.json` | `CapturedStructure` encodé | 50 Ko à 2 Mo |
| `niveau.usdz` | export `.mesh` de la structure (ou de la salle seule) | 0,2 à 2 Mo par salle |
| `carte.worldmap` | `ARWorldMap` archivé (NSKeyedArchiver, `requiringSecureCoding: true`) | 10 à 60 Mo |
Un nouveau relevé crée toujours un nouveau dossier. Un relevé n'est effacé que si aucune salle (vivante ou en corbeille) ne le cite, ou par « Supprimer la maison ».

### 2.10 `Facade` (nouveau)
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id`, `name` | UUID, String | oui | —, « Façade sur rue » | nom 1 à 30 | — |
| `photoID` | UUID (`DossierPhoto`, case `.facade`) | oui | — | — | — |
| `corners` | [`Vec2`] × 4, pixels de la photo, ordre haut-gauche, haut-droite, bas-droite, bas-gauche | oui | proposés par T-12 | dans l'image | — |
| `widthRef` | `ScaleRef` : 2 points (pixels de l'image redressée) + `MeasuredValue` | oui | — | valeur 300 à 30000 | porte 900 `.measured` |
| `heightRef` | `ScaleRef` | oui | — | 300 à 15000 | sol-linteau 2150 `.measured` |
| `features` | [`FacadeFeature`] : `id`, `kind` (`.door`, `.window`, `.eave` « égout », `.partyLimit` « limite mitoyenne »), `rect` (mm sur la façade à plat, origine en bas à gauche), `openingID` UUID? | oui | [] | 0 à 30 | — |
| `eaveHeight` | `MeasuredValue?` | non | nil (`.photo` dès que l'égout est pointé) | 1000 à 15000 | 5400 `.photo` |
| `length` | `MeasuredValue?` | non | lue sur la photo | — | 9800 `.photo` |
| `wallRefs` | [`WallRef`] | non | [] | murs du plan qui forment cette façade | — |

### 2.11 `Roof`, `RoofWindow`, `Dormer` (nouveaux)
`Roof` : `pitch` `MeasuredValue` (degrés, 5 à 75) ; `pitchSource` `.phone` (posé sur le rampant) ou `.typed` ; `eaveHeight` `MeasuredValue` (repris de `Facade.eaveHeight`) ; `ridgeHeight` `MeasuredValue` (`.deduced` ou `.computed`, R-15) ; `length` `MeasuredValue` (longueur de toiture le long de l'égout, défaut `Facade.length`) ; `windows` [`RoofWindow`] ; `facadeID` UUID (la façade sous ce pan : celle d'où l'on vient en E-27, sinon la première « Façade sur rue » ; un seul pan par façade dans ce complément) ; `partySide` `.left`, `.right` ou `.none` (côté du mur mitoyen vu de la rue, lu sur la limite mitoyenne posée en E-27 ; `.none` sans limite). Avec `.none`, la cote `fromParty` se mesure depuis le bord gauche du toit vu de la rue, et E-29 affiche « Du bord gauche du toit (vu de la rue) à son axe (m) » au lieu de « Du mur mitoyen à son axe (m) ».

`RoofWindow` :
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id` | UUID | oui | — | — | — |
| `fromParty` | `MeasuredValue` (du mur mitoyen à l'axe, horizontal) | oui | — | 0 à 30000 | 2350 |
| `alongSlope` | `MeasuredValue` (de la référence à l'appui, le long du rampant) | oui | — | 0 à 10000 | 1400 |
| `reference` | `.eave` « depuis l'égout » ou `.floor` « depuis le pied du rampant » | oui | `.floor` | — | `.floor` |
| `width`, `height` | `MeasuredValue` | oui | 780 et 980 `.estimated` | 300 à 2000 | 780 |
| `replaced` | Bool | oui | false | — | true |

`Dormer` (lucarne gerbière, construite par GeometryKit, jamais par l'IA) :
| Champ | Type | Obligatoire | Défaut (proposition, « choix ») | Limites | Exemple |
|---|---|---|---|---|---|
| `id` | UUID | oui | — | — | — |
| `replaces` | [UUID] (fenêtres de toit) | oui | celles cochées | ≥ 0 | — |
| `bayBelowID` | UUID? (`FacadeFeature` de l'étage du dessous) | non | baie la plus proche de l'axe | — | — |
| `axis` | Double (mm depuis le bord gauche de la façade à plat) | oui | axe de `bayBelowID` | dans la façade | 3120 |
| `width` | Double (baie de la lucarne) | oui | largeur de la baie du dessous | 400 à 2000 | 900 |
| `height` | Double (baie) | oui | `width` × 1,5 | 400 à 2500 | 1350 |
| `sill` | Double (appui, au-dessus du sol extérieur) | oui | hauteur d'égout − 400 | — | 5000 |
| `cheek` | Double (épaisseur des jouées) | oui | 150 | 50 à 400 | 150 |
| `roofType` | `.gable` « deux pans », `.hip` « croupe » | oui | `.gable` | — | `.gable` |
| `roofPitch` | Double (petit toit) | oui | 45 | 20 à 60 | 45 |
| `projection` | Double (avancée de la face avant au-delà du nu extérieur du mur) | oui | 0 | −500 à 500 | 0 |

Bornes de `sill` : 1 000 à 15 000 mm ; de plus, le haut de la baie (`sill` + `height`) doit rester sous le faîtage du toit principal moins 300 mm, sinon M-75 et la cote n'est pas prise. Une lucarne s'appelle « Lucarne {n} », n = rang de son axe de gauche à droite sur la façade (1 à 6), recalculé à chaque changement.

### 2.12 `PLURule` (nouveau) — règle du PLU saisie
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id` | UUID | oui | — | — | — |
| `commune`, `zone`, `article` | String | oui, oui, oui | « », « », « » | 1 à 40 | « Janzé », « UC », « UC 11 » |
| `text` | String | oui | — | 1 à 20 000 caractères | texte de l'article |
| `source` | `.typed`, `.pasted`, `.photo` | oui | — | — | `.photo` |
| `photoID` | UUID? | si `.photo` | — | — | — |
| `enteredAt` | Date | oui | maintenant | — | — |
| `checks` | [`PLUCheck`] : `kind` (`.alignedOnBayBelow`, `.tallerThanWide`, `.maxWidth`, `.minSpacing`, `.maxCount`, `.maxHalfRoof`), `value` Double? (tolérance ou maximum, mm ou nombre), `enabled` Bool | oui | tous `enabled = false` ; `.alignedOnBayBelow` value 50 | voir R-16 | — |

### 2.13 `PermitProject` (nouveau)
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id` | UUID | oui | — | — | — |
| `kind` | `.doorOrWindow` « Changer une porte ou une fenêtre », `.dormers` « Lucarnes sur le toit », `.porchOrGarage` « Porche ou garage », `.extension` « Agrandir » | oui | — | — | `.doorOrWindow` |
| `name` | String | oui | libellé du `kind` | 1 à 40 | « Porte d'entrée alu » |
| `door` | `DoorChange?` | si `.doorOrWindow` | nil | — | — |
| `dormers` | [`Dormer`] | si `.dormers` | [] | 1 à 6 | — |
| `extensionRoomIDs` | [UUID] (salles `isProject`) | si `.porchOrGarage` ou `.extension` | [] | — | — |
| `visibleFromStreet` | `Answer` | oui | .unknown | — | .yes |
| `checked` | `Date?` (case « J'ai vérifié ce plan ») | non | nil | remise à nil à chaque changement du projet | — |
| `exports` | [`DossierExport`] : `number`, `date`, `files` [String] | oui | [] | — | — |
| `precedents` | [`Precedent`] (2.19) | oui | [] | 0 à 12 | — |
| `step` | Int (dernière étape atteinte de E-28, 1 à 4 ; 0 pour les autres types) | oui | 1 pour `.doorOrWindow` | — | 3 |

`DoorChange` : `featureID` UUID (baie de la façade) ; `productPhotoID` UUID ; `productCorners` [`Vec2`] × 4 (pixels de la photo du magasin) ; `productWidth`, `productHeight` `MeasuredValue` (saisies, `.measured`) ; `materialBefore`, `materialAfter` (`.wood` « Bois », `.aluminium` « Aluminium », `.pvc` « PVC », `.steel` « Acier », `.other` « Autre ») ; `colorBefore`, `colorAfter` String (1 à 30) ; `shapeChanged` Bool (défaut : faux) ; `glazing` [[`Vec2`]] (vitres marquées, pixels de la photo du magasin, 3 à 30 points chacune, 0 à 6 vitres). Tant que le projet n'a pas passé l'étape 3, `productPhotoID`, `productCorners`, `productWidth`, `productHeight`, les matières et les couleurs sont optionnels (`nil`) : chaque « Suivant » enregistre ce qui est saisi et `step`, et E-22 rouvre E-28 à `step`. Rien de ce qui a été saisi n'est perdu en quittant l'écran.

### 2.14 `DossierPhoto` (nouveau)
| Champ | Type | Obligatoire | Défaut | Limites | Exemple |
|---|---|---|---|---|---|
| `id` | UUID | oui | — | — | — |
| `slot` | `.facade`, `.near` (DPC7), `.far` (DPC8), `.after` (photo après travaux), `.product` (photo du magasin), `.article` (photo du PLU), `.precedent` (porte de la rue, F-111, nouveau) | oui | — | — | `.far` |
| `projectID` | UUID? | non | nil | — | — |
| `file` | String (`Photos/<id>.heic`, `.jpg` pour une photo importée) | oui | — | — | — |
| `takenAt` | Date | oui | — | — | — |
| `latitude`, `longitude`, `accuracy` | Double? | non | nil (position refusée) | — | — |
| `heading` | Double? (cap de prise, degrés) | non | nil | 0 à 360 | 215 |
| `planPoint` | `Vec2?` (mm, repère de la parcelle) | non | calculé (T-17), déplaçable (E-24) | — | — |
| `planDirection` | Double? | non | `heading` − nord du plan | — | — |
| `sharpness`, `exposure` | Double | oui | mesurées (T-17) | — | — |
| `blurAreas` | [`Rect`] (pixels) | oui | [] | — | — |
| `beforeID` | UUID? | si `.after` | — | — | — |

La photo d'origine n'est jamais réécrite (F-93) ; floutage et retrait de position ne touchent que la copie exportée.

### 2.15 `SurfaceReport` (nouveau, calculé, jamais stocké)
`perRoom` [`RoomSurface`] : `roomID`, `floorArea` (mm²), `removed` [`Removal`] (`reason` : `.lowHeight` « hauteur de 1,80 m ou moins », `.stairwell` « trémie d'escalier », `.parking` « garage », `.reveal` « embrasures sur l'extérieur », `area`) ; `totalFloorArea` ; `footprint` (emprise au sol, mm²) ; `footprintNotes` [String] (ex. « dont un mur mitoyen estimé ») ; `floorMargin`, `footprintMargin` (mm², R-12) ; `createdFloorArea`, `createdFootprint` (projets). Écrit par T-08, lu par E-01, E-16, E-17, E-18, E-33, E-38.

### 2.16 Autres structures
- `SitePlacement` : `offset` `Vec2`, `rotation` Double, `limitDimensions` [`LimitDimension`] (`wall` `WallRef`, `parcelSide` Int, `value` `MeasuredValue`) — E-24.
- `ProtectedAreaLookup` : `date`, `result` (`.found([String])` noms des servitudes, `.none`, `.unavailable`) — T-11.
- `TrashedRoom` : `room` `Room`, `deletedAt` Date, `greyedDeductions` [String] (cotes « déduite » repassées en gris) — E-09, E-21.
- `BuildingSnapshot` : `building` (sans `undo`), `label` String (ex. « Supprimer le Salon ») — annulation (R-18).
- `HouseDraft` (brouillon du relevé en cours, T-03) : `levelID`, `recordID`, `finishedRoomIDs` [UUID], `currentRoomName` String?, `savedAt` Date. Fichier `Maisons/<id>/EnCours/brouillon.json`.
- `TrialLog` (F-68 « Mesures seules ») : fichier CSV, format en T-20.

### 2.17 Fichiers : rangement, protection, poids, effacement
| Dossier | Contenu | Protection | Sauvegarde de l'iPhone | Effacement |
|---|---|---|---|---|
| `Application Support/Maisons/<id>/maison.json` | `Building` v2 | `.complete` | incluse | « Supprimer la maison » |
| `…/Releves/<id-relevé>/` sauf `carte.worldmap` | relevés bruts | `.complete` | incluse | 2.9 |
| `…/Releves/<id-relevé>/carte.worldmap` | carte du monde | `.complete` | **exclue** (`isExcludedFromBackup`) — choix | avec son relevé |
| `…/Photos/` | photos d'origine | `.complete` | incluse | avec la maison ; photo retirée d'une case : effacée après 30 jours |
| `…/EnCours/` | `brouillon.json` + fichiers du relevé en cours | `.completeUntilFirstUserAuthentication` | exclue | à la fin du niveau, déplacés vers `Releves/` et passés en `.complete` |
| `Caches/Maisons/<id>/` | images redressées, rendus avant/après, PDF en cours | `.complete` | exclue (cache) | au départ de l'écran, ou par iOS |
| `tmp/Export-<date>/` | pièces exportées | `.complete` | exclue | à la fermeture de la feuille de partage |
| `Documents/Essais/` (existant) | essais gardés (F-68) | inchangée | exclue (existant) | Réglages › Scans (existant) |
Rien de la maison n'est rangé dans `Documents` (visible dans Fichiers, `UIFileSharingEnabled`). Avant un relevé, l'app vérifie qu'il reste 1 Go libre (sinon M-31). Poids d'une maison de 3 niveaux et 15 salles sans photos : 50 à 200 Mo (supposé, cycle 4 tour 1) ; 20 photos HEIC : 40 à 80 Mo (supposé).

### 2.18 Migration des maisons existantes
T-21 (lot 1) lit un `Building` v1 (`wallThickness` unique, `measured` par identifiant, `level: Int`). Résumé : chaque mur reçoit l'épaisseur unique (`.measured` si `measured["murs"]` existe, sinon `.estimated`) ; les cotes confirmées deviennent des `MeasuredValue` `.measured` ; chaque salle est `outlineSource = .legacy` et `needsReview = true` ; les niveaux 0, 1, 2 deviennent Rez-de-chaussée, 1er, 2e, les négatifs Cave, 3 et plus Combles. L'ancien `Project.buildingData` est gardé tel quel jusqu'à « Supprimer la maison ».

### 2.19 `Precedent` (nouveau) — une porte de la rue (F-111)
| Champ | Type | Obligatoire | Défaut | Limites | Exemple | Écrit par |
|---|---|---|---|---|---|---|
| `id` | UUID | oui | nouveau | — | — | E-41 |
| `photoID` | UUID (`DossierPhoto` `.precedent`, avec `planPoint`, `planDirection`, `blurAreas`) | oui | — | — | — | E-35, E-41 |
| `place` | `.opposite` « en face », `.endOfStreet` « au bout de la rue », `.nextDoor` « chez la voisine », `.elsewhere` « dans la rue » | oui | `.opposite` | — | `.nextDoor` | E-41 |
| `streetNumber` | String? | non | nil | 1 à 10 caractères, chiffres, espace, « bis », « ter » | « 12 bis » | E-41 |
| `authorized` | `Answer` (.yes « Oui », .no « Non », .unknown « Je ne sais pas ») | oui | .unknown | — | .yes | E-41 |
| `authorizedYear` | Int? | non | nil | 1950 à l'année en cours | 2021 | E-41 |
| `authorizedDate` | Date? | non | nil | pas dans le futur ; son année remplace `authorizedYear` | — | E-41 |
| `likeness` | String | non | « » | 0 à 80 caractères | « porte alu gris anthracite vitrée » | E-41 |
| `retained` | Bool | oui | `authorized != .no` | toujours faux si `authorized == .no` (R-24) | true | E-41, R-24 |
| `createdAt` | Date | oui | maintenant | — | — | E-41 |
Le numéro de rue est celui du précédent, jamais celui de la maison de l'utilisateur ; il ne sort que dans la phrase de la notice et la planche (T-24). Rangement : `maison.json` ; photo dans `Photos/` (2.17).

---

## 3. Droits
- Un seul utilisateur, local, sans compte. Le bâtiment est compris dans Pro (spécification partie 3) ; avant la vente, aucun contrôle d'offre n'est fait (compte Apple gratuit, pas d'achats intégrés).
- Face ID (ou, à défaut, le code de l'iPhone : politique `.deviceOwnerAuthentication`, choix) est demandé avant : l'export « Maison complète » (E-36) et l'export « Documents du dossier » (E-36). E-37 « Où sont mes données » ne montre aucune donnée et n'en demande pas. Le verrou général existant (`PrivacyLock`, F-48) reste inchangé.
- Autorisations iOS, demandées au premier usage. Textes exacts, tous dans `Config/Info.plist` (et retirés du `project.pbxproj`) :
| Clé | Texte exact | Premier usage |
|---|---|---|
| `NSCameraUsageDescription` | « Forge utilise la caméra et le LiDAR pour scanner l’objet, le trou, la personne, l’animal ou la salle, et pour photographier ta maison pour le dossier de mairie. » | E-03, E-25, E-35 |
| `NSMicrophoneUsageDescription` | « Forge t’écoute seulement quand tu touches le micro : pour dicter une cote ou dire ce que contient une salle. » | micro de E-03 ou E-15 |
| `NSSpeechRecognitionUsageDescription` | « Forge transforme ta voix en texte sur l’iPhone, pour lire une cote ou la liste d’une salle. Rien ne part sur Internet. » | micro de E-03 ou E-15 (clé exigée par `SpeechTranscriber` : à vérifier ; posée dans tous les cas) |
| `NSLocationWhenInUseUsageDescription` | « Forge note l’endroit et la direction de chaque photo de ta maison pour les placer sur le plan du dossier. La position est retirée des photos que tu exportes. » | première photo de E-35 ou E-25 |
| `NSFaceIDUsageDescription` | « Forge utilise Face ID pour protéger tes scans de personnes et de maisons, et avant d’exporter les plans de ta maison. » | E-36 |
Refus d'une autorisation : M-40 (caméra), M-41 (micro ou voix), M-42 (position) ; l'app continue sans (cotes tapées, photos sans flèche placée).

---

## 4. Règles et calculs

**R-01 Couleur et mot d'une cote.** Tableau de 2.2. Un calcul qui utilise au moins une cote non noire et non « déduite » donne `.computed` (gris) ; un calcul qui n'utilise que des `.measured` ou `.deduced` donne `.deduced`.

**R-02 Surface de plancher** (F-108 ; spécification partie 7). Pour chaque salle d'usage `.habitable`, `.atticSpace` ou `.other` : aire du contour au nu intérieur, moins :
1. la partie où la hauteur sous plafond est **inférieure ou égale à 1 800 mm** (une salle à 1 800 mm pile sort entière ; à 1 801 mm elle compte) ; sous un rampant (`AtticSlope`), la hauteur croît linéairement de `lowHeight` au pied à `highHeight` à `run` du pied ; la bande retirée va du mur au pied jusqu'à la ligne où la hauteur atteint 1 800 mm ; `line180` remplace ce calcul s'il existe ;
2. les trémies : sur un niveau, la partie d'une salle située au-dessus d'un `Fixture` `.stairs` du niveau du dessous (projection après calage) ;
3. une salle `.garage` sort entière (« garage ») et compte dans l'emprise.
Les embrasures sont hors du contour (nu intérieur) : elles ne sont jamais ajoutées ; la ligne « embrasures sur l'extérieur » affiche, pour information, la somme largeur × profondeur d'embrasure des portes sur l'extérieur. Le corps de cheminée n'est pas déduit (à vérifier, spécification partie 7) et la ligne « Corps de cheminée : compté, à vérifier » s'affiche. Les murs n'entrent jamais.
Exemple juste (TG) : salle 4 000 × 5 000, rampant le long d'un mur de 5 000, `lowHeight` 500, `highHeight` 2 500, `run` 4 000 → ligne des 1,80 m à 2 600 du pied → surface 1 400 × 5 000 = 7,00 m² ; affiché « 7,0 m² sur 20,0 m² ».

**R-03 Emprise au sol.** Projection verticale de la maison, murs extérieurs compris : union, sur tous les niveaux, des contours de salles décalés vers l'extérieur de l'épaisseur de chaque mur de façade, mitoyen ou non relevé, et de la moitié de l'épaisseur de chaque cloison commune (R-07). Auvents et porches (`PermitProject` `.porchOrGarage`, salle `.other` ouverte) comptés ; marquises exclues (spécification partie 7). Calcul d'union exact, sans grille (algorithme au choix du développeur, testé).
Exemples justes (TG) : salle seule 4 000 × 5 000, quatre murs de 200 → (4 400 × 5 400) = 23,76 m², affiché « 23,8 m² » ; les deux murs de 5 000 passés à 1 000 → 6 000 × 5 400 = 32,40 m², affiché « 32,4 m² » ; surface de plancher inchangée « 20,0 m² ».

**R-04 Surfaces créées.** Surface de plancher créée = SP(projet) − SP(existant) ; emprise créée = emprise(projet) − emprise(existant). Garage de 25 m² : SP créée 0, emprise créée ≥ 25 m² (25 + ses murs).

**R-05 Épaisseur d'un mur : bornes.** 30 à 1 500 mm. Saisie hors bornes : M-20. Choix rapides : « ~1 m » (1 000), « ~20 cm » (200), « ~10 cm » (100), toutes `.estimated` ; « Mesurer » donne `.measured`.

**R-06 Épaisseur déduite et classement** (T-05).
1. *Deux salles voisines* : deux côtés de salles différentes d'un même niveau sont partenaires s'ils sont parallèles à 5° près, de normales opposées, se recouvrent sur au moins 300 mm et sont à moins de 1 600 mm. Épaisseur = distance moyenne, `.computed` (gris). Classe : moins de 150 mm « cloison », 150 à 450 « mur », plus de 450 « mur épais » (choix). Une épaisseur `.computed` classe le mur, elle ne le cote pas : le plan affiche la classe, pas le chiffre, tant qu'elle est grise.
2. *Embrasure* : `Opening.reveal` donne un minimum ; si l'épaisseur n'est pas `.measured`, elle devient max(épaisseur, embrasure), `.computed`.
3. *Façade mesurée* : si une façade a sa longueur `.measured` et que toutes les longueurs de salles et toutes les cloisons le long d'elle sont `.measured` ou `.deduced`, les deux murs de bout reçoivent chacun (façade − Σ salles − Σ cloisons) ÷ 2, `.deduced`, sauf ceux déjà `.measured`.
4. Épaisseur calculée sous 30 mm ou négative (recouvrement) : R-07, dernier cas.

**R-07 Côté où pousse l'épaisseur.** Les faces intérieures relevées restent fixes. Mur de façade, mitoyen ou non relevé : l'épaisseur pousse vers l'extérieur. Cloison commune : centrée entre les deux faces ; si l'espace entre elles fait moins de 30 mm ou se recouvre, les deux faces s'écartent à parts égales pour laisser 100 mm, épaisseur 100 `.computed` (gris).

**R-08 Une cote mesurée redessine le plan** (T-06).
- Longueur d'un mur i (de Pᵢ à Pᵢ₊₁, direction u) passée de L à L' : Δ = L' − L. Bout qui bouge : Pᵢ₊₁, sauf si le mur i+1 est « tenu » (sa salle partenaire a une cote de longueur `.measured` sur un mur perpendiculaire à u) ; alors Pᵢ bouge, dans le sens −u. Si les deux bouts sont tenus : rien ne bouge, M-21.
- Tous les sommets de la salle dont la projection sur u est au-delà du bout qui bouge (à 1 mm près) se déplacent de Δ·u : les angles sont gardés, le mur suivant suit, le mur d'en face ne bouge pas.
- Les deux sommets du mur partenaire du mur déplacé (salle voisine) suivent du même Δ·u.
- Après coup, chaque cote `.measured` d'un mur déplacé est comparée à la nouvelle géométrie : plus de 100 mm d'écart → on revient en arrière (rien n'est forcé), la nouvelle cote reste noire et M-21 s'affiche avec les deux cotes.
- « Longueur » et « largeur » d'une salle (F-30) : longueur = son plus long mur ; largeur = le plus long mur faisant 80° à 100° avec lui.
Exemple (TG) : salle 4 100 × 3 000, longueur tapée 4 250 → le mur passe à 4 250, le mur de droite se décale de 150, la surface passe de 12,3 à 12,75 m² (affiché « 12,8 m² »).

**R-09 Calage d'un niveau** (T-04).
- Même session (cave → rdc → étage sans s'arrêter, `story` différent) : repère commun, `alignment = .sameSession`, écart 0.
- Par l'escalier : un `Fixture` `.stairs` relevé (ou ajouté) en bas, un en haut. Le niveau du haut est tourné puis déplacé pour que les deux rectangles se superposent (centres et directions) ; `alignmentGap` = distance entre les coins homologues après superposition (moyenne des 4), arrondie au cm. Plus de 150 mm : M-23.
- Par deux repères : l'utilisateur touche le même point (angle de mur, montant de porte) sur les deux niveaux, deux fois ; transformation rigide (rotation + translation) ; `alignmentGap` = écart restant sur le deuxième point.
- À la main : glisser (déplacement) et tourner à deux doigts ; `alignment = .byHand`, « calé à la main ».

**R-10 Raccrocher une salle par une porte commune** (F-85, « Relever une seule salle », reprise ratée) : l'utilisateur touche la même porte dans la nouvelle salle puis dans une salle connue ; la nouvelle salle est tournée pour que les deux murs soient antiparallèles, puis déplacée pour que les centres des portes coïncident, faces séparées de l'épaisseur du mur connu (200 `.estimated` si inconnue). Écart affiché en mode essai : distance entre centres des portes avant raccrochage final, en cm.

**R-11 Seuils et formalités** (chacun affiché avec source, « vérifiée le », « lue le » et état ; ligne « à vérifier » ou « à sourcer » affichée avec cette mention ; date de plus de 6 mois : M-35). Table de la spécification partie 7 (*Seuils*), reprise sans changement dans `PermitRules.thresholds` ; « 124 m² » n'y figure que comme ligne d'explication (M-36).
Décision de `PermitRules.advice` v2 (T-10) :
| Projet | Condition | Résultat affiché |
|---|---|---|
| Porte ou fenêtre | « À l'identique ? » = Oui (même matière, couleur, forme) | « Pas de dossier probable » + source F31473 |
| Porte ou fenêtre | sinon | « Déclaration préalable probable » + source F36762 |
| Lucarnes | toujours | « Déclaration préalable probable » ; si surface comparée (R-04, la plus grande des deux créées) > 20 m² (> 40 m² en zone urbaine « Oui ») : « Permis de construire probable » |
| Porche, garage, agrandir | surface comparée ≤ 5 m², aspect extérieur inchangé et secteur protégé « Non » | « Pas de dossier probable » (ligne « à sourcer ») |
| idem | ≤ 20 m² (≤ 40 m² si zone urbaine « Oui ») | « Déclaration préalable probable », sauf zone urbaine « Oui », surface comparée > 20 m² et SP totale après travaux > 150 m² : « Permis de construire probable » |
| idem | au-delà | « Permis de construire probable » |
| tous | permis et SP totale après travaux > 150 m² | M-37, export bloqué |
| tous | marge qui chevauche un seuil (R-12) | « À confirmer après mesure » à la place du type |
Zone urbaine « Je ne sais pas » : seuil de 20 m² (le plus prudent) et la mention « Zone urbaine : à vérifier ». Jamais « conforme ».

**R-12 Marge et « Près d'un seuil »** (F-100).
- Une cote grise (`.scanned`, `.photo`, `.computed`, `.estimated`) vaut ± 150 mm. Elle déplace la surface de 0,15 m × la longueur du côté qui la croise. Pour une salle : marge = 0,15 × largeur pour une longueur grise + 0,15 × longueur pour une largeur grise. Pour l'emprise : en plus, 0,15 × longueur du mur pour chaque mur de façade, mitoyen ou non relevé dont l'épaisseur est grise (choix). La marge est la somme.
- Une surface créée dessinée n'a pas de marge, sauf sur ses cotes grises.
- Seuil comparé : 5, 20 et 40 m² → la plus grande des surfaces créées (R-04) ; 150 m² → SP totale après travaux.
- Chevauchement : |surface − seuil| ≤ marge.
- Murs proposés : les cotes grises triées par apport décroissant à la marge (à égalité : la salle la plus grande d'abord, puis la longueur avant la largeur), prises une à une jusqu'à ce que la marge restante soit ≤ 1,0 m² et ne chevauche plus le seuil.
- Exemple juste : SP totale 148,0 m², dont Séjour 6 × 5 m et Chambre 5 × 4 m tout gris, le reste noir. Marge = 0,15 × (5 + 6) + 0,15 × (4 + 5) = 1,65 + 1,35 = 3,0 m². 148 + 3 ≥ 150 → M-24 « Trop près du seuil de 150 m² … ». Apports : Séjour largeur (5 m) 0,90 ; Séjour longueur (6 m) 0,75 ; Chambre largeur (4 m) 0,75 ; Chambre longueur 0,60. Murs proposés : Séjour largeur, Séjour longueur, Chambre largeur (marge restante 0,60 m²). Après leur mesure : « 148,0 m², à 0,6 m² près », message retiré.
- Exemple à la limite : SP 147,0 m², marge 3,0 m² → |147 − 150| = 3,0 ≤ 3,0 → chevauche (M-24). SP 146,9 m², même marge → ne chevauche pas.

**R-13 Alignement d'une lucarne** (F-105). Écart = |axe de la lucarne − axe de la baie du dessous|, mm, sur la façade à plat. Respecté si écart ≤ tolérance (défaut 50 mm). Affiché au cm (« 8 cm d'écart »). Sans baie dessous : M-46.

**R-14 Proportion.** « Plus haute que large » respecté si hauteur de la baie > largeur (strict) ; égalité : « aussi haute que large », non respecté.

**R-15 Toit.** Faîtage = hauteur d'égout + tan(pente) × demi-portée ; portée = profondeur intérieure de la maison perpendiculaire à la façade + épaisseurs des deux murs de façade. `.deduced` si égout, pente, profondeur et épaisseurs sont noires ou déduites, sinon `.computed`. Pente hors de 15° à 60° : M-44. Fenêtre de toit `.floor` : hauteur d'appui au-dessus du plancher des combles = `lowHeight` + d × sin(pente) ; distance horizontale au nu intérieur du mur de façade = d × cos(pente).

**R-16 Contrôles du PLU** (F-105) et **moitié de la toiture** (Janzé, UC 11). `.maxHalfRoof` : somme des largeurs hors tout des lucarnes du pan (largeur + 2 × jouée) ≤ 0,5 × `Roof.length`. `.maxWidth` : largeur hors tout ≤ valeur. `.minSpacing` : distance entre bords de deux lucarnes voisines ≥ valeur. `.maxCount` : nombre de lucarnes du pan ≤ valeur. Résultats : « Respecte la règle saisie » (`Theme.success`) ou « Ne respecte pas : <raison> » (`Theme.danger`) ; règle non choisie : « Non contrôlée : tu ne l'as pas choisie ». Jamais « conforme ».

**R-17 Vues sur le voisin** (F-107). Pour chaque ouverture créée (lucarne, fenêtre ajoutée en projet) : distance horizontale de son bord le plus proche à la limite voisine la plus proche (mur `.party` ou limite de parcelle placée en E-24). Vue droite (limite en face de l'ouverture) : repère 1,90 m ; vue oblique (limite sur le côté) : repère 0,60 m. Sous le repère : M-47. Vue sur la rue : M-48. Jamais « autorisé » ni « interdit ».

**R-18 Annuler, corbeille.** Chaque correction empile un `BuildingSnapshot` (20 au plus, les plus anciens tombent). Supprimer une salle : bandeau « Annuler » 10 s (M-11), puis `TrashedRoom` 30 jours, puis effacement (et ses relevés s'ils ne servent plus, 2.9). Les cotes `.deduced` qui citaient une cote de la salle supprimée passent en `.computed` ; restaurer les rétablit.

**R-19 Écart d'une porte ou d'une fenêtre** (F-103). Cotes de la baie : celles de l'`Opening` relié à la baie (`FacadeFeature.openingID`) s'il existe, sinon celles du rectangle pointé sur la façade (`.photo`). Alerte si |largeur produit − largeur de la baie| > 20 mm ou |hauteur produit − hauteur de la baie| > 20 mm (M-45). « À l'identique » faux dès que matière, couleur ou forme diffèrent.

**R-20 Chaleur** (F-97). Correspondance et effet :
| iOS (`thermalState`) | Nom affiché | Scan de pièce (T-19) | Relevé de maison (T-01) |
|---|---|---|---|
| `.nominal` | « normal » | réglage de base | rien |
| `.fair` | « tiède » | prises espacées, filet toutes les 1,5 s | rien |
| `.serious` | « chaud » | bandeau M-50, filet toutes les 3 s | bandeau M-50 |
| `.critical` | « trop chaud » | pause E-06 | salle finie en l'état, `needsReview = true`, carte du monde enregistrée, session en pause, E-06 |
Fin de pause : bouton « Reprendre » actif quand l'état est `.fair` ou `.nominal` **et** que 5 minutes sont passées. Cadence = images de caméra reçues par seconde, moyenne glissante sur 5 s ; le résumé d'un essai donne la plus basse de ces moyennes et l'état le plus chaud atteint.

**R-21 Formats.** Longueurs en mètres au centimètre (« 4,25 m ») ; épaisseurs et écarts en centimètres (« 98 cm », « 8 cm d'écart ») ; surfaces en m² au dixième (« 23,8 m² ») ; marges « à 3,0 m² près » ; pentes au degré (« 38° ») ; virgule décimale, espace insécable avant l'unité. Arrondi au plus proche, ,5 vers le haut. Les calculs gardent les mm et mm² sans arrondi.

**R-22 Fuseau et dates.** Europe/Paris. Format « 29/12/2026 à 14 h 05 ». Noms de fichiers : « 2026-12-29 14h05 ».

**R-23 Lecture d'une cote dictée** (T-07). Accepte : « deux mètres quarante-cinq », « 2 mètres 45 », « deux virgule quarante-cinq », « deux cent quarante-cinq centimètres », « 98 centimètres », « un mètre », « quatre-vingt-dix-huit ». Nombre sans unité : en mètres s'il est ≤ 20, en centimètres de 21 à 2 000, en millimètres au-delà. Résultat hors des bornes de la cote : M-22.

**R-24 Précédents dans la rue** (F-111, T-24). Retenus : `retained == true` et `authorized` `.yes` ou `.unknown` ; un `.no` n'est jamais retenu (case grisée, M-61). Ordre : `.opposite`, `.nextDoor`, `.endOfStreet`, `.elsewhere`, puis numéro croissant. Une phrase par précédent retenu :
- avec numéro : « Menuiserie de même aspect au n° {numéro} de la rue ({lieu}, {état}). »
- sans numéro : « Menuiserie de même aspect {lieu} ({état}). »
- `likeness` non vide : « Menuiserie de même aspect ({likeness}) … », le reste inchangé.
Pour `.elsewhere` avec numéro, « {lieu}, » est omis. {état} : « autorisée le {jj/mm/aaaa} », « autorisée en {année} », « autorisée » (`.yes` sans date) ou « autorisation non vérifiée » (`.unknown`). Les phrases sont suivies, toujours, de M-57. Aucun précédent retenu : pas de paragraphe, M-62. Jamais « accordé », « conforme » ni « donc autorisé ».

**R-26 Différences d'une porte ou d'une fenêtre** (F-103, E-28, E-33). Comparaison : matières par leur valeur ; couleurs sans tenir compte des majuscules, des accents ni des espaces en trop (« Gris anthracite » = « gris  anthracite ») ; forme par `shapeChanged`. Liste des différences, dans cet ordre, séparées par « ; » : « la matière change : {avant} → {après} », « la couleur change : {avant} → {après} » (couleurs telles que tapées), « la forme change ». E-28 étape 4 affiche « À l'identique : non ({différences}) » ou « À l'identique : oui ». E-33 point 2 affiche « Non » ou « Oui » ; si l'utilisateur force la réponse, la ligne « Réponse changée à la main » (`Theme.scanned`) s'affiche dessous et R-11 suit sa réponse.
Exemple (Saint-Pol-de-Léon) : bois « marron » → aluminium « gris anthracite », forme inchangée → « À l'identique : non (la matière change : Bois → Aluminium ; la couleur change : marron → gris anthracite) ».

**R-27 Lignes des contrôles du PLU** (F-105, E-30). Les contrôles sont groupés par règle saisie, sous l'en-tête « {commune} · zone {zone} · article {article} · lucarne {n} » (lucarne choisie ; sans lucarne choisie : la lucarne 1). Pour chaque règle, une ligne par contrôle, toujours dans cet ordre : « Alignée sur la baie du dessous », « Plus haute que large », « Largeur maximale », « Espacement minimal », « Nombre maximal », « Pas plus de la moitié de la toiture ». Ligne = pastille 12 pt + libellé en gras + dessous le résultat, 17 pt :
| Contrôle | Portée | Respecté (`Theme.success`) | Non respecté (`Theme.danger`) |
|---|---|---|---|
| `.alignedOnBayBelow` | lucarne choisie | « Respecte la règle saisie ({e} cm d'écart) » | « Ne respecte pas : {e} cm d'écart avec l'axe de la baie du dessous » ; sans baie dessous : pastille `Theme.warning`, « Non contrôlable » et M-46 |
| `.tallerThanWide` | lucarne choisie | « Respecte la règle saisie ({l} × {h} cm) » | « Ne respecte pas : plus large que haute ({l} × {h} cm) » ; égalité : « Ne respecte pas : aussi haute que large ({l} × {h} cm) » |
| `.maxWidth` | lucarne choisie | « Respecte la règle saisie ({x} cm hors tout pour {max} cm) » | « Ne respecte pas : {x} cm hors tout pour {max} cm permis » |
| `.minSpacing` | les deux voisines les plus proches du pan | « Respecte la règle saisie ({d} m entre lucarnes) » | « Ne respecte pas : {d} m entre lucarnes {i} et {j} pour {min} m demandés » ; une seule lucarne : « Respecte la règle saisie (une seule lucarne) » |
| `.maxCount` | pan | « Respecte la règle saisie ({n} lucarnes pour {max}) » | « Ne respecte pas : {n} lucarnes pour {max} permises » |
| `.maxHalfRoof` | pan | « Respecte la règle saisie ({s} m de lucarnes pour {m} m permis) » | « Ne respecte pas : {s} m de lucarnes pour {m} m permis » |
Contrôle non choisi : pastille grise (`Theme.scanned`), « Non contrôlée : tu ne l'as pas choisie ». Écarts au cm, longueurs au cm ou au m selon R-21. Distance entre lucarnes (`.minSpacing`) : entre bords hors tout (jouées comprises). Aucune règle saisie : « Aucune règle saisie » et le bouton « Saisir une règle » (→ E-31).

**R-28 Raison sous le type de formalité** (E-33 point 3), une phrase, 17 pt :
| Cas de R-11 | Raison affichée |
|---|---|
| porte ou fenêtre à l'identique | « Même matière, même couleur, même forme. » |
| porte ou fenêtre sinon | « La porte change d'aspect : {différences}. » (« La fenêtre » pour une fenêtre) ; {différences} = celles de R-26 écrites « matière {avant} → {après} », « couleur {avant} → {après} », « forme », séparées par « , ». Ex. « La porte change d'aspect : matière Bois → Aluminium, couleur marron → gris anthracite. » |
| lucarnes | « Une lucarne change l'aspect du toit. Surface comparée : {s} m². » |
| porche, garage, agrandir | « Surface comparée : {s} m², seuil de {seuil} m². » |
| « À confirmer après mesure » | « Ta surface est trop près du seuil de {seuil} m² pour trancher. » |
Dessous : la source (« service-public {code}, vérifiée le {date}, lue le {date} ») et « Formulaire : cerfa 16702*03 » (déclaration) ou le cerfa du permis de la table de la spécification partie 7.

**R-29 État d'une pièce du dossier** (E-33 point 4, E-36), premier cas vrai dans cet ordre : « À faire » (`Theme.warning`) si une donnée manque pour la produire (DPC1 sans parcelle ; DPC2 sans `placement` ; DPC4 sans façade redressée, ou sans plan de toiture pour des lucarnes ; DPC5 sans photo du produit ou sans matières ; DPC6 sans image « après » ; DPC11 sans matières ni couleurs) ; « Photo à prendre » (`Theme.accent`, la ligne mène à E-34) si sa case photo est vide (DPC7, DPC8) ; « À relire » (`Theme.warning`) si la pièce porte au moins une cote grise ou une photo avec une zone de floutage proposée non traitée ; sinon « Prête » (`Theme.success`).

**R-30 Mur numéroté et objet choisi** (E-07, E-08, E-09, E-11). Le contour d'une salle est rangé à partir du sommet le plus bas puis le plus à gauche du plan, en sens anti-horaire ; « mur {i} » = côté `walls[i − 1]` (numéros de 1 à n). La numérotation est recalculée après un nouveau relevé (E-10) et la liste des changements de E-10 cite les nouveaux numéros. Nom d'un objet choisi : « Mur {i} · {salle} », « {Fenêtre | Porte | Passage} · {salle} », « {type de l'élément} · {salle} », « {salle} » pour une salle. Une épaisseur `.computed` s'affiche en chiffre avec son mot dans les cartes et sur E-11 (« 52 cm calculée ») ; seul le dessin du plan montre la classe à la place du chiffre (R-06).

**R-31 Lucarne proposée depuis une fenêtre de toit** (T-15). Axe sur la façade à plat (mm depuis le bord gauche) : `fromParty` si `Roof.partySide` vaut `.left` ou `.none`, `Facade.length − fromParty` si `.right`. Baie du dessous : `FacadeFeature` `.window` ou `.door` dont l'axe est le plus proche de cet axe, parmi celles dont le haut est sous l'égout ; à égalité, la plus large. La lucarne prend alors l'axe de cette baie (« Recentrer sur la baie du dessous » refait ce calcul pour la lucarne choisie). « Ajouter une lucarne » sans fenêtre cochée : axe de la baie la plus à gauche qui n'a pas encore de lucarne au-dessus ; sans baie libre : milieu de la façade et M-46. Décocher une fenêtre de toit retire sa lucarne (M-76, `UndoBanner`).

**R-25 Plusieurs bâtiments** (F-29). Chaque `Building` est indépendant (2.3) : ouvrir un bâtiment ne charge que son dossier ; une règle saisie, une photo ou un précédent n'est jamais visible depuis un autre ; supprimer un bâtiment ne touche pas les autres. « Mes projets » (F-40, filtre « Bâtiment ») affiche une ligne par bâtiment : `name`, `address.city` (ou « Adresse à saisir »), pastille « Secteur protégé » si `protectedArea == .yes`. Plus › « Ma maison » ouvre le dernier bâtiment ouvert ; s'il y en a plusieurs, la liste des bâtiments, avec « Nouvelle maison » en bas.

---

## 5. Style et éléments communs
Reprise de `DesignSystem` (lu le 29/12/2026) : `Theme.accent` = #F26B1D (clair) / #FF8A3D (sombre), `Theme.background` #F7F7F5, `Theme.surface` #FFFFFF, `Theme.success` #2E9E5B, `Theme.warning` #D98A00, `Theme.cornerRadius` 22, `Theme.spacing` 16, `Theme.spring`. Mode clair par défaut, Liquid Glass (`.glassEffect`, `.buttonStyle(.glass)`, `.glassProminent`).
Ajouts dans `Theme.swift` :
| Nom | Valeur clair / sombre | Usage |
|---|---|---|
| `Theme.measured` | `Color.primary` | cote noire |
| `Theme.scanned` | `Color.secondary` | cote grise |
| `Theme.deduced` | #2F5D8A / #8FB3E0 | cote « déduite » |
| `Theme.danger` | #C62828 / #FF6B5E | « Ne respecte pas », arrêt à 150 m² (remplace `.red` de `HouseView`) |
| `Theme.selection` | `Theme.accent` | élément touché en 3D ou sur le plan (F-87 : « orange ») |
Composants (`Components.swift`) :
- `PrimaryButton` : hauteur minimale **56 pt** (ajouter `.frame(minHeight: 56)`), un seul par écran, en bas.
- `GlassButton` : hauteur minimale 44 pt.
- Nouveau `CoteLabel(value: MeasuredValue, unit: .meters | .centimeters | .degrees)` : valeur au format R-21, couleur et mot de R-01.
- Nouveau `UndoBanner(text:, seconds: 10)` : bandeau en verre en bas, bouton « Annuler ».
- Nouveau `RuleResultRow(result:)` : pastille ronde 12 pt (`Theme.success` ou `Theme.danger`) + texte.
- Nouveau `StepHeader(step:, of:)` : « Étape 2 sur 4 », pour E-26 et E-28.
Tailles : tout texte de ce complément en `.body` (17 pt) ou plus grand, sauf les étiquettes dessinées sur un plan ou une façade (zoomables). Cible de toucher ≥ 44 × 44 pt ; un mur se choisit sur le plan à plat dans une bande de 44 pt de part et d'autre de son axe, quelle que soit son épaisseur à l'écran ; à distance égale, le plus proche de l'axe l'emporte.
Ajouts du 29/12/2026 (essai d'exactitude et maquettes) :
- **Bouton principal fixé en bas** : sur un écran qui défile, le `PrimaryButton` est posé dans une barre fixe en bas (`safeAreaInset(edge: .bottom)`, fond `Theme.background` en fondu), toujours visible sans défiler ; le pied M-39 défile avec le contenu. Exceptions écrites dans leur fiche : E-01 (bouton au point 5, dans la liste) et E-03 (plein écran).
- **Bouton retour** : chevron en verre de 44 pt ; son texte (titre de l'écran d'avant, ou celui que donne la fiche, ex. « Formalité ») s'affiche à côté du chevron seulement s'il tient sur la même ligne que le titre de l'écran ; sinon chevron seul, et VoiceOver lit le texte.
- **Trois réponses** (« Oui », « Non », « Je ne sais pas ») : sélecteur segmenté dont chaque case prend la largeur de son texte, sur une ligne, jamais coupé ; s'il ne tient pas (taille d'accessibilité), trois boutons empilés de 44 pt.
- **Typographie** : espace insécable avant « : », « ; », « ? », « ! » et entre un nombre et son unité ; un texte ne commence jamais une ligne par une ponctuation.
- `RuleResultRow(result:)` a quatre états : `.pass` (`Theme.success`), `.fail` (`Theme.danger`), `.cannotCheck` (`Theme.warning`), `.notChecked` (`Theme.scanned`).
- `Theme.windowLine` = #3B82C4 / #6FA8E0 : double trait d'une fenêtre sur le plan à plat (distinct de `Theme.deduced`).
- Barre d'outils d'icônes (E-08) : boutons ronds de 56 pt, icône seule ; le texte de la fiche est le libellé VoiceOver et s'affiche dans le bandeau de l'outil (M-64 à M-66) dès qu'on le touche.
États : bouton désactivé = opacité 0,4 et aucune action ; chargement = `ProgressView` + texte du traitement en cours ; élément choisi = contour `Theme.selection` 3 pt.
Ton : tutoiement, phrases courtes, verbes d'action ; « salle », « niveau », « bâtiment », « documents du dossier » ; jamais « pièce » pour une salle ; jamais « conforme », « garanti », « accepté par la mairie ».

---

## 6. Plan des écrans
| E-xx | Nom (titre affiché) | Vient de | Mène à | F-xxx | Lot |
|---|---|---|---|---|---|
| E-01 | Ma maison | carte « Ma maison » de Plus (existante) ; ligne d'un bâtiment dans « Mes projets » (R-25) | E-02, E-05, E-07, E-08, E-09, E-14, E-15, E-16, E-19, E-20, E-21, E-22, E-37, E-38 | F-29, F-31, F-96, F-108 | 1 |
| E-02 | Quel niveau ? (feuille) | E-01, E-14 | E-03 | F-29, F-85, F-86 | 1 |
| E-03 | Relevé du niveau (plein écran) | E-02, E-05, E-10 | E-04, E-06, E-07 | F-85, F-90, F-97, F-98 | 1 |
| E-04 | Ce que je n'ai pas vu (feuille) | E-03 | E-03 | F-90 | 1 |
| E-05 | Reprendre le relevé | E-01 (bandeau), lancement | E-03 | F-98 | 1 |
| E-06 | Pause : l'iPhone refroidit | E-03, E-39 | E-03, E-39, E-15 | F-97 | 3 |
| E-07 | Maison en 3D | E-01, E-03 | E-08, E-09, E-11, E-12, E-13 | F-87 | 1 |
| E-08 | Plan à plat | E-01, E-07 | E-09, E-11, E-12, E-13, E-14 | F-87, F-89, F-90, F-91, F-101, F-31 | 1 |
| E-09 | Fiche de salle | E-01, E-07, E-08 | E-03 (relever à nouveau), E-11, E-12, E-13 | F-88, F-102 | 1 |
| E-10 | Garder lequel ? | E-03 (après un nouveau relevé) | E-09 | F-88 | 1 |
| E-11 | Mur | E-07, E-08, E-09 | E-08 | F-89, F-101 | 1 |
| E-12 | Ouverture | E-07, E-08, E-09 | E-08 | F-90 | 1 |
| E-13 | Élément fixe | E-07, E-08, E-09 | E-08, Créer (F-102) | F-91, F-102 | 1 |
| E-14 | Niveaux | E-01, E-08 | E-02, E-08 | F-86 | 1 |
| E-15 | Vérifier les cotes | E-01, E-06, E-17 | E-15 (cote suivante) | F-30, F-100 | 1 |
| E-16 | Surfaces | E-01, E-33 | E-17 | F-96, F-108 | 1 |
| E-17 | Près d'un seuil | E-16, E-33 | E-15 | F-100 | 1 |
| E-18 | Essai des surfaces | Réglages (caché) | — | F-108 | 1 |
| E-19 | Plans à exporter | E-01 | partage | F-31 | 1 |
| E-20 | Maquette à imprimer (feuille, existante) | E-01 | export existant | F-32 | 1 |
| E-21 | Salles supprimées | E-01 | E-01 | F-88 | 1 |
| E-22 | Un projet pour la mairie | E-01 | E-23, E-28, E-29, E-38 | F-106, F-33 | 2 |
| E-23 | Terrain et secteur protégé | E-22, E-01 | E-24 | F-53, F-106 | 2 |
| E-24 | Maison sur la parcelle | E-23 | E-25 | F-110, F-93 | 2 |
| E-25 | Photo de la façade (viseur) | E-24, E-27 | E-26 | F-94 | 2 |
| E-26 | Redresser la façade | E-25 | E-27 | F-94 | 2 |
| E-27 | Façade à plat | E-26, E-22 | E-28, E-29, E-11 | F-94, F-101 | 2 |
| E-28 | Changer la porte | E-22, E-27 | E-32, E-41 | F-103 | 2 |
| E-29 | Le toit | E-22, E-27 | E-30 | F-109 | 2 |
| E-30 | Lucarnes | E-29 | E-31, E-32 | F-104, F-107 | 2 |
| E-31 | Règles du PLU | E-30, E-33 | E-30 | F-105 | 2 |
| E-32 | Avant / après | E-28, E-30, E-38 | E-33 | F-95 | 2 |
| E-33 | Quelle formalité ? | E-32, E-22, E-41 | E-34, E-36, E-17, E-31, E-41 | F-106, F-96, F-100 | 2 |
| E-34 | Photos du dossier | E-33 | E-35 | F-93 | 2 |
| E-35 | Viseur du dossier | E-34, E-41 | E-34, E-41 | F-93, F-99, F-111 | 2 |
| E-36 | Documents du dossier | E-33 | partage | F-34, F-99 | 2 |
| E-37 | Où sont mes données | E-01 | — | F-99 | 2 |
| E-38 | Porche, garage ou extension | E-22, E-01 | E-32, E-33 | F-33, F-52 | 2 |
| E-39 | Scan libre (existant, `FreeCaptureView`) | Combler, Copier… (existant) | E-06, E-40 | F-97, F-68 | 3 |
| E-40 | Résumé de l'essai | E-39 et E-03 (fin d'un essai gardé), Réglages › Scans | — | F-68, F-97 | 3 |
| E-41 | Les portes de la rue | E-33 (ligne « Les portes de la rue »), E-28 (étape 4, porte) | E-35, E-24, E-34 (floutage), E-33 | F-111, F-93, F-106 | 2 |

« Mur mitoyen » est un état de E-11 (et de E-27 pour la limite) ; « Près d'un seuil » est E-17 ; la chauffe est E-06 et le bandeau M-50.

---

## 7. Messages communs
Affichage : « bandeau » = `HintBanner` en haut, 4 s ; « alerte » = boîte iOS avec boutons ; « ligne » = texte sous l'élément, `Theme.warning` sauf mention.
| M-xx | Texte exact | Forme | Déclencheur |
|---|---|---|---|
| M-01 | « Allume partout, ouvre les portes, et ne quitte pas l'app pendant le relevé. » | ligne (une fois) | premier E-02 |
| M-02 | « Le relevé donne la forme à 10–20 cm près : tu confirmeras les cotes ensuite. » | ligne (une fois) | premier E-02 |
| M-03 | « Salle suivante : passe la porte, puis touche « Salle suivante ». » | bandeau | E-03, salle finie |
| M-04 | « Tu as annoncé {n} {fenêtres}, j'en ai vu {m}. » | feuille E-04 | E-03, « Salle suivante » avec inventaire > relevé |
| M-05 | « Va dans la dernière salle relevée ({nom}) et montre ses murs. » | bandeau fixe | E-05, relocalisation en cours |
| M-06 | « Je ne me retrouve pas. Relève la salle suivante, puis raccroche-la par une porte commune. » | alerte, bouton « D'accord » | E-05, 30 s sans relocalisation |
| M-07 | « La salle en cours ({nom}) n'a pas pu être gardée. Les {n} salles finies sont là. » | alerte, « D'accord » | E-05, brouillon avec salle en cours |
| M-08 | « Reprendre le relevé du {niveau} ? » | bandeau E-01, boutons « Reprendre », « Plus tard » | brouillon trouvé au lancement |
| M-09 | « Je n'ai pas pu assembler les salles. Elles sont gardées une par une, à leur place. » | alerte, « D'accord » | `StructureBuilder` en erreur (T-01) |
| M-10 | « Pas assez de murs trouvés : recommence en faisant tout le tour, lumière allumée. » (texte existant) | alerte, « Recommencer », « Annuler » | T-02 sans contour |
| M-11 | « {Nom} supprimée. » + bouton « Annuler » | bandeau `UndoBanner` 10 s | suppression d'une salle |
| M-12 | « Supprimer {nom} ? Elle reste 30 jours dans « Salles supprimées ». » | alerte, « Supprimer » (destructif), « Annuler » | E-09 « Supprimer » |
| M-13 | « Salle relevée avant la mise à jour : relève-la de nouveau pour la voir en 3D. » | ligne | salle `.legacy` en E-07, E-09 |
| M-14 | « Passage ou fenêtre ? » | feuille, boutons « Passage », « Fenêtre », « Porte » | ouverture `.pending` touchée ou à la fin de la salle |
| M-15 | « Vérifie-le » | étiquette grise | élément `recognized` non confirmé |
| M-16 | « L'insert est dans la cheminée ? » | alerte, « Oui », « Non » | ajout d'un « Insert ou poêle » dans une salle qui a un corps de cheminée |
| M-17 | « La niche est plus profonde que le mur ({p} cm pour un mur de {e} cm). » | ligne `Theme.danger` | E-13 |
| M-18 | « Ajoutée à la main » | étiquette | ouverture ou élément `addedByHand` |
| M-19 | « Calé à la main » | étiquette | niveau `.byHand` |
| M-20 | « Une épaisseur va de 3 cm à 1,50 m. » | ligne sous le champ | E-11 hors bornes |
| M-21 | « Deux cotes mesurées se contredisent : {a} et {b}. Je ne change rien, vérifie-les. » | alerte, « D'accord » | R-08 |
| M-22 | « Je n'ai pas compris « {texte} ». Redis-le ou tape la cote. » | ligne | T-07 échoue ou hors bornes |
| M-23 | « Les niveaux tombent à {d} cm l'un de l'autre : aligne-les à la main. » | ligne | R-09, écart > 15 cm |
| M-24 | « Trop près du seuil de {s} m² : mesure au mètre ces murs. » | carte E-17 | R-12, chevauchement |
| M-25 | « Écart de {n} cm avec le relevé : vérifie la mesure. » | ligne | cote mesurée à plus de 10 cm du relevé |
| M-26 | « Le nouveau relevé contredit une cote mesurée de {n} cm : la cote mesurée est gardée. » | ligne E-10 | E-10 |
| M-27 | « Pas de réseau : réessaie plus tard. » (texte existant) | ligne | service public injoignable |
| M-28 | « Adresse introuvable. » (existant) | ligne | géocodage sans résultat |
| M-29 | « Je n'ai pas pu chercher le secteur protégé. Réponds toi-même, ou demande à ta mairie. » | ligne | T-11 en panne |
| M-30 | « Trouvé près de chez toi : {servitudes}. À vérifier en mairie. » | ligne | T-11 trouve une servitude AC1 |
| M-31 | « Il reste moins de 1 Go sur l'iPhone : libère de la place avant de relever. » | alerte, « D'accord » | avant E-03 |
| M-32 | « Photo floue : tiens l'iPhone immobile et reprends-la. » | ligne rouge sous la vignette | T-17 |
| M-33 | « Photo à contre-jour : mets le soleil dans ton dos. » | idem | T-17 |
| M-34 | « Photo trop sombre : reprends-la de jour. » | idem | T-17 |
| M-35 | « Règle vérifiée il y a plus de 6 mois : regarde la page officielle. » | ligne | R-11 |
| M-36 | « Aucun seuil de 124 m² n'existe dans les textes lus. Tu penses sans doute à 150 m² (architecte, permis) ou à l'ancien seuil de 170 m² (avant le 1er mars 2017). » | ligne | recherche « 124 » dans E-16 ou E-33 |
| M-37 | « Plus de 150 m² de surface de plancher après travaux : un architecte doit signer ce permis. Forge s'arrête là. » | carte `Theme.danger` | R-11 |
| M-38 | « Coche « J'ai vérifié ce plan » pour exporter. » | ligne | export sans case |
| M-39 | « Forge aide à dessiner : toi ou un professionnel relisez et validez avant tout dépôt. Le type de dossier est probable ; la mairie fait foi. » | pied de page | E-01, E-19, E-33, E-36 |
| M-40 | « Sans la caméra, tu peux ajouter tes salles à la main. Pour l'autoriser : Réglages › Forge › Caméra. » | ligne | caméra refusée |
| M-41 | « Sans le micro, tape la cote. Pour l'autoriser : Réglages › Forge. » | ligne | micro ou voix refusés |
| M-42 | « Sans la position, place toi-même la flèche de la photo sur le plan. » | ligne | position refusée |
| M-43 | « Le nord n'est pas indiqué : relève-le à la boussole. » (existant) | ligne E-36 | `north == nil` |
| M-44 | « Pente de {p}° : une pente de toit va en général de 15° à 60°. Vérifie. » | ligne | R-15 |
| M-45 | « Ta porte fait {lp} × {hp}, la baie {lb} × {hb}. Les travaux changent aussi la baie : dis-le dans ton dossier. » (cotes en cm) | carte `Theme.warning` | R-19 |
| M-46 | « Pas de baie dessous : ta règle ne dit pas quoi faire. Relis l'article. » | ligne | R-13 |
| M-47 | « À vérifier : vue sur le voisin. {Vue droite | Vue oblique} : {d} m, repère {r} m. » | ligne `Theme.warning` | R-17 |
| M-48 | « Vue sur la rue : non contrôlée. » | ligne | R-17 |
| M-49 | « Photomontage du projet » | inscrit sur l'image « après » | E-32, export DPC6 |
| M-50 | « L'iPhone chauffe : je ralentis. » | bandeau fixe tant que « chaud » | R-20 `.serious` |
| M-51 | « Trop chaud : on fait une pause de 5 minutes au moins. Rien n'est perdu. » | titre E-06 | R-20 `.critical` |
| M-52 | « Demande l'avis avant de poser ta porte : en secteur protégé, l'architecte des Bâtiments de France peut la refuser. » | carte `Theme.warning` | E-33, porte, secteur protégé « Oui » |
| M-53 | « La lucarne dépasse le mur de {n} cm : son emprise au sol est à vérifier. » | ligne | `Dormer.projection` > 0 |
| M-54 | « Une photo de loin n'a pas de flèche sur le plan. » | ligne E-36 | photo `.far` sans `planPoint` |
| M-55 | « Ce mur est mitoyen : aucune photo ni façade n'est demandée de ce côté. » | ligne | mur `.party` |
| M-56 | « Forme seulement : mesure ce creux au mètre avant d'imprimer. » | alerte, « Exporter quand même », « Mesurer » | export Créer depuis une niche avec cote grise (F-102) |
| M-57 | « Un précédent aide mais ne donne pas droit : l'architecte des Bâtiments de France juge chaque façade. » | carte `Theme.warning` en haut de E-41 ; écrit après les phrases R-24 dans la notice et en bas de la planche | toujours, dès qu'un précédent existe |
| M-58 | « Photographie depuis le trottoir, sans personne dans le cadre. Ne va jamais chez un voisin sans son accord. » | consigne en haut de E-35 | case « Porte de la rue » |
| M-59 | « Avant de déposer, prends un rendez-vous conseil avec les services du patrimoine (UDAP) de ton département : ils te diront ce qui peut passer. » | carte `Theme.surface` | E-41, et E-33 si `protectedArea == .yes` |
| M-60 | « Si la mairie refuse à cause de l'avis de l'architecte des Bâtiments de France, tu peux faire un recours auprès du préfet de région dans les 2 mois. Source à vérifier. » | ligne `Theme.scanned` sous M-59 | E-41 |
| M-61 | « Non retenue : pas autorisée en mairie. » | ligne sous la carte du précédent | `authorized == .no` (R-24) |
| M-62 | « Aucune porte retenue : la notice n'en parle pas. » | ligne sous « Ce que dira la notice » | R-24, aucun précédent retenu |
| M-63 | « {n} visage(s) ou plaque(s) sur les portes de la rue : floute-les avant d'exporter. » | alerte, « Flouter » (→ E-34), « Annuler » | T-24, zone proposée non floutée |
| M-64 | « Ajouter une fenêtre : touche un mur. » | bandeau fixe jusqu'au toucher ou à « Annuler » | E-08, outil « Ajouter une fenêtre » |
| M-65 | « Ajouter une porte : touche un mur. » | idem | E-08, outil « Ajouter une porte » |
| M-66 | « Ajouter un élément : touche l'endroit où il se trouve. » | idem | E-08, outil « Ajouter un élément » |
| M-67 | « {Objet} : {cote} {valeur}. Plan redessiné. » (ex. « Mur 1 · Séjour : longueur 7,12 m. Plan redessiné. ») + bouton « Annuler » | `UndoBanner` 10 s | cote validée en E-11, E-12, E-13 ou E-15 (T-06 `.applied`) |
| M-68 | « Aucune baie pointée sur la façade. » + bouton « Pointer la baie » (→ E-27, outil « Porte ») | ligne | E-28 étape 1, façade sans porte ni fenêtre |
| M-69 | « Je n'arrive pas à poser la porte. Reprends les 4 coins. » + bouton « Reprendre les coins » (→ étape 2) | ligne `Theme.danger` | T-13 en erreur |
| M-70 | « Glisse sur l'image pour passer de l'avant à l'après. » | ligne `Theme.scanned` sous l'image | E-32, toujours |
| M-71 | « Donne d'abord la pente et la hauteur à l'égout. » + bouton « Le toit » (→ E-29) | carte, remplace le contenu de E-30 | E-30 sans `Roof.pitch` ou sans `eaveHeight` |
| M-72 | « 6 lucarnes au plus. » | ligne sous « Ajouter une lucarne » (désactivé) | E-30, 6 lucarnes |
| M-73 | « Vues sur le voisin : place la maison sur la parcelle pour les contrôler. » + bouton « Placer » (→ E-24) | ligne `Theme.warning` | R-17 sans mur `.party` ni `placement` |
| M-74 | « Vues sur le voisin : aucune sous les repères. » | ligne `Theme.scanned` (jamais `Theme.success`) | R-17, aucune M-47 |
| M-75 | « La lucarne dépasse le faîtage : baisse-la ou réduis sa hauteur. » | ligne `Theme.danger` sous le champ | 2.11, haut de baie trop haut |
| M-76 | « Fenêtre de toit {n} décochée : sa lucarne est retirée. » + bouton « Annuler » | `UndoBanner` 10 s | R-31 |
| M-77 | « Je pose la porte… » | `ProgressView` + texte, à la place de l'image | T-13 en cours (étape 4, E-32) |

---

## 8. Fiches d'écran
Dans les lots : E-01 à E-21 → lot 1 ; E-22 à E-38 et E-41 → lot 2 ; E-06, E-39, E-40 → lot 3.

## 9. Fiches de traitement
| T-xx | Nom | Lot |
|---|---|---|
| T-01 | Relevé d'un niveau (session continue, carte du monde, StructureBuilder) | 1 |
| T-02 | Conversion `CapturedRoom` → `Room` | 1 |
| T-03 | Brouillon et reprise | 1 |
| T-04 | Calage des niveaux | 1 |
| T-05 | Déduction des épaisseurs | 1 |
| T-06 | Cote mesurée qui redessine | 1 |
| T-07 | Lecture des cotes dictées et de l'inventaire | 1 |
| T-08 | Calcul des surfaces | 1 |
| T-09 | Marge et « Près d'un seuil » | 1 |
| T-21 | Migration des maisons existantes | 1 |
| T-22 | Fichiers protégés, corbeille, Face ID | 1 |
| T-23 | Maquette par épaisseur de mur | 1 |
| T-10 | Formalité et pièces | 2 |
| T-11 | Recherche du secteur protégé | 2 |
| T-12 | Redressement de façade | 2 |
| T-13 | Pose de la porte | 2 |
| T-14 | Pente et fenêtres de toit | 2 |
| T-15 | Dessin des lucarnes | 2 |
| T-16 | Contrôle des règles du PLU et vues sur le voisin | 2 |
| T-17 | Photos : netteté, exposition, flèche, floutage, retrait de la position | 2 |
| T-18 | Export des pièces du dossier | 2 |
| T-24 | Phrase de la notice et planche « Insertion dans la rue » | 2 |
| T-19 | Réglages de chauffe du scan de pièce | 3 |
| T-20 | Essai gardé « Mesures seules » | 3 |

---

## 10. Services extérieurs
Seule l'**adresse saisie** (ou les coordonnées qu'en tire le géocodage) part, en HTTPS, sans identifiant ni en-tête personnel (`User-Agent` par défaut d'URLSession). Aucune photo, aucun plan, aucune cote.

| Service | Adresse | Usage | Format | Limites | En panne, l'utilisateur voit |
|---|---|---|---|---|---|
| Géocodage IGN (déjà utilisé) | `https://data.geopf.fr/geocodage/search?q=<adresse>&limit=1` | adresse → point | GeoJSON | non lues : à vérifier | M-27 ou M-28 ; saisie de la parcelle par capture (F-53, existant à faire) |
| Cadastre IGN WFS (déjà utilisé) | `https://data.geopf.fr/wfs/ows`, couche `CADASTRALPARCELS.PARCELLAIRE_EXPRESS:parcelle` | parcelle au point (existant) ; **nouveau** : parcelles voisines dans un carré de 300 m × 300 m (filtre `BBOX`, `count=500`) pour DPC1 | GeoJSON | non lues : à vérifier ; plus de 500 parcelles : carré réduit à 200 m | M-27 ; DPC1 marqué « À faire » |
| API Carto, module Géoportail de l'urbanisme | base `https://apicarto.ign.fr/api/gpu` (lu sur [data.gouv.fr](https://www.data.gouv.fr/dataservices/api-carto-module-geoportail-de-lurbanisme-gpu) le 29/12/2026 : usage libre, licence ouverte, JSON/GeoJSON, filtre `geom` en GeoJSON WGS84) ; point d'entrée `assiette-sup-s` avec catégorie AC1 (nommé par [happign](https://paul-carteron.github.io/happign/articles/api_carto.html), lu le 29/12/2026) | servitudes AC1 (abords de monuments historiques) qui contiennent le point de l'adresse | GeoJSON | nom exact des paramètres, des champs de réponse et quotas : **à vérifier** sur `https://apicarto.ign.fr/api/doc/gpu` (page non lisible le 29/12/2026) | M-29, et la question « Secteur protégé ? » reste à « Je ne sais pas » |
Délai de réponse attendu : 10 s au plus par appel, puis abandon (M-27). Aucun nouvel essai automatique. À inscrire dans `docs/DECISIONS.md`.

---

## 11. Tests
Les tests sont dans les lots, deux tableaux par lot : **TG** (GeometryKit et AIKit, automatiques, `cd Packages/ForgeKit && swift test`, Linux et Mac) et **TI** (sur l'iPhone du client, manuels, à reporter dans `docs/TESTS-IPHONE.md`). Chaque critère d'acceptation des fiches F-xxx a au moins un test. F-111 (portes de la rue) et le multi-bâtiments de F-29 : TG-80 à TG-85 et TI-80 à TI-85, lot 2. F-92 n'existe pas (numéro non attribué dans `specification.md`).

---

## 12. Exigences chiffrées
| Sujet | Exigence | Mesure |
|---|---|---|
| iPhone pris en charge | iPhone 15 Pro et suivants (LiDAR) ; `RoomCaptureSession.isSupported` faux : boutons de relevé masqués, saisie à la main seulement | TI |
| Redessin | une cote changée redessine plan, façade, toit et coupe en moins de 1 s (F-104) sur iPhone 15 Pro | TI chronomètre ; TG : calcul < 50 ms sur Mac |
| Surfaces | `SurfaceReport` d'une maison de 15 salles en moins de 100 ms sur iPhone 15 Pro | TG (Mac, < 30 ms) |
| Brouillon | écrit toutes les 10 s pendant E-03 et à chaque correction ; une coupure perd au plus 10 s de relevé de la salle en cours, aucune salle finie | TI F-98 |
| Assemblage | `StructureBuilder` sur 6 salles : moins de 30 s (supposé, à mesurer) ; au-delà, l'écran montre « Assemblage des salles… » sans limite | TI |
| Relocalisation | 30 s au plus avant M-06 | TI |
| 3D | E-07 s'ouvre en moins de 3 s pour 15 salles ; rotation à 30 images par seconde au moins | TI |
| Export du dossier | pièces d'un projet porte (6 fichiers) en moins de 20 s ; avec 6 portes de la rue, planche comprise, en moins de 30 s | TI |
| Poids | 2.17 ; un niveau de 6 salles avec carte : moins de 80 Mo (supposé) ; 1 Go libre exigé avant un relevé | TI |
| Chaleur, scan de pièce | protocole F-97 : objets de 5 et 30 cm, pièce à environ 20 °C, sans coque, pas en charge, batterie > 50 %, « Mesures seules » ; en 3 minutes jamais « chaud » au résumé, cadence la plus basse ≥ 28 | TI lot 3 |
| Chaleur, relevé | 3 salles relevées (environ 10 min) : jamais « trop chaud » | TI lot 3 |
| Écarts | portes communes coïncidant à moins de 10 cm (F-29) ; niveaux à moins de 15 cm (F-86) ; façade : porte à 3 cm près de sa cote (F-94) ; pente à 1° près (F-109) | TI |
| Vie privée | aucune photo exportée ne contient de position ; aucun plan lisible iPhone verrouillé | TI F-99 |

---

## 13. Choix faits sans le client, puis questions

### 13.1 Choix (les plus visibles d'abord)
| Choix | Où il se voit | Autre possibilité |
|---|---|---|
| Surfaces affichées au dixième de m² (« 23,8 m² ») alors que les critères de F-89 et F-108 écrivent 23,76 et 7,00 ; les centièmes sont vérifiés par les tests du moteur | E-01, E-16, E-18 | afficher au centième partout |
| Plan de situation (DPC1) dessiné avec les seules parcelles du cadastre autour de la maison, sans noms de rues ni fond de carte | DPC1 exporté | fond « Plan IGN » (nouveau service IGN à ajouter à DECISIONS) |
| Lucarne proposée : largeur de la baie du dessous, hauteur 1,5 fois la largeur, appui 40 cm sous l'égout, jouées de 15 cm, petit toit à deux pans à 45° | E-30 | partir des ordres de grandeur des fiches UDAP (110 × 200 cm) |
| Face ID **ou code** de l'iPhone pour exporter | E-36 | Face ID seul, sans repli |
| Carte du monde exclue de la sauvegarde de l'iPhone : après une restauration, « Relever à nouveau » passe par une porte commune | E-09 | la garder dans la sauvegarde (10 à 60 Mo par niveau) |
| Liste des murs à mesurer arrêtée quand la marge restante est ≤ 1,0 m² | E-17 | s'arrêter dès que le seuil n'est plus chevauché |
| Classes d'épaisseur : cloison < 15 cm, mur 15 à 45 cm, mur épais > 45 cm | E-08, E-11 | autres bornes |
| Marge d'emprise : ± 15 cm par mur extérieur dont l'épaisseur est grise | E-16, E-17 | ne compter que les cotes de salle |
| Photos du dossier gardées en HEIC, exportées en JPEG | E-36 | JPEG partout |
| Inscription « Photomontage du projet » en bas à gauche de l'image, blanc sur bandeau noir à 60 %, hauteur 3 % de l'image | E-32, DPC6 | dans la légende du PDF seulement |
| Zone urbaine « Je ne sais pas » : seuil de 20 m² appliqué | E-33 | refuser d'annoncer un type |
| Salles migrées marquées « à revoir », modifiables sur le plan, sans 3D | E-01, E-07, E-09 | lecture seule |
| Vitre de la porte posée remplie de gris uni #9AA3AB | E-28, E-32 | détourage automatique (Vision) en premier |
| Fenêtre de toit cotée par défaut « depuis le pied du rampant » | E-29 | « depuis l'égout » par défaut |
| Écran d'essai des surfaces ouvert par 7 touchers sur « Version » | Réglages | interrupteur visible |
| Porte de la rue « Je ne sais pas » retenue par défaut, écrite « autorisation non vérifiée » dans la notice | E-41, DPC11 | ne retenir que les « Oui » |
| Visages et plaques proposés au floutage **déjà cochés** sur les photos des portes de la rue (décochés ailleurs) ; export bloqué par M-63 tant qu'une zone proposée n'est ni floutée ni retirée | E-41, E-34 | même règle que les autres photos (proposé, non coché) |
| Planche « Insertion dans la rue » : un PDF A3 paysage à part, joint à DPC6, et non une pièce DPC numérotée | E-36 | mettre les photos dans DPC6 |
| Phrase des précédents écrite dans DPC11 (notice) ; sans DPC11 (hors secteur protégé), dans DPC5 | DPC11, DPC5 | une notice à part |
| Six portes de la rue au plus sur la planche (deux colonnes de trois) ; au-delà, les six premières dans l'ordre de R-24 | planche | plusieurs planches |
| Un bâtiment par adresse ; aucune donnée copiée d'un bâtiment à l'autre, même les règles d'une même commune | « Mes projets », E-31 | proposer de copier les règles d'une maison de la même commune |
| Bouton principal fixé en bas des écrans qui défilent (sauf E-01 et E-03) | tous les écrans du complément | bouton au bout de la page, visible après défilement |
| Barre d'outils du plan à plat en icônes seules (le texte s'affiche dans le bandeau de l'outil) | E-08 | deux rangées de boutons à texte, moins de place pour le plan |
| Bouton retour réduit au chevron quand son texte ne tient pas avec le titre | E-28, E-30, E-32, E-33 | titre raccourci |
| Couleurs comparées sans majuscules ni accents (« Marron » = « marron ») | E-28, E-33 | comparaison exacte du texte tapé |
| Avant / après s'ouvre sur « Après » ; rideau vertical, avant à gauche du doigt, après à droite | E-32 | s'ouvrir sur « Avant » |
| Contrôles du PLU affichés pour la lucarne choisie (alignement, proportion, largeur) et pour le pan entier (espacement, nombre, moitié de toiture) | E-30 | un tableau par lucarne |
| Sans mur mitoyen, les fenêtres de toit se cotent depuis le bord gauche du toit vu de la rue | E-29 | depuis le bord droit |

### 13.2 Questions que lui seul peut trancher (en cartes à choix)
1. Janzé : ta parcelle porte « ancien bâtiment agricole reconverti » (zone A probable, pas UC) ; envoie l'extrait de règlement de ta zone et l'article sur les lucarnes : « alignées sur les ouvertures du dessous » veut-il dire l'axe de chaque lucarne sur l'axe d'une baie ? Et s'il n'y a pas de baie dessous ? (attendu depuis le 29/12 ; R-13 et M-46 en dépendent)
2. ~~« Classé AA » : sur quel document l'as-tu lu ?~~ Répondu le 29/12 à 12 h 10 : mention de ta parcelle au plan du PLU de Janzé (ancien bâtiment agricole reconverti en maison).
3. Quelles sont les cotes de la porte alu (fiche du magasin) et de la baie actuelle, en cm ? (M-45)
4. Combien de fenêtres de toit deviennent des lucarnes, et peux-tu monter dans les combles pour les mesurer ?
5. Plan de situation : parcelles seules (sans noms de rues), ou fond de carte IGN avec les rues (un service public de plus) ?
6. Surfaces : au dixième (« 23,8 m² ») ou au centième (« 23,76 m² ») ?
7. Export des plans : Face ID seul, ou Face ID ou code ?
8. Laquelle de tes deux maisons a un ou deux côtés collés au voisin (Janzé ou Saint-Pol-de-Léon) ?
9. Les portes d'en face, du bout de la rue et de ta voisine à Saint-Pol-de-Léon : sais-tu si elles ont été autorisées en mairie, et en quelle année ? (« Je ne sais pas » est accepté, R-24)
10. Saint-Pol-de-Léon : as-tu le règlement local (PLU ou site patrimonial) ? Sinon Forge te dira de le demander en mairie.

Document réalisé avec la méthode skill-projet-complet, © 2026 Rudolph Nativel.
