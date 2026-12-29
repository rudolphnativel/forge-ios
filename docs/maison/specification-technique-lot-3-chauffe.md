# Spécification technique, lot 3 : la chauffe du scan et l'essai gardé

Lot du socle `specification-technique.md` (noms, données, règles R-xx, messages M-xx : voir le socle, jamais redits ici). Fonctionnalités : F-97 (priorité « utile » depuis le 29/12 à 11 h 47, « chaude » étant une erreur de dictée) et la part de F-68 qui sert à la mesurer (« Mesures seules », pour un scan de pièce et pour un relevé de niveau). Le reste de F-68 (« Tout garder » à 2 prises par seconde, « Seulement la zone de la pièce ») appartient au chantier du scan fiable (F-68 à F-84) et n'est pas décrit ici.
Ordre : T-20 d'abord (pour mesurer avant de corriger), essai TI-70 « avant », puis T-19 étape 1, essai TI-70 « après » ; T-19 étape 2 seulement si TI-70 échoue.

---

## 8. Fiches d'écran (lot 3)

### E-06 Pause : l'iPhone refroidit
F-97. Fichier nouveau `App/Views/ThermalPauseView.swift`, plein écran au-dessus de E-03 ou de E-39 (la caméra est arrêtée dessous).
De haut en bas :
1. Icône thermomètre 48 pt `Theme.warning`.
2. Titre M-51 (22 pt gras).
3. « État de l'iPhone : {trop chaud | chaud | tiède | normal} », mis à jour à chaque `thermalStateDidChangeNotification`.
4. « Encore {m} min {ss} s » (compte à rebours de 5 min depuis l'entrée en pause) ; à 0 : masqué.
5. Carte « Pendant ce temps » :
   - relevé de maison : « Prends une cote au mètre : » puis la prochaine cote de E-15 (même ordre), son libellé, le champ (clavier `.decimalPad`, micro, règles de E-15) et « Valider » ; validée : `.measured` (noire), R-08, puis la suivante s'affiche ;
   - scan de pièce : « Note une cote au pied à coulisse : » champs « Ce que tu mesures » (texte, 1 à 40 caractères, ex. « diamètre du trou ») et « Valeur (mm) » (0,1 à 1 000) ; « Valider » l'ajoute aux notes du scan en cours (`ScanTake.notes`, nouveau champ `[String: Double]`), proposées ensuite comme cotes mesurées dans le mode utilisé (choix : simple note, sans brancher F-60 ici).
6. `PrimaryButton` « Reprendre » : actif quand l'état est « tiède » ou « normal » et que le compte à rebours est à 0 ; sinon libellé « Reprendre (dans {m} min {ss} s) » ou « Reprendre (l'iPhone est encore chaud) ».
7. `GlassButton` « Arrêter là » : scan de pièce : ferme le scan, le brouillon et ses prises sont gardés (existant, 7 jours) ; relevé : ferme E-03, les salles finies sont gardées.
Interruption pendant la pause (appel, app quittée) : au retour, la pause reprend avec le temps restant calculé depuis l'heure d'entrée.
Reprendre : scan de pièce : `FreeScanner.resume()` (existant) ; relevé : relocalisation T-03 (E-05).

### E-39 Scan libre (changé)
F-97, F-68. Fichier `App/Views/FreeCaptureView.swift`.
1. L'interrupteur existant « Garder cet essai (dans Fichiers) » devient un sélecteur à trois choix, sous le même titre « Garder cet essai » : « Non » (défaut), « Mesures seules », « Tout garder » (comportement existant : prises et `essai.json`, plus le fichier de mesures). Sous « Tout garder », la ligne existante sur le poids est gardée.
2. Pendant le scan : bandeau M-50 tant que l'état est « chaud » ; passage à « trop chaud » : E-06.
3. Mode essai (réglage caché existant, ou « Mesures seules » actif) : en haut à droite, une pastille « {état} · {n} im/s » mise à jour toutes les 5 s.
4. Fin d'un essai gardé : la ligne existante « Essai gardé dans Fichiers › Forge › Essais › {nom} » devient un bouton qui ouvre E-40.
Les textes existants du scan ne changent pas.

