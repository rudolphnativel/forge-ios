# Spécification technique, lot 1 : le relevé et la maison revue

Lot du socle `specification-technique.md` (noms, données, règles R-xx, messages M-xx : voir le socle, jamais redits ici). Fonctionnalités : F-29, F-30, F-31, F-32, F-85, F-86, F-87, F-88, F-89, F-90, F-91, F-96, F-98, F-100, F-102, F-108.
Ordre de réalisation conseillé (spécification partie 14) : T-21 et T-08 d'abord (sans iPhone), puis T-01 à T-03 avec E-02, E-03, E-05, puis E-07, E-08, E-09, E-10, puis le reste.

---

## 8. Fiches d'écran (lot 1)

### E-01 Ma maison
F-29, F-31, F-96, F-108. Fichier : `App/Views/House/HouseView.swift` (refondu). Retirés : le `Stepper` « Épaisseur des murs », le texte de pied « Glisse une salle vers la gauche… », la carte de surface simplifiée (`areaCounter`, `AreaStatus`), la méthode `add(_:)` qui posait les salles « à droite ».
De haut en bas (390 pt) :
1. Barre : titre = `Building.name` ; bouton « Renommer » (crayon) à droite.
2. Si un brouillon existe : bandeau M-08 avec « Reprendre » (→ E-05) et « Plus tard » (masque le bandeau jusqu'au prochain lancement).
3. Première visite seulement : M-01 et M-02, bouton « Compris » (clé existante `conseilsMaisonVus`).
4. Carte « Surfaces » (`Card`) : « Surface de plancher » puis valeur en 34 pt gras et marge (« 148,0 m², à 3,0 m² près ») ; « Emprise au sol » et sa valeur ; si R-12 chevauche : ligne M-24 en `Theme.warning` ; bouton « Voir le détail » (→ E-16). Aucune salle : carte masquée.
5. `PrimaryButton` « Relever ma maison » (→ E-02 en mode niveau). Si `RoomCaptureSession.isSupported` est faux : masqué.
6. `GlassButton` « Relever une seule salle » (→ E-02 en mode salle) ; même règle.
7. Une section par niveau existant, dans l'ordre Cave, Rez-de-chaussée, 1er, 2e, Combles. En-tête : nom du niveau, et à droite « Niveaux » (→ E-14). Une ligne par salle : nom (17 pt gras), dessous « 12,4 m² · hauteur 2,48 m » (R-21), badge « à revoir » (`Theme.warning`) si `needsReview`. Toucher → E-09. Glisser vers la gauche garde « Renommer » et « Supprimer » (existant ; « Supprimer » passe par M-12).
8. Bouton « Ajouter une salle à la main » (feuille existante `ManualRoomSheet`, qui gagne le choix du niveau et crée une salle `.manual` posée au centre du niveau ; placement ensuite au doigt en E-08).
9. Section « La maison » : « Voir en 3D » (→ E-07), « Plan à plat » (→ E-08), « Vérifier les cotes : {n} sur {total} » (→ E-15), « Plans à exporter » (→ E-19), « Maquette à imprimer » (→ E-20). Actifs dès une salle.
10. Section « La mairie » : « Un projet pour la mairie » (→ E-22).
11. Section existante `ImagineSection` (→ E-38 pour l'extension ; maison neuve si aucune salle).
12. « Salles supprimées ({n}) » (→ E-21), seulement si n > 0.
13. « Où sont mes données » (→ E-37).
14. Pied : M-39.
États : vide (aucune salle) : points 4, 7 et 9 masqués, texte « Aucune salle pour l'instant. » ; chargement de `maison.json` : `ProgressView` « Ouverture de la maison… » ; erreur de lecture : « Je n'arrive pas à ouvrir cette maison. » + « Réessayer » (le fichier n'est jamais effacé) ; hors ligne : sans effet.
Interruption : rien à garder (tout est enregistré à chaque changement, T-22).

### E-02 Quel niveau ?
F-29, F-85, F-86. Fichier nouveau `LevelPickerSheet.swift`. Feuille `.medium`.
1. Titre « Quel niveau ? » (mode niveau) ou « Dans quel niveau est cette salle ? » (mode salle).
2. Cinq boutons pleine largeur, 56 pt : « Cave », « Rez-de-chaussée », « 1er », « 2e », « Combles ». Un niveau déjà relevé porte « déjà relevé · {n} salles » ; le choisir en mode niveau ajoute des salles au même niveau (nouvelle session, raccrochée par R-10 à la première salle relevée de la session).
3. Mode niveau, si un niveau existe déjà : interrupteur « Je pars d'un niveau déjà relevé, sans m'arrêter » (défaut : non) — oui : la nouvelle session commence par la relocalisation sur la carte de ce niveau (T-03), puis le niveau choisi est calé `.sameSession`.
4. M-01 et M-02 à la première ouverture.
5. Interrupteur « Garder cet essai (mesures seules) » (défaut : non) : T-20, résumé en E-40 (lot 3).
6. Bouton « Annuler ».
Choisir un niveau : vérifie 1 Go libre (M-31), puis la caméra (M-40 si refusée), puis ouvre E-03. 5 niveaux existent et on en veut un 6e : impossible, les 5 boutons sont les seuls.

### E-03 Relevé du niveau
F-85, F-90, F-97, F-98. Fichier nouveau `LevelScanView.swift`, plein écran ; s'appuie sur T-01, T-02, T-03, T-07.
De haut en bas :
1. Barre en verre : nom du niveau ; à droite, « Annuler » (alerte « Arrêter le relevé ? Les salles finies sont gardées. » boutons « Arrêter », « Continuer »).
2. Vue RoomPlan (`RoomCaptureView`, plein écran, sous tout le reste).
3. Bandeau d'aide (`HintBanner`) : consignes de RoomPlan traduites (`RoomCaptureSession.Instruction` : `moveCloseToWall` « Approche-toi du mur », `moveAwayFromWall` « Recule du mur », `slowDown` « Plus lentement », `turnOnLight` « Allume la lumière », `normal` « Longe les murs, vise portes et fenêtres », `lowTexture` « Vise un endroit avec plus de détails »), sinon M-03 entre deux salles, M-50 si « chaud ».
4. Carte de la salle en cours, en bas (verre) : nom de la salle (« Salle 2 » tant qu'elle n'est pas dite) ; bouton micro rond 56 pt « Dis ce qu'elle contient » ; sous le micro, la liste à cocher de l'inventaire (« Fenêtre × 2 », « Cheminée × 1 », « Niche × 1 »), chaque ligne modifiable par − et + ; compteur « Salles finies : {n} ».
5. Deux boutons : `GlassButton` « Salle suivante » et `PrimaryButton` « J'ai fini ce niveau ».
Gestes : micro : appui = écoute jusqu'à 2 s de silence ou nouvel appui ; texte lu par T-07 (nom de salle et inventaire). « Salle suivante » : si l'inventaire annonce plus de fenêtres ou de portes que T-02 n'en a trouvées, E-04 s'ouvre et le passage attend sa réponse ; sinon la salle est finie (T-01), M-03 s'affiche, une nouvelle salle commence. « J'ai fini ce niveau » : même contrôle, puis assemblage (T-01) avec « Assemblage des salles… » et `ProgressView`, puis E-07 centré sur le niveau ; si une seule salle a été relevée en mode salle : E-08 en mode « Raccrocher par une porte » (R-10).
Interruption : appel, app en arrière-plan, suivi perdu → T-03 (brouillon déjà à jour, relocalisation au retour, E-05). Chaleur « trop chaud » → R-20 puis E-06.
États : démarrage : « Je prépare la caméra… » ; erreur RoomPlan (`CaptureError`) : M-10 ; aucune salle finie et « J'ai fini ce niveau » : bouton désactivé.

### E-04 Ce que je n'ai pas vu
F-90. Feuille `.medium`, sans fermeture par glissement.
1. Titre M-04 (ex. « Tu as annoncé 2 fenêtres, j'en ai vu 1. »).
2. Boutons : « J'y retourne » (ferme la feuille, la salle continue) ; « Je n'ai vu qu'une fenêtre » (texte construit : « Je n'ai vu qu'{m en lettres} {fenêtre(s)} », ferme et finit la salle, l'inventaire est ramené au relevé) ; « Je l'ajouterai à la main » (finit la salle, crée sur le mur le plus long une ouverture `.pending` de 1 000 × 1 200, allège 900, `addedByHand`, `needsReview = true`).

### E-05 Reprendre le relevé
F-98. Fichier nouveau `ResumeScanView.swift`, plein écran, vue RoomPlan sur l'`ARSession` relancée avec `initialWorldMap` (T-03).
1. M-07 d'abord si le brouillon avait une salle en cours.
2. Bandeau M-05 (nom de la dernière salle finie) et vignette de la dernière salle vue de dessus (contour orange).
3. Compte à rebours discret « {s} s » (30 → 0).
4. `GlassButton` « Raccrocher par une porte » (abandonne la relocalisation : M-06 sans attendre).
Relocalisation réussie (suivi `.normal`) : E-03 reprend, nouvelle salle. 30 s : M-06, puis E-03 en session neuve ; la prochaine salle finie ouvre le raccrochage R-10 en E-08. Pas de carte enregistrée (première salle pas finie, ou carte effacée) : M-06 directement.

### E-07 Maison en 3D
F-87. Fichier nouveau `House3DView.swift` (RealityKit `RealityView`, ou SceneKit comme `MeshPreview` : au choix du développeur).
1. Barre : « Maison en 3D » ; à droite « Niveaux » : menu « Tous », puis chaque niveau (un toucher montre ce niveau seul, F-86).
2. Vue 3D plein écran : pour chaque salle relevée, l'USDZ `.mesh` de son relevé (`niveau.usdz` ou salle seule), placé selon le calage du niveau ; pour une salle `.manual` ou `.legacy`, un volume extrudé du contour à `height`, gris clair, avec M-13 pour `.legacy`. Ajouts à la main (ouvertures, éléments) dessinés en boîtes `Theme.accent` à 50 % avec M-18.
3. Sélecteur segmenté : « Dessus » · « À hauteur d'homme ».
4. Carte du bas (verre, vide au départ : « Touche un mur, une fenêtre ou un élément. »). Après un toucher : nom (« Fenêtre · Salon »), ses cotes en `CoteLabel` (fenêtre : largeur, hauteur, allège ; mur : longueur, épaisseur ; élément : largeur, profondeur, hauteur), et `PrimaryButton` « Corriger » (→ E-08 centré sur l'élément, élément choisi, zoom 1/50) ; `GlassButton` « Ouvrir la salle » (→ E-09), à droite du premier, même hauteur 56 pt. Nom de l'objet et numéro du mur : socle R-30.
Gestes : un doigt tourne, deux doigts zooment et déplacent ; toucher = choisir (contour `Theme.selection`, élément allumé en orange). Une cloison trop fine pour être touchée : se choisit sur E-08 (texte d'aide sous la carte : « Les cloisons fines se choisissent sur le plan à plat. »).
États : chargement « Je prépare la 3D… » ; USDZ illisible pour une salle : volume extrudé et ligne « Relevé 3D illisible pour {nom} : la forme vient du plan. » ; aucune salle : bouton d'accès désactivé en E-01.

### E-08 Plan à plat
F-31, F-87, F-89, F-90, F-91, F-101. Fichier nouveau `FloorPlanEditor.swift` + `FloorPlanCanvas.swift` (dessin repris de `PlanView.draw`, avec épaisseur par mur).
1. Barre : retour « Ma maison » (ou chevron seul, socle partie 5) ; titre « Plan à plat » ; à droite `GlassButton` « Annuler » (flèche ↶) : dépile un `BuildingSnapshot` (20 au plus) ; désactivé si la pile est vide. Sous la barre : sélecteur de niveau pleine largeur (segmenté si ≤ 3 niveaux, menu sinon).
   Ouverture : tout le niveau tient dans la zone du plan avec 16 pt de marge ; depuis « Corriger » (E-07) ou une ligne de « Liste des murs » : centré sur l'objet, zoom 1/50, objet choisi.
2. Plan : murs à leur épaisseur (noir ; gris clair hachuré si épaisseur grise ; `Theme.deduced` si déduite) ; classe affichée au milieu d'un mur gris (« cloison », « mur », « mur épais ») ; mur mitoyen hachuré en diagonale avec « mitoyen » ; ouvertures (porte : arc d'ouverture ; fenêtre : double trait `Theme.windowLine` ; passage : vide ; `.pending` : pointillé orange) ; éléments (rectangle ; niche hors de la hauteur de coupe de 1 m : pointillé) ; nom et surface au centre de chaque salle ; cotes de longueur le long des murs, en `CoteLabel` (une cote par mur, côté extérieur de la salle ; étiquettes de 12 pt à l'échelle 1/100, qui grandissent avec le zoom et se masquent sous 9 pt apparents) ; objet choisi : contour `Theme.selection` 3 pt.
3. Barre d'outils du bas (5 boutons ronds en verre de 56 pt, icône seule, socle partie 5) : « Ajouter une fenêtre » (`window.casement`), « Ajouter une porte » (`door.left.hand.open`), « Ajouter un élément » (`cube`), « Niveaux » (`square.3.layers.3d`, → E-14), « Liste des murs » (`list.bullet`) ; noms d'icônes SF Symbols à vérifier dans Xcode. Outil d'ajout touché : bouton allumé `Theme.accent` et bandeau M-64, M-65 ou M-66 ; retoucher l'outil l'arrête.
4. Carte de l'objet choisi, entre le plan et la barre d'outils (verre) : nom (R-30, 20 pt gras) et à droite son type (« Extérieur », « Entre deux salles », « Mur mitoyen », « Je ne peux pas y aller » pour un mur) ; ses cotes en `CoteLabel` (mêmes cotes que E-07 point 4), une par ligne, libellé à gauche, valeur à droite ; puis `PrimaryButton` « Modifier » (→ E-11, E-12 ou E-13) et à sa droite `GlassButton` « Fiche de salle » (→ E-09 de la salle de l'objet ; pour un mur entre deux salles, la salle du côté touché). Une salle choisie (toucher à l'intérieur, loin de tout mur) : nom, « {surface} · hauteur {h} », et `PrimaryButton` « Fiche de salle » seul. Rien de choisi : carte masquée. Maquette : `maquettes/E-08-plan-a-plat.png`.
Gestes : pincer pour zoomer (1/20 à 1/500 à l'écran), glisser à un doigt pour déplacer ; toucher = choisir (bande de 44 pt, partie 5 du socle) ; en mode « Raccrocher par une porte » (R-10) : bandeau « Touche la porte commune dans la nouvelle salle. » puis « Touche la même porte dans une salle déjà relevée. », puis « Écart : {d} cm » en mode essai et bouton « Valider ». Ajouter une fenêtre : toucher un mur → E-12 prérempli (centre au toucher, 1 000 × 1 200, allège 900). Salle `.manual` : glisser une salle choisie la déplace, deux doigts la tournent.
« Liste des murs » : feuille, une ligne par mur (« Salon · mur 2 · 4,25 m · 98 cm »), toucher → E-11.
États : vide : « Aucune salle à ce niveau. » ; deux salles qui se recouvrent de plus de 3 cm hors cloison : zone en rouge 30 % et ligne « Deux salles se chevauchent : corrige une cote ou déplace une salle. ».

### E-09 Fiche de salle
F-88, F-102. Fichier nouveau `RoomSheetView.swift`.
1. Titre : nom ; badge « à revoir » si `needsReview` ; M-13 si `.legacy`.
2. Vignette du contour (vue de dessus, 160 pt de haut).
3. « Surfaces » : surface de plancher de la salle (R-02) et ce qui est retiré, ligne par ligne (`Removal`).
4. « Murs » : une ligne par mur (longueur, épaisseur, type) → E-11.
5. « Ouvertures » → E-12 ; « Éléments » → E-13 ; un élément `.niche`, `.radiator` ou une embrasure profonde de plus de 20 cm porte le bouton « Fabriquer une pièce ici » (F-102 → Créer, existant, avec une tablette aux cotes du creux, toutes grises ; à l'export, M-56 tant qu'une cote est grise).
6. « Cotes à confirmer : {n} » → E-15 filtré sur la salle.
7. « Photos » : photos du dossier rattachées (lot 2), vignettes.
8. Boutons : « Renommer » (alerte avec champ, 1 à 30 caractères, existant), « Relever à nouveau » (→ E-03 en mode salle, sur le niveau de la salle, puis E-10), « Supprimer » (M-12 puis M-11 et R-18).
États : salle sans relevé (`.manual`) : « Relever à nouveau » devient « Relever cette salle ».

### E-10 Garder lequel ?
F-88. Feuille plein écran après un nouveau relevé d'une salle existante.
1. Titre « Garder lequel ? ».
2. Deux plans côte à côte (195 pt chacun) : « Avant » (contour actuel) et « Après » (nouveau, raccroché par R-10 ou par la relocalisation) ; différences de longueur > 5 cm en orange.
3. Liste des changements : « Mur 2 : 4,10 m → 4,18 m » ; M-26 pour chaque cote `.measured` contredite de plus de 10 cm.
4. `PrimaryButton` « Garder le nouveau » ; `GlassButton` « Garder l'ancien ».
« Garder le nouveau » : la salle prend le nouveau contour, ouvertures et éléments relevés ; les `.measured` sont gardées et réappliquées par R-08 (celles qui contredisent restent noires, écart affiché) ; l'ancien relevé brut reste dans `scanRecords`. « Garder l'ancien » : aucune cote ne change ; le nouveau relevé brut est gardé quand même (jamais effacé seul).

### E-11 Mur
F-89, F-101. Feuille `.medium`, fichier nouveau `WallSheet.swift`.
1. Titre « Mur {i} · {salle} » ; si partenaire : « entre {salle A} et {salle B} ».
2. « Type » (segmenté) : « Extérieur », « Entre deux salles » (seulement si un partenaire existe), « Mur mitoyen », « Je ne peux pas y aller ». Choisir « Mur mitoyen » affiche M-55.
3. « Épaisseur » : `CoteLabel` en 34 pt ; boutons « ~1 m », « ~20 cm », « ~10 cm », « Mesurer ».
4. « Mesurer » : champ numérique (clavier `.decimalPad`, unité cm), bouton micro (T-07) ; règle R-05, texte si faux M-20 ; validé : `.measured`, noir.
5. « Longueur » : `CoteLabel` ; « Mesurer » (champ en m, bouton micro) → R-08.
6. Pour un mur `.party` ou `.unreachable` : ligne « Épaisseur estimée tant que tu ne l'as pas mesurée. ».
Validation : un choix rapide (« ~1 m »…) ou le type s'applique au toucher ; un champ s'applique par la touche « Valider » de la barre au-dessus du clavier ou en quittant le champ (snapshot pour « Annuler », puis M-67). Champ en m : une saisie > 50 sans unité est comprise en cm, > 1 000 en mm (même règle que E-15) ; champ en cm : > 150 sans unité compris en mm. M-25 si la cote mesurée s'écarte de plus de 10 cm du relevé ; M-21 si R-08 refuse (la saisie reste dans le champ, rien n'est appliqué). Pour un mur partenaire, l'épaisseur est écrite sur les deux côtés.

### E-12 Ouverture
F-90. Feuille `.large`, fichier nouveau `OpeningSheet.swift`.
1. Titre « Fenêtre », « Porte », « Passage » ou M-14 si `.pending`.
2. Type (segmenté) : « Fenêtre », « Porte », « Passage ».
3. Champs (cm, `.decimalPad`, micro) : « Largeur » (30 à 600), « Hauteur » (30 à 350), « Allège » (0 à 250 ; masqué pour une porte et un passage), « Profondeur d'embrasure » (0 à 150). Texte si faux : « Entre {min} et {max} cm. ».
4. Aide : « Vise le cadre, jamais la vitre. Mesure la largeur au mètre. »
5. « Position sur le mur » : curseur de 0 à longueur − largeur, valeur affichée « à {x} m du coin ».
6. Étiquette M-18 si ajoutée à la main ; bouton « Supprimer » (destructif, sans alerte, « Annuler » de E-08 la rétablit).
La profondeur d'embrasure applique R-06 point 2 au mur.

### E-13 Élément fixe
F-91, F-102. Feuille `.large`, fichier nouveau `FixtureSheet.swift`.
1. Titre : type ; M-15 si reconnu et non confirmé, avec bouton « C'est bon » (`confirmed = true`).
2. Type (liste) : les 7 de 2.8 ; « Autre » ouvre un champ « Nom » (1 à 30 caractères).
3. Cotes (cm, micro) : « Largeur », « Profondeur », « Hauteur », « Hauteur du bas » (0 à 300).
4. Corps de cheminée : interrupteur « Réunir les murs autour » (défaut : oui) — les morceaux de mur trouvés autour sont réunis en un seul mur coté d'angle à angle (T-02 point 5).
5. Insert ou poêle dans une salle qui a un corps de cheminée : M-16 ; « Oui » met `inside`, l'insert ne compte pas à part et se dessine dans la cheminée.
6. Niche : posée dans le mur choisi, creuse le mur sur sa profondeur ; M-17 si profondeur > épaisseur du mur ; bouton « Fabriquer une pièce ici » (F-102).
7. « Supprimer ».

### E-14 Niveaux
F-86. Fichier nouveau `LevelsView.swift`.
1. Une ligne par niveau : nom, « {n} salles », état du calage : « niveau de référence », « calé par l'escalier · écart {d} cm », « calé par deux repères · écart {d} cm », M-19, ou « pas calé » (`Theme.warning`).
2. Par niveau non de référence : « Aligner ce niveau » → feuille avec trois choix : « Par l'escalier » (actif si un escalier existe en bas et en haut), « Par deux repères », « À la main ». Chaque choix ouvre E-08 sur ce niveau, en transparence sur le niveau du dessous (50 %), avec la consigne : « Touche le même angle sur les deux niveaux, deux fois. » ou « Glisse et tourne le niveau jusqu'à ce qu'il tombe sur l'autre. ». Résultat : M-23 si > 15 cm.
3. « Hauteur d'étage » : `CoteLabel`, « Mesurer » (m).
4. « Relever un autre niveau » → E-02.
5. « Supprimer ce niveau » (alerte « Supprimer le {niveau} et ses {n} salles ? Elles restent 30 jours dans « Salles supprimées ». »).

### E-15 Vérifier les cotes
F-30, F-100. Fichier `DimensionsView.swift` (refondu ; le principe « une cote par écran » est gardé).
1. « {n} cotes sur {total} vérifiées » (liste de F-30 : par salle longueur, largeur, hauteur ; par ouverture largeur, hauteur, allège, embrasure ; une épaisseur par mur ; 3 cotes par élément fixe ; une longueur par façade ; 2 hauteurs par pan de toit). Ordre : d'abord les murs de E-17 s'il y en a, puis par niveau et par salle.
2. Libellé de la cote (« Salon : longueur »), 22 pt gras.
3. « Relevé : 4,10 m » (gris).
4. Champ en 56 pt arrondi, prérempli de la valeur ; clavier `.decimalPad` ; unité affichée à droite (« m » ou « cm » selon la cote).
5. Bouton micro 56 pt « Dicter » (T-07) ; le texte entendu s'affiche dessous, puis la valeur lue.
6. M-25 si écart > 10 cm ; M-21 si R-08 refuse ; M-22 si lecture impossible.
7. Boutons : « Précédente », « Garder le relevé » (la cote reste grise, passe à la suivante ; elle n'est plus comptée « à vérifier » mais reste grise — choix), `PrimaryButton` « Valider et suivante » (dernière : « Valider »).
Valider : `.measured`, noir, R-08, snapshot. Saisie > 50 sans unité dans un champ en m : comprise en cm, > 1 000 en mm (règle existante gardée).

### E-16 Surfaces
F-96, F-108. Fichier nouveau `SurfacesView.swift`.
1. « Surface de plancher » : total et marge ; dessous, par niveau, puis par salle : surface, et chaque retrait (« − 3,2 m² · hauteur de 1,80 m ou moins », « − 2,1 m² · trémie d'escalier », « − 14,0 m² · garage », « embrasures sur l'extérieur : 1,4 m², non comptées », « Corps de cheminée : compté, à vérifier »).
2. « Emprise au sol » : total, marge, `footprintNotes` (« dont un mur mitoyen estimé »).
3. Encadré « Pourquoi deux chiffres ? » : « La surface de plancher se mesure à l'intérieur des murs, sans les parties basses sous le toit ni le garage. L'emprise au sol est la place que prend la maison au sol, murs compris. Les seuils de la mairie regardent l'une ou l'autre. »
4. Les seuils (R-11) avec source, « vérifiée le », « lue le », état ; M-35 si plus de 6 mois.
5. Champ de recherche « Chercher un seuil » : contient « 124 » → M-36.
6. Si chevauchement : carte M-24 → E-17.
7. Pied : M-39.

### E-17 Près d'un seuil
F-100. Fichier nouveau `NearThresholdView.swift`.
1. Carte M-24 avec le seuil.
2. « {surface} m², à {marge} m² près » et une barre horizontale : intervalle surface ± marge, trait vertical au seuil.
3. Liste des murs à mesurer (R-12), chacun avec « réduit la marge de {x} m² » ; toucher → E-15 sur cette cote.
4. Quand plus rien ne chevauche : « Le seuil n'est plus en jeu : {surface} m², à {marge} m² près. » (`Theme.success`).

### E-18 Essai des surfaces
F-108. Caché (socle 1.4). Fichier nouveau `SurfaceTrialView.swift`. N'écrit rien dans les maisons.
1. Liste de salles tapées : nom, longueur, largeur (m), hauteur (m), usage, épaisseur des 4 murs (cm), rampant (interrupteur ; hauteur basse, hauteur haute, mur au pied).
2. « Ajouter une salle » ; les salles sont posées côte à côte le long de x, cloisons communes.
3. Résultat en direct : le rapport de E-16 (même vue), avec en plus les valeurs à deux décimales (« 7,00 m² sur 20,00 m² »), pour l'essai seulement.

### E-19 Plans à exporter
F-31. Fichier `PlanView.swift` (refondu).
1. Choix du document : « Plan du niveau » (un par niveau), « Coupe », « Façades » (lot 2), « Plan de toiture » (lot 2).
2. Aperçu du PDF (`PDFKit` ou image rendue), page entière.
3. « Échelle » : 1/50, 1/100 (défaut), 1/200 ; « Papier » : A4, A3 (choisi seul s'il faut : le plus petit qui contient le dessin à l'échelle ; s'il ne tient pas sur A3 : ligne « Trop grand pour l'A3 à cette échelle : choisis 1/200. » et export désactivé).
4. Cartouche visible sur l'aperçu : nom de la maison, document, niveau, « 1/100 », date, barre d'échelle de 1 m, nord si connu, M-39 en petit.
5. `PrimaryButton` « Exporter » → T-18 (Face ID, nom de fichier « {maison} {niveau} 1-100.pdf »).
Le plan est coupé à 1 m de haut (niche, élément au-dessus : pointillé).

### E-20 Maquette à imprimer
F-32. `HouseModelSheet.swift`, inchangé à l'écran ; le moteur passe à T-23. Ajouts : ligne « Murs épaissis à 1,2 mm pour l'impression. » si un mur l'a été ; si un niveau dépasse le plateau de Mon atelier (F-16) : ligne « Plus grand que ton plateau ({l} × {w} mm) : je le coupe en {n} morceaux. » et la découpe proposée (choix du développeur pour le tracé, morceaux ≤ plateau − 10 mm).

### E-21 Salles supprimées
F-88. Fichier nouveau `HouseTrashView.swift`.
Liste : nom, niveau, « supprimée le {date}, effacée dans {j} jours ». Glisser : « Restaurer » (R-18, la salle revient à sa place, ses cotes noires intactes) ; « Effacer » (alerte « Effacer {nom} pour de bon ? », bouton destructif « Effacer »). Vide : « Aucune salle supprimée. ».

---

## 9. Fiches de traitement (lot 1)

### T-01 Relevé d'un niveau
F-29, F-85, F-97. Fichier `ScanKit/HouseCapture.swift` (`#if canImport(RoomPlan)`), classe `@MainActor final class LevelCapture`.
1. Une seule `RoomCaptureView` (donc une seule `RoomCaptureSession` et une seule `ARSession`) pour tout le niveau, configurée avec un délégué de session qui renvoie `true` à `sessionShouldAttemptRelocalization`. Un `RoomScanRecord` `.level` (ou `.singleRoom`) est créé, `state = .inProgress`, dossier sous `EnCours/`.
2. « Salle suivante » / « J'ai fini ce niveau » : `captureSession.stop(pauseARSession: false)` ; à la réception du `CapturedRoom` (délégué `captureView(didPresent:error:)` ou `captureSession(_:didEndWith:error:)` + `RoomBuilder(options: [.beautifyObjects])`, au choix du développeur) : écriture immédiate de `salle-<identifier>.json`, conversion T-02, puis `arSession.getCurrentWorldMap` et écriture de `carte.worldmap` (si l'état de la carte le permet ; sinon on garde la précédente), puis `run(configuration:)` pour la salle suivante (sauf fin de niveau).
3. Fin de niveau : `StructureBuilder(options: [.beautifyObjects]).capturedStructure(from:)` sur toutes les salles du niveau ; écriture de `niveau.json` et `niveau.usdz` (`export(to:metadataURL:modelProvider:exportOptions: .mesh)`). Les `Room` finales sont reconverties depuis `structure.rooms` (même repère ; identifiants de salle gardés par `roomPlanID`). Erreur de `StructureBuilder` : M-09, on garde les conversions salle par salle (déjà dans le même repère, la session étant continue) et un USDZ par salle (`salle-<id>.usdz`).
4. Calage : premier niveau → `.reference` ; niveau relevé dans une session partie d'un autre (E-02 point 3) → `.sameSession` ; sinon `.none` (E-14). `story` de RoomPlan est lu et noté dans le journal, il ne décide rien.
5. Déplacement du dossier `EnCours/<id>` vers `Releves/<id>`, protection `.complete`, `state = .finished`, `brouillon.json` effacé. `Level.elevation` : lue sur le sol (y) du relevé si `.sameSession`, sinon valeur par défaut (2.4).
6. Chaleur : écoute de `thermalStateDidChangeNotification` (après une lecture de `thermalState`) ; R-20.
7. Double appui sur « Salle suivante » : ignoré tant que la conversion de la salle précédente n'est pas finie (bouton désactivé).
8. Journal (`ForgeLog.write`) : « Maison : salle {n} finie, {murs} murs, {ouvertures} ouvertures, {objets} objets », « Maison : carte enregistrée {Mo} Mo », « Maison : niveau assemblé en {s} s » ou « Maison : assemblage en erreur : {erreur} », « Maison : chaleur {état} ».
Relevé d'une seule salle (`.singleRoom`) : même chose sans `StructureBuilder` ; la salle n'a pas de repère commun et passe par R-10 en E-08 (sauf première salle du niveau).

### T-02 Conversion `CapturedRoom` → `Room`
F-29, F-85, F-90, F-91. Fichier `ScanKit/HouseCapture.swift`, partie pure dans `GeometryKit/Building.swift` (`Room.fromSurveyedRoom(...)` prend des structures GeometryKit simples : polygone, segments de murs, rectangles d'ouvertures, boîtes d'objets ; testable sur Linux).
1. Contour : `floors.first` et ses `polygonCorners` (repère du sol), transformés en coordonnées du plan ; nettoyage : sommets à moins de 2 cm fusionnés, sommets alignés à 1° près retirés. Sinon : chaîne des murs (extrémités raccordées au plus proche, à moins de 30 cm) → `.wallChain`. Sinon : enveloppe convexe existante → `.convexHull` et `needsReview = true`. Moins de 0,5 m² : échec, M-10. **L'enveloppe convexe n'est plus le premier choix** : un L reste un L.
2. Hauteur : la plus grande hauteur de mur, `.scanned`.
3. Murs : un `Wall` par côté, `.facade`, épaisseur 200 `.estimated` ; T-05 ensuite.
4. Ouvertures : `doors` → `.door` ; `windows` → `.window` ; `openings` → `.passage` si leur bas est à moins de 30 cm du sol, sinon `.pending` (M-14). Placement sur le mur le plus proche (`Building.opening`, existant), cotes `.scanned`.
5. Objets : `fireplace` → `.chimneyBreast` ; `stove` → `.stove` ; `storage` de hauteur ≥ 1 500 mm → `.tallFurniture` ; `stairs` → `.stairs` ; tous `recognized = true`, `confirmed = false`. Autres catégories : ignorées (meubles jamais comptés), mais visibles dans l'USDZ. Corps de cheminée : les murs dont un bout est à moins de 30 cm de la boîte de la cheminée et qui sont parallèles au mur porteur à 5° près sont réunis en un seul côté (sommets intermédiaires retirés).
6. Nom : celui dicté (T-07), sinon `Building.suggestedName` (existant).
7. Cotes `.measured` d'une salle relevée à nouveau : jamais remplacées (E-10).

### T-03 Brouillon et reprise
F-98. Fichiers `HouseCapture.swift`, `App/Model/HouseStore.swift`.
1. `brouillon.json` (`HouseDraft`) réécrit toutes les 10 s pendant E-03 et après chaque salle finie ; protection `.completeUntilFirstUserAuthentication` (lisible iPhone verrouillé après le premier déverrouillage, pour s'écrire pendant un appel).
2. `Building` (`maison.json`) enregistré après chaque salle finie et chaque correction (écriture atomique, `.completeFileProtection`).
3. Au lancement (ou au retour au premier plan avec un brouillon) : M-08 en E-01.
4. « Reprendre » : nouvelle `ARSession` avec `ARWorldTrackingConfiguration.initialWorldMap` = `carte.worldmap` du brouillon ; `RoomCaptureSession(arSession:)` ; E-05. Suivi `.normal` → reprise. 30 s en `.limited(.relocalizing)` → M-06, session neuve, R-10.
5. La salle en cours au moment de la coupure est perdue (RoomPlan ne la rend pas) : M-07.
6. Interruption sans fermeture de l'app (appel court) : `sessionWasInterrupted` → rien ; `sessionInterruptionEnded` → relocalisation sur la carte en mémoire, même règle de 30 s.

### T-04 Calage des niveaux
F-86. `GeometryKit/Building.swift` (`Level.align(...)`, pur). Règle R-09. Après calage : `Level.offset`, `rotation`, `alignment`, `alignmentGap` ; snapshot. Journal : « Maison : niveau {nom} calé ({méthode}), écart {cm} cm ».

### T-05 Déduction des épaisseurs
F-89, F-101. `GeometryKit/Building.swift` (`Building.updateWalls()`), appelé après toute conversion, tout déplacement de salle et toute cote. R-06 et R-07. Ne touche jamais une épaisseur `.measured`. Les `partner` sont recalculés ; un partenaire perdu (salle supprimée) remet le mur en `.facade`, `.estimated`.

### T-06 Cote mesurée qui redessine
F-30, F-31. `GeometryKit/Building.swift` (`Building.applyMeasured(_:to:)`, remplace `confirm(_:value:)`). R-08. Retour : `.applied` (→ M-67) ou `.conflict(a, b)` (→ M-21, où {a} et {b} s'écrivent « {nom de l'objet, R-30} : {valeur} », ex. « Mur 1 · Séjour : 7,12 m » et « Mur 3 · Cuisine : 3,00 m »). Hauteur d'une salle : change `height` seul. Largeur d'ouverture : élargit autour du centre, bornée au mur.

### T-07 Lecture des cotes dictées et de l'inventaire
F-30, F-90. Voix : `SpeechTranscriber(locale: fr_FR)` sur l'iPhone (si `fr-FR` n'est pas dans `supportedLocales` ou n'est pas installé : `DictationTranscriber`, sinon bouton micro masqué — à vérifier sur l'iPhone). Texte → `AIKit/SpokenNumbers.swift` (`SpokenNumbers.millimeters(from:)`, règles R-23, sans IA, testé sur Linux) et `AIKit/RoomInventory.swift` (`RoomInventory.parse(_:)` : nom de salle = premier groupe nominal avant une virgule ; compte « une, deux, trois… dix » ou chiffres devant « fenêtre(s) », « porte(s) », « cheminée(s) », « niche(s) », « radiateur(s) », « insert(s) », « poêle(s) », « escalier(s) » ; mots inconnus ignorés). Rien ne part de l'iPhone.

### T-08 Calcul des surfaces
F-96, F-108, F-31, F-33. `GeometryKit/Surfaces.swift`, `SurfaceReport.make(building:project:)`. Règles R-02, R-03, R-04. Pur, sans état. Union de polygones exacte (au choix du développeur). Ne lit que `Building` ; un projet (`PermitProject`) ajoute ses salles et lucarnes (surface créée des lucarnes : T-15).

### T-09 Marge et « Près d'un seuil »
F-100. `GeometryKit/Surfaces.swift`, `ThresholdCheck.make(report:thresholds:)` → `overlaps`, `proposed: [DimensionRef]`. R-12.

### T-21 Migration des maisons existantes
F-29. `GeometryKit/BuildingMigration.swift` (`BuildingV1` = l'ancien format, décodé ; `func migrate(_:) -> Building`). Déclenchée à l'ouverture d'un `Project` `.house` sans `houseID` : décodage de `buildingData`, migration (socle 2.18), écriture de `maison.json`, `Project.houseID` rempli. `buildingData` n'est pas effacé. Échec de décodage : E-01 en erreur (« Je n'arrive pas à ouvrir cette maison. »), rien n'est écrit. Journal : « Maison : migrée v1 → v2, {n} salles ».

### T-22 Fichiers protégés, corbeille, Face ID
F-88, F-99. `App/Model/HouseStore.swift`. Écritures atomiques avec `.completeFileProtection` ; dossier `EnCours` en `.completeUntilFirstUserAuthentication` ; carte du monde `isExcludedFromBackup = true`. Purge de la corbeille (> 30 jours) à chaque ouverture de E-01. Face ID : `LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Exporte les plans de ta maison")` ; échec ou annulation : retour à l'écran, rien n'est écrit.

### T-23 Maquette par épaisseur de mur
F-32. `Building.model(level:scale:)` et `roof(scale:)` (changés) : chaque mur extrudé à sa propre épaisseur (côté R-07), minimum 1,2 mm imprimé (`minPrintedWall`, existant) ; niveaux posés sur des pions de centrage (2 pions de 3 mm de diamètre, jeu 0,2 mm, choix du développeur pour leur place) ; toit à deux pans si `Roof` existe (pente, égout, faîtage), sinon toit plat (existant).

---

## 11. Tests (lot 1)

### 11.1 Tests GeometryKit et AIKit (automatiques)
| Test | F-xxx | Critère | Départ | Geste | Résultat exact | T/E |
|---|---|---|---|---|---|---|
| TG-01 | F-29, F-85 | un L reste un L | polygone de sol en L (6 sommets, 6 × 4 m moins 2 × 2 m) | `Room.fromSurveyedRoom` | 6 sommets ; aire 20 000 000 mm² ; `outlineSource == .floorPolygon` | T-02 |
| TG-02 | F-85 | 3 salles voisines | 3 salles 4 × 3 m posées avec cloisons de 100 mm | `updateWalls()` | 2 paires de partenaires ; écart 0 ; recouvrement 0 | T-05 |
| TG-03 | F-89 | emprise 23,76 | salle 4 000 × 5 000, 4 murs 200 `.measured` | `SurfaceReport.make` | `footprint == 23_760_000` ; `totalFloorArea == 20_000_000` | T-08 |
| TG-04 | F-89 | emprise 32,40 | TG-03, murs de 5 000 à 1 000 | idem | `footprint == 32_400_000` ; SP 20 000 000 | T-08 |
| TG-05 | F-89 | porte filmée → épaisseur grise | deux salles, cloison relevée à 480 mm | `updateWalls()` | épaisseur 480 `.computed`, classe `.thick` | T-05 |
| TG-06 | F-89 | recouvrement | deux salles qui se recouvrent de 20 mm | idem | faces écartées de 60 mm chacune ; épaisseur 100 `.computed` | T-05 |
| TG-07 | F-89 | embrasure minimum | mur 200 `.estimated`, fenêtre `reveal` 820 `.measured` | idem | épaisseur 820 `.computed` | T-05 |
| TG-08 | F-89 | déduite | façade 9 800 `.measured`, 2 salles 4 000 et 3 600 `.measured`, cloison 100 `.measured` | idem | murs de bout 1 050 `.deduced` chacun | T-05 |
| TG-09 | F-31, F-30 | cote qui redessine | salle 4 100 × 3 000 | `applyMeasured(4250, longueur)` | mur à 4 250 ; aire 12 750 000 ; mur opposé inchangé | T-06 |
| TG-10 | F-30 | contradiction | TG-09 + largeur du mur suivant tenue de façon à créer 120 mm d'écart | `applyMeasured` | `.conflict(4250, …)` ; contour inchangé | T-06 |
| TG-11 | F-31 | PDF au 1/100 | mur de 4 250 | `PDFWriter` au 1/100 | trait de 120,47 pt (à 0,05 pt près) ; texte « 1/100 » dans le flux | T-18 (lot 2) |
| TG-12 | F-31 | mur d'1 m dix fois une cloison | plan avec un mur 1 000 et une cloison 100 | `PDFWriter` 1/100 | largeurs de trait 28,35 pt et 2,835 pt | T-18 |
| TG-13 | F-108 | rampant | salle 4 000 × 5 000, rampant 500 → 2 500 sur 4 000 | `SurfaceReport.make` | SP 7 000 000 ; `Removal(.lowHeight, 13_000_000)` | T-08 |
| TG-14 | F-108, F-96 | limite 1,80 | salle 3 × 3 m hauteur 1 800 ; une autre à 1 801 | idem | 0 et 9 000 000 | T-08 |
| TG-15 | F-33, F-96 | garage | projet garage 5 000 × 5 000, murs 200 | idem | SP créée 0 ; emprise créée 29 160 000 (5,4 × 5,4) | T-08 |
| TG-16 | F-96 | trémie | escalier 1 000 × 3 000 au rdc, salle au 1er au-dessus | idem | `Removal(.stairwell, 3_000_000)` | T-08 |
| TG-17 | F-100 | marge et murs | exemple R-12 (148,0 m², Séjour, Chambre gris) | `ThresholdCheck.make` | marge 3 000 000 ; `overlaps == true` ; proposés : Séjour largeur, Séjour longueur, Chambre largeur | T-09 |
| TG-18 | F-100 | après mesure | TG-17, ces 3 cotes `.measured` | idem | marge 600 000 (≤ 1 m²) ; `overlaps == false` | T-09 |
| TG-19 | F-100 | limite | SP 147,0 et 146,9 m², marge 3,0 | idem | `true` puis `false` | T-09 |
| TG-20 | F-86 | calage escalier | deux rectangles d'escalier décalés de (120, 40) mm et tournés de 2° | `Level.align(.stairs)` | `alignmentGap` ≤ 1 mm après calage ; offset (−120, −40) à 1 mm près | T-04 |
| TG-21 | F-85 | raccrocher par une porte | salle B tournée de 90°, porte commune connue | R-10 | centres des portes à moins de 1 mm ; murs antiparallèles à 0,1° | T-04 |
| TG-22 | F-30 | dictée | « deux mètres quarante-cinq », « 98 centimètres », « deux virgule cinq », « quatre-vingt-dix-huit » (épaisseur) | `SpokenNumbers.millimeters` | 2 450 ; 980 ; 2 500 ; 980 | T-07 |
| TG-23 | F-90 | inventaire | « Salon, deux fenêtres, une cheminée, une niche » | `RoomInventory.parse` | nom « Salon » ; fenêtre 2, cheminée 1, niche 1 | T-07 |
| TG-24 | F-91 | cheminée : un seul mur | 3 segments de mur autour d'une boîte `fireplace` | `fromSurveyedRoom` | un seul côté, longueur d'angle à angle | T-02 |
| TG-25 | F-91 | niche plus profonde | niche 300 dans cloison 100 | validation | erreur `.nicheDeeperThanWall(300, 100)` | E-13 |
| TG-26 | F-88 | suppression et annulation | maison avec Salon, cote déduite citant le Salon | supprimer puis restaurer | cote `.computed` puis `.deduced` ; contour identique au départ | R-18 |
| TG-27 | F-29 | migration | `Building` v1 (2 salles, `wallThickness` 450, `measured["murs"]`, `measured["<id>.longueur"]`) | `migrate` | 8 murs à 450 `.measured` ; longueur `.measured` ; `outlineSource == .legacy` ; niveau Rez-de-chaussée | T-21 |
| TG-28 | F-32 | maquette 10 × 12 m | rectangle 10 000 × 12 000, murs 200, 1/100 | `model(level:scale:)` | boîte englobante 104 × 124 mm au plus ; 2 pions | T-23 |
| TG-29 | F-52 | maison neuve | `HouseProgram.parse("plain-pied, 3 chambres")` puis « 2 niveaux » | `layout()` | 3 salles « Chambre » ; 2 niveaux, un `.stairs` en bas | — |
| TG-30 | F-96 | 124 m² | recherche « 124 » | `PermitRules.explain("124")` | texte M-36 | E-16 |

### 11.2 Tests sur l'iPhone (manuels)
| Test | F-xxx | Critère | Départ | Geste | Résultat exact | E/T |
|---|---|---|---|---|---|---|
| TI-01 | F-29 | 3 salles à leur place | maison vide, rez-de-chaussée | relever 3 salles voisines avec « Salle suivante », puis « J'ai fini ce niveau » | les 3 salles nommées ; E-14 en mode essai : chaque porte commune « écart < 10 cm » | E-03, T-01 |
| TI-02 | F-85 | cloisons communes | TI-01 | E-08 mode essai | chaque cloison : écart < 10 cm, recouvrement 0 cm | E-08 |
| TI-03 | F-85 | salle en L | une salle en L | relever | E-09 affiche la surface du L (± 5 % de celle mesurée au mètre) | T-02 |
| TI-04 | F-86 | calage | rdc et 1er relevés séparément, escalier relevé en bas et en haut | E-14 « Par l'escalier » | « calé par l'escalier · écart {d} cm », d < 15 | E-14 |
| TI-05 | F-86 | onglets | 3 salles sur 2 niveaux | ouvrir E-08 | sélecteur à 2 niveaux | E-08 |
| TI-06 | F-86 | un niveau seul | TI-05 | E-07 › Niveaux › « 1er » | seul le 1er est visible, en un toucher | E-07 |
| TI-07 | F-87 | 3 cotes d'une fenêtre | maison relevée | toucher une fenêtre en 3D | carte avec largeur, hauteur, allège | E-07 |
| TI-08 | F-87 | Corriger | TI-07 | « Corriger » | E-08 s'ouvre, fenêtre choisie (contour orange) | E-08 |
| TI-09 | F-87 | cloison de 10 cm | plan avec cloison de 10 cm | toucher la cloison une fois sur E-08 | cloison choisie au premier toucher | E-08 |
| TI-10 | F-88 | supprimer et annuler | Salon avec cotes noires | E-09 « Supprimer » › « Supprimer » › « Annuler » dans les 10 s | Salon à sa place, cotes noires | E-09 |
| TI-11 | F-88 | garder l'ancien | Salon relevé | « Relever à nouveau » › « Garder l'ancien » | aucune cote changée | E-10 |
| TI-12 | F-89 | porte filmée | deux salles séparées par un mur | relever les deux par la porte | E-11 du mur : épaisseur grise « calculée » ; comparer au mètre (noter l'écart pour le pari « chaque porte mesure un mur ») | T-05 |
| TI-13 | F-90 | 2 annoncées, 1 relevée | salle à deux fenêtres dont une au fond d'une embrasure d'1 m | dire « deux fenêtres », relever, « Salle suivante » | E-04 s'ouvre ; la salle suivante ne commence qu'après la réponse | E-04 |
| TI-14 | F-90 | fenêtre ajoutée | TI-13 | E-08 « Ajouter une fenêtre » sur le mur | visible sur le plan et en 3D, « Ajoutée à la main » | E-12 |
| TI-15 | F-91 | niche 60 × 80 × 30 | salle avec mur épais | ajouter une niche 60 × 80 × 30 | creux visible en 3D et sur le plan | E-13 |
| TI-16 | F-91 | cheminée | salle avec corps de cheminée | relever, ou ajouter « Corps de cheminée » | un seul mur, coté d'angle à angle | T-02 |
| TI-17 | F-30 | cote dictée | E-15 | « Dicter » : « deux mètres quarante-cinq » | champ 2,45 ; après « Valider », cote noire | E-15 |
| TI-18 | F-30 | écart 12 cm | cote relevée 4,10 m | taper 4,22 | M-25 « Écart de 12 cm avec le relevé : vérifie la mesure. » | E-15 |
| TI-19 | F-31 | cote qui allonge | mur relevé 4,10 m | taper 4,25 | le mur s'allonge, affiche « 4,25 m » | E-15, T-06 |
| TI-20 | F-31 | PDF 1/100 | E-19 | aperçu du plan | « 1/100 » visible ; mur d'1 m dix fois plus épais qu'une cloison de 10 cm ; imprimé à 100 % : 4,25 m mesure 42,5 mm à la règle (essai du week-end) | E-19 |
| TI-21 | F-32 | maquette | maison de 10 × 12 m | E-20 au 1/100 | plaque d'environ 100 × 120 mm ; niveaux empilables | E-20 |
| TI-22 | F-96 | combles | salle sous rampant | E-16 | la bande de 1,80 m ou moins est affichée à part, retirée | E-16 |
| TI-23 | F-98 | quitter au milieu | 2 salles finies, 3e en cours | quitter l'app (balayer), rouvrir | les 2 salles sont là ; M-08 « Reprendre » ; M-07 | E-05 |
| TI-24 | F-98 | coupure après un ajout | E-08 | ajouter une fenêtre, attendre 12 s, forcer l'arrêt, rouvrir | la fenêtre est là | T-03 |
| TI-25 | F-100 | près du seuil | maison à environ 148 m² avec cotes grises | E-17 | M-24 et les murs ; après leur mesure, marge ≤ 1 m², message retiré | E-17 |
| TI-26 | F-102 | niche → Créer | niche 60 × 30 cm | « Fabriquer une pièce ici » | Créer ouvert, tablette 60 × 30 cm en gris ; export → M-56 | E-13 |
| TI-27 | F-108 | essai des surfaces | E-18 | salle 4 × 5 m, rampant 0,50 → 2,50 | « 7,00 m² sur 20,00 m² » | E-18 |
| TI-28 | F-52 | maison neuve | maison vide | « plain-pied, 3 chambres, garage, toit 2 pans » › Dessiner ; puis 2 niveaux | plan à 3 chambres modifiable ; 2 niveaux et un escalier | E-38 |
| TI-29 | F-29 | ancienne maison | maison relevée avec la version actuelle | installer la nouvelle version, ouvrir | salles présentes, « à revoir », M-13 en 3D | T-21 |