### E-40 Résumé de l'essai
F-68, F-97. Fichier nouveau `TrialSummaryView.swift`. Ouvert depuis E-39, E-03 (fin d'un niveau relevé avec « Garder cet essai (mesures seules) » en E-02) ou Réglages › Scans › « Essais gardés » (existant, qui gagne une liste).
1. Titre « Essai du {date} » (R-22).
2. Lignes (17 pt) : « Durée : {m} min {ss} s » ; « Type : scan de pièce » ou « Type : relevé du {niveau}, {n} salles » ; « État le plus chaud : {nom} » ; « Cadence la plus basse : {n} images par seconde » ; « Batterie : {a} % → {b} % » ; « Poids : {taille} » ; « Où : Fichiers › Sur mon iPhone › Forge › Essais ».
3. Si l'état le plus chaud est « chaud » ou « trop chaud », ou la cadence la plus basse < 28 : ligne `Theme.warning` « Cet essai ne passe pas le critère de chaleur (jamais « chaud », 28 images par seconde au moins). ».
4. `ShareLink` « Partager le fichier » (rien ne part sans ce geste) ; « Effacer l'essai » (alerte « Effacer cet essai ? », « Effacer »).

---

## 9. Fiches de traitement (lot 3)

### T-19 Réglages de chauffe du scan de pièce
F-97. Fichiers `Packages/ForgeKit/Sources/ScanKit/FreeScanner.swift`, `ScanKit/ThermalWatch.swift` (nouveau), `GeometryKit/DepthFusion.swift` (étape 2 seulement).
Étape 1 (à livrer) :
1. Retirer `config.sceneReconstruction = .mesh` de `run(reset:)`. Le repli de fin (`fallBackToLidar`) n'utilise plus `lidarMesh(from:)` (qui lisait les `ARMeshAnchor`) mais la surface fusionnée (`fusion.surface()`) ; si elle est vide, le message d'échec existant du repli s'affiche.
2. Une seule profondeur : ne demander que `.sceneDepth` (retirer `.smoothedSceneDepth`) ; `depthFrame(from:)` lit `frame.sceneDepth`.
3. Format vidéo : premier format de `ARWorldTrackingConfiguration.supportedVideoFormats` en 1920 × 1440 à 30 images par seconde ; s'il n'existe pas, le format par défaut (et le journal le dit).
4. `ThermalWatch` (`@MainActor`, `@Observable`) : lit `ProcessInfo.processInfo.thermalState` puis s'abonne à `thermalStateDidChangeNotification` ; expose `level` (`.normal`, `.warm`, `.hot`, `.tooHot` = nominal, fair, serious, critical) et la partie pure `ThermalPolicy.settings(for:)` (testable) :
| Niveau | Intervalle de fusion et de filet | Prise si déplacement > | ou rotation > | Autre |
|---|---|---|---|---|
| `.normal` | 0,5 s (existant) | 7 cm (existant) | 0,2 rad (existant) | — |
| `.warm` | 1,5 s | 10 cm | 0,26 rad (15°) | — |
| `.hot` | 3 s | 10 cm | 0,26 rad | M-50 |
| `.tooHot` | arrêt | — | — | `view.session.pause()`, minuterie arrêtée, prises gardées, E-06 ; remplace le refus actuel « L'iPhone chauffe : termine le scan ou fais une pause » |
5. La règle de reprise (5 min et état ≤ `.warm`) est dans `ThermalPolicy.canResume(since:level:now:)`, testée.
6. Journal : « Scan libre : chaleur {nom} » à chaque changement ; « Scan libre : format vidéo {l}×{h} à {n} im/s ».
Étape 2 (seulement si TI-70 « après » échoue ; rattachée à F-71 par la relecture du 29/12) : fusion qui ne refait que les blocs de 8³ cases touchés par la dernière prise, en `Float`, couverture toutes les 2 s sans allocation par case, filet mis à jour sur place par `LowLevelMesh` (iOS 18+, socle 1.2). Chaque changement est mesuré par TI-70 avant le suivant.
Échecs : un format vidéo refusé par ARKit (erreur de session) → relance avec le format par défaut, une fois.

### T-20 Essai gardé « Mesures seules »
F-68, F-97. Fichier nouveau `ScanKit/TrialRecorder.swift` (partie pure `TrialSummary` testée dans `ScanKitTests`).
1. Démarre avec le scan (E-39) ou le relevé (E-03, si l'interrupteur de E-02 est mis) ; s'arrête à la fin, à « Arrêter là » ou à la fermeture.
2. Cadence : compteur d'images reçues par `session(_:didUpdate:)` (ou lecture de `currentFrame` à chaque tour de minuterie en comptant les `timestamp` nouveaux, au choix du développeur), moyenne sur 5 s.
3. Toutes les 5 s, et à chaque changement d'état de chaleur, une ligne dans `Documents/Essais/Essai du {AAAA-MM-JJ HHhMM} mesures.csv` (séparateur `;`, UTF-8, en-tête) :
`heure;etat;images_par_s;batterie_pct;en_charge;fusion_ms;triangles;prises;salles`
ex. `14:05:35;tiède;29,4;81;non;42;18 230;37;` (scan) ou `14:05:35;normal;58,9;81;non;;;;2` (relevé). `batterie_pct` par `UIDevice.current.batteryLevel` (surveillance activée pendant l'essai). Écriture par ajout, sur une file à part ; poids attendu < 50 Ko pour 10 minutes.
4. À la fin : `TrialSummary` (durée, état le plus chaud, plus basse moyenne de 5 s, batterie début et fin, poids) écrit en dernière ligne commentée `# resume;…` et affiché en E-40.
5. Le fichier est dans `Documents/Essais` (visible dans Fichiers, exclu de la sauvegarde, existant) ; rien ne part seul ; effaçable depuis E-40 et Réglages › Scans.
6. Journal : « Essai : mesures gardées dans {nom} ».

---

## 11. Tests (lot 3)

### 11.1 Tests automatiques (ScanKitTests, parties pures)
| Test | F-xxx | Critère | Départ | Geste | Résultat exact | T |
|---|---|---|---|---|---|---|
| TG-70 | F-97 | correspondance des états | `.nominal`, `.fair`, `.serious`, `.critical` | `ThermalPolicy.settings(for:)` | 0,5 s / 1,5 s / 3 s / arrêt ; noms « normal », « tiède », « chaud », « trop chaud » | T-19 |
| TG-71 | F-97 | fin de pause | pause entrée à 10:00:00 ; trois cas : (a) 10:03:00 et `.fair`, (b) 10:06:00 et `.critical`, (c) 10:05:00 et `.nominal` | `canResume` | (a) faux ; (b) faux ; (c) vrai | T-19 |
| TG-72 | F-68 | résumé | CSV de 36 lignes (3 min), états normal puis tiède, cadences 30 / 29,4 / 27,8 en moyennes de 5 s | `TrialSummary` | « tiède » ; 27,8 ; critère non passé | T-20 |
| TG-73 | F-68 | une ligne par changement | 2 changements d'état entre deux pas de 5 s | enregistreur simulé | 2 lignes en plus des lignes régulières | T-20 |

### 11.2 Tests sur l'iPhone (manuels)
| Test | F-xxx | Critère | Départ | Geste | Résultat exact | E/T |
|---|---|---|---|---|---|---|
| TI-70 | F-97 | protocole chaleur | objets de 5 cm et 30 cm, pièce à environ 20 °C, iPhone sans coque, pas en charge, batterie > 50 % ; « Mesures seules » | scan libre de 3 minutes par objet, avant puis après T-19 étape 1 | après : E-40 de chaque essai : jamais « chaud » ; cadence la plus basse ≥ 28 | E-39, E-40 |
| TI-71 | F-97 | relevé | maison, 3 salles, « Garder cet essai (mesures seules) » en E-02 | relever 3 salles (environ 10 min) | E-40 : état le plus chaud différent de « trop chaud » | E-03, E-40 |
| TI-72 | F-68 | essai dans Fichiers | après TI-70 | Fichiers › Sur mon iPhone › Forge › Essais | « Essai du … mesures.csv » avec son poids ; E-40 affiche l'état le plus chaud et la cadence la plus basse | T-20 |
| TI-73 | F-97 | pause utile | état forcé « trop chaud » (condition d'appareil « état thermique critique » d'Xcode sur le Mac du client : à vérifier ; sinon scan long au soleil) pendant un relevé | attendre | salle finie « à revoir » ; E-06 ; une cote au mètre validée passe en noir ; « Reprendre » inactif avant 5 min | E-06 |
| TI-74 | F-97 | rien de perdu | TI-73 pendant un scan de pièce | « Reprendre » après 5 min et retour à « tiède » | le scan reprend avec toutes ses prises (compteur identique) | E-06 |
