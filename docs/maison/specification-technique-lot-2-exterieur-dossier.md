# Spécification technique, lot 2 : l'extérieur et le dossier de mairie

Lot du socle `specification-technique.md` (noms, données, règles R-xx, messages M-xx : voir le socle, jamais redits ici). Fonctionnalités : F-33, F-34, F-52, F-53, F-93, F-94, F-95, F-99, F-101, F-103, F-104, F-105, F-106, F-107, F-109, F-110, F-111 ; et, pour F-29, le multi-bâtiments (R-25). Les tests de F-52 sont TG-29 et TI-28 (lot 1) ; ceux de F-101 côté plan sont ici.
Deux maisons pour le client (29/12, 12 h 10) : la porte à Saint-Pol-de-Léon, les lucarnes à Janzé, chacune son `Building` (R-25), toutes deux en secteur protégé.
Ordre conseillé (spécification partie 14) : 1. porte : E-22, E-23, E-24, E-25 à E-28, E-32 à E-35, E-41, E-36, E-37 ; 2. lucarnes : E-29 à E-31 ; 3. porche ou garage : E-38.
Aucun écran ne propose de faire le tour de la maison dehors (F-101).

---

## 8. Fiches d'écran (lot 2)

### E-22 Un projet pour la mairie
F-106, F-33. Fichier nouveau `PermitProjectsView.swift`.
1. Titre « Un projet pour la mairie ».
2. Projets existants (`PermitProject`), une ligne chacun : nom, type probable (R-11), « vérifié le {date} » ou « à vérifier » ; toucher → reprend où il en était (E-28, E-30 ou E-38 selon le type) ; glisser : « Supprimer » (alerte « Supprimer le projet {nom} ? Les photos d'avant sont gardées. »).
3. Quatre grands boutons (56 pt) : « Changer une porte ou une fenêtre », « Lucarnes sur le toit », « Porche ou garage », « Agrandir ».
4. Si le terrain n'est pas renseigné (`parcel == nil`), le choix d'un projet ouvre d'abord E-23, puis E-24, puis l'écran du projet ; si la façade sur rue n'existe pas et que le projet est porte ou lucarnes : E-25 avant.
5. Pied : M-39.

### E-23 Terrain et secteur protégé
F-53, F-106. `TerrainSection` (existant) devient cet écran ; fichier `TerrainView.swift`.
1. « Adresse du terrain » (champ, `.fullStreetAddress`, 5 caractères au moins) et « Chercher » (T-11 et recherche de parcelle existante ; `ProgressView` pendant) ; résultat : « Trouvé : {adresse}. » ; M-27, M-28.
2. Parcelle : « Parcelle {section} {numéro} », « {surface} m² au cadastre », limites en m (existant) ; ligne « Le cadastre n'est pas une limite garantie. ».
3. « Zone urbaine du PLU ? » : « Oui », « Non », « Je ne sais pas » (`urbanZone`).
4. « Près d'un monument ou en secteur protégé ? » : « Oui », « Non », « Je ne sais pas » (`protectedArea`). Avec « Je ne sais pas » : bouton « Cherche pour moi » (T-11) ; résultat M-30 (et bouton « C'est oui » qui passe la réponse à « Oui ») ou « Rien trouvé dans les servitudes publiques. À vérifier en mairie. » ou M-29. La réponse reste celle de l'utilisateur ; la recherche ne la change jamais seule.
5. Sans réseau ni parcelle : « Importer une capture du cadastre » (photo) puis tracer les limites au doigt et saisir 2 cotes (m) pour l'échelle (F-53 : « sans réseau, une capture se cale avec 2 cotes »).
6. `PrimaryButton` « Poser la maison sur la parcelle » (→ E-24).

### E-24 Maison sur la parcelle
F-110, F-93. Fichier nouveau `SitePlacementView.swift`.
1. Plan : parcelle (pointillé noir), contour de la maison au niveau le plus large (emprise, R-03) en gris ; nord en haut ; flèches des photos (lot 2, E-35) déplaçables.
2. Gestes : glisser la maison, la tourner à deux doigts ; un côté marqué mitoyen se colle à la limite la plus proche s'il en est à moins de 50 cm (aimant) et reste collé.
3. « Nord » : bouton « Boussole » (existant : iPhone à plat, haut du téléphone vers le haut du plan) ; valeur « Nord : {n}° ».
4. « Cotes aux limites » : 2 lignes, chacune « Touche un mur, puis une limite » puis champ en m (micro) ; mesurée : noire ; affichée sur le plan avec ses flèches.
5. `PrimaryButton` « C'est placé ».
Sans parcelle : écran désactivé, « Cherche d'abord l'adresse du terrain. ».

### E-25 Photo de la façade
F-94, F-93. Fichier nouveau `FacadeCameraView.swift` (AVFoundation).
1. Consigne en haut : « Mets-toi en face, sur le trottoir d'en face. Toute la façade doit tenir dans le cadre. »
2. Image de la caméra, avec une grille de 3 × 3 et un niveau à bulle horizontal (trait vert quand l'iPhone est droit à 2° près).
3. Sélecteur « 1× » / « 0,5× » (ultra grand angle, « si la rue est étroite »).
4. Déclencheur rond 72 pt.
Après la prise : la photo, la position et le cap (si autorisés) sont enregistrés (`DossierPhoto` `.facade`, jamais modifiée) ; T-17 mesure netteté et exposition (M-32 à M-34 : « Reprendre » ou « Garder quand même »).
Côté mitoyen : jamais proposé (M-55 si on le demande depuis E-27).

### E-26 Redresser la façade
F-94. Fichier nouveau `FacadeRectifyView.swift`. `StepHeader` « Étape {n} sur 3 ».
Étape 1 « Ajuste les 4 coins de la façade » : la photo avec 4 poignées (44 pt) proposées par T-12 ; loupe ×3 au-dessus du doigt pendant le glissement ; « Suivant ».
Étape 2 « Largeur de la porte » : la façade à plat ; « Touche le bord gauche puis le bord droit de la porte. » ; champ « Largeur mesurée au mètre (cm) » (30 à 600, micro) ; « Suivant ».
Étape 3 « Hauteur du sol au linteau » : « Touche le sol puis le dessus de la porte. » ; champ (cm, 100 à 600) ; `PrimaryButton` « Terminer » (T-12).
Retour possible à chaque étape (« Précédent »). Coins croisés (quadrilatère non convexe) : « Les coins se croisent : remets-les dans l'ordre. » et « Suivant » désactivé.

### E-27 Façade à plat
F-94, F-101. Fichier nouveau `FacadeView.swift`.
1. Façade redressée à l'échelle, cotes en `CoteLabel` (gris « lue sur la photo », noir si mesurée).
2. Barre d'outils : « Porte », « Fenêtre », « Égout », « Limite mitoyenne » : chaque outil se pose en traçant un rectangle (porte, fenêtre) ou une ligne horizontale (égout) ou verticale (limite) ; la cote de l'élément s'affiche aussitôt (`.photo`).
3. Toucher un élément : feuille avec ses cotes ; « Mesurer » pour chacune (noire) ; « Relier à une ouverture du plan » (liste des ouvertures des murs de façade) ; « Supprimer ».
4. « Longueur de la façade » et « Hauteur à l'égout » : `CoteLabel` + « Mesurer ».
5. Boutons : « Changer la porte » (→ E-28), « Le toit » (→ E-29), « Reprendre la photo » (→ E-25 ; les éléments pointés sont gardés en mm si les nouveaux coins et cotes sont donnés).
6. Mur mitoyen : une limite mitoyenne posée propose « Marquer le mur {i} comme mitoyen ? » (« Oui » met `.party` sur le mur du plan le plus proche, M-55).

### E-28 Changer la porte
F-103. Fichier nouveau `DoorChangeView.swift`. `StepHeader` « Étape {n} sur 4 » (texte 17 pt `Theme.scanned` et 4 traits, ceux faits en `Theme.accent`), puis le titre de l'étape en 22 pt gras. Barre : titre « Changer la porte » ; à gauche, étape 1 : retour (chevron, vers l'écran d'avant), étapes 2 à 4 : « Précédent » (chevron seul si le texte ne tient pas, socle partie 5). En bas, `PrimaryButton` fixe : « Suivant » aux étapes 1 à 3, « Voir avant / après » à l'étape 4. Chaque « Suivant » enregistre l'étape (`PermitProject.step`, socle 2.13). Maquette de l'étape 4 : `maquettes/E-28-changer-la-porte.png`.
Étape 1 « Choisis la baie » : la façade à plat, toucher une porte ou fenêtre pointée (contour orange) ; « Suivant » désactivé tant qu'aucune n'est choisie ; façade sans porte ni fenêtre pointée : M-68. Le mot « porte » des étapes suivantes devient « fenêtre » si la baie choisie est une fenêtre.
Étape 2 « La photo du magasin » : bouton « Importer la photo » (`PhotosPicker`, sans autorisation) ou « Prendre une photo » ; puis « Touche les 4 coins de la porte » (4 poignées de 44 pt, proposées comme en T-12 — `VNDetectRectanglesRequest`, sinon à 10 % des bords —, loupe ×3) ; bouton « Marquer la vitre » : tracer un polygone au doigt (points touchés, « Annuler le point » retire le dernier, « Fermer » finit la vitre, actif dès 3 points) ; plusieurs vitres possibles (6 au plus) ; toucher une vitre marquée propose « Effacer la vitre ». La photo est gardée en `DossierPhoto` `.product`. « Prendre une photo » ouvre le viseur de E-35 sans case, consigne « Photographie la porte bien de face, entière. ».
Étape 3 « Les cotes de ta porte » : « Largeur (cm) », « Hauteur (cm) » (30 à 600, vides au départ, texte grisé = cotes de la baie ; hors bornes : « Entre 30 et 600 cm. ») ; « Matière avant » et « Matière après » (Bois, Aluminium, PVC, Acier, Autre ; aucune choisie au départ) ; « Couleur avant », « Couleur après » (texte, 1 à 30 caractères) ; « La forme change ? » (Oui / Non, défaut Non). « Suivant » désactivé tant que largeur, hauteur, les deux matières et les deux couleurs ne sont pas remplies. Si R-19 : M-45 (carte sous les champs, n'empêche pas « Suivant »). Le contrôle de la photo penchée (États) se fait ici, dès que largeur et hauteur sont saisies.
Étape 4 « Le résultat » : la façade à plat (redressée, carte en verre pleine largeur) avec la porte posée (T-13), contour orange autour de la baie, cotes de la porte en `CoteLabel` ; carte « À l'identique : non ({différences}) » ou « À l'identique : oui » (socle R-26 ; « À l'identique : non » en gras) ; si `protectedArea != .no`, lien `Theme.accent` 17 pt « Des portes comme la tienne dans ta rue ? » (→ E-41) ; `PrimaryButton` « Voir avant / après » (→ E-32).
États : photo du magasin sans 4 coins : « Suivant » désactivé ; rapport largeur/hauteur de la porte sur la photo (moyenne des côtés opposés, en pixels) qui s'écarte de plus de 25 % du rapport des cotes saisies : ligne « La photo est très penchée : prends-la plus de face. » (n'empêche pas « Suivant ») ; pose en cours : M-77 ; pose en erreur : M-69. Quitter l'écran à toute étape : rien n'est perdu (2.13), E-22 rouvre à la dernière étape.

### E-29 Le toit
F-109. Fichier nouveau `RoofView.swift`.
1. « Pente » : grand chiffre « {p}° » ; bouton « Mesurer avec l'iPhone » : consigne « Monte dans les combles et pose l'iPhone à plat sur un chevron, écran vers toi. Ne bouge plus. » ; lecture en direct ; quand stable 2 s (variation < 0,2°) : bip et « Garder {p}° » (noir, `.phone`) ; ou « Taper la pente » (degrés, 5 à 75 ; noir, `.typed`). M-44 si hors 15–60°.
2. « Hauteur à l'égout » (reprise de E-27) et « Hauteur au faîtage » (R-15, « déduite » ou « calculée »).
3. « Bas du rampant » : hauteur au pied du rampant dans les combles (m, mesurée) — utilisée par R-15 et F-108.
4. « Fenêtres de toit » : liste ; « Ajouter une fenêtre de toit » : « Du mur mitoyen à son axe (m) », « Le long du rampant jusqu'à son appui (m) » avec « depuis le pied du rampant » / « depuis l'égout », « Largeur », « Hauteur » (cm). Plan de toit en dessous, fenêtres dessinées.
5. Rien n'est coté d'après la photo de rue pour une fenêtre de toit (pas d'outil « fenêtre de toit » sur E-27).
6. `PrimaryButton` « Lucarnes » (→ E-30).

### E-30 Lucarnes
F-104, F-107. Fichier nouveau `DormersView.swift`. Barre : retour « Le toit » (chevron), titre « Lucarnes ». Maquette : `maquettes/E-30-lucarnes.png`. Sans pente ou sans hauteur à l'égout : M-71 seul.
1. Plan de toit (carte en verre, 358 × 132 pt) : le pan vu de dessus (faîtage en haut, égout en bas), fenêtres de toit à leur place ; sur chacune une case à cocher de 28 pt (zone de toucher 44 pt), et dessous le mot « à remplacer » (17 pt). Cocher crée la lucarne (R-31) ; décocher la retire (M-76).
2. Une lucarne par fenêtre cochée, plus celles de « Ajouter une lucarne » (`GlassButton` sous le plan de toit ; 6 au plus : M-72) ; sélecteur segmenté « Façade » / « Toit » / « Coupe » (défaut « Façade ») et la vue choisie (carte en verre, 358 × 192 pt) mise à jour à chaque cote : façade à plat avec les baies du dessous et leurs axes en pointillé `Theme.deduced`, lucarne choisie entourée de `Theme.selection`, ses cotes « {l} × {h} m » à côté ; coupe passant par l'axe de la lucarne choisie (rampant, plancher des combles, lucarne, ligne des 1,80 m en pointillé `Theme.warning`) ; toit : le plan de toit avec les lucarnes à leur place. La première lucarne est choisie à l'ouverture ; toucher une lucarne dans une vue la choisit et ouvre sa feuille.
3. Feuille de la lucarne choisie (`.medium`), titre « Lucarne {n} » (2.11) : « Largeur » (40 à 200 cm), « Hauteur » (40 à 250 cm), « Hauteur d'appui depuis le sol » (cm, 2.11), « Petit toit » (Deux pans / Croupe), « Pente du petit toit » (20 à 60°), « Avance sur le mur » (−50 à 50 cm), « Baie du dessous » (liste des baies de la façade, nommées « {Porte | Fenêtre} {n} » de gauche à droite, plus « Aucune »), `GlassButton` « Recentrer sur la baie du dessous » (désactivé sans baie), « Supprimer la lucarne » (destructif, `UndoBanner`). Hors bornes : « Entre {min} et {max} cm. » (ou « ° ») ; la cote n'est pas prise. Chaque cote s'applique à la touche « Valider » ou en quittant le champ.
4. Résultats (carte en verre) : « Surface de plancher créée : {s} m² » (somme des lucarnes, T-15, T-08) ; « Emprise au sol créée : {e} m² » (0,0 ou M-53) ; puis les contrôles du PLU (socle R-27 ; `RuleResultRow`) ; puis vues sur le voisin : une M-47 par ouverture sous le repère, sinon M-74 ; M-48 ; sans limite connue : M-73.
5. `PrimaryButton` fixe « Voir avant / après » (→ E-32).
Chaque cote changée redessine les trois vues et les résultats en moins de 1 s. Tout est enregistré à chaque changement (T-22) : quitter l'écran ne perd rien.

### E-31 Règles du PLU
F-105. Fichier nouveau `PLURulesView.swift`.
1. Liste des règles saisies : « {commune} · zone {zone} · article {article} · saisie le {date} ».
2. « Ajouter une règle » : « Commune », « Zone », « Article » ; texte par « Taper », « Coller » ou « Photographier l'article » (T-16, lecture du texte sur l'iPhone ; le texte lu s'affiche, modifiable ; la photo est gardée).
3. « Ce que je contrôle » : interrupteurs « Alignée sur la baie du dessous » (+ tolérance en cm, défaut 5), « Plus haute que large », « Largeur maximale » (cm), « Espacement minimal » (cm), « Nombre maximal », « Pas plus de la moitié de la toiture ».
4. Le texte de l'article et sa date restent affichés en haut de la fiche de la règle.
5. Ligne fixe : « Je ne contrôle que ce que tu as choisi. Je ne devine jamais le sens d'une règle. »

### E-32 Avant / après
F-95. Fichier nouveau `BeforeAfterView.swift`.
Barre : retour (chevron) ; titre « Avant / après ». Maquette : `maquettes/E-32-avant-apres.png`.
1. Sélecteur « Façade à plat » / « Photo » (insertion dans la photo d'origine) ; défaut « Photo ».
2. L'image, pleine largeur (358 pt), hauteur selon la photo (au plus 60 % de l'écran), coins `Theme.cornerRadius` ; à l'ouverture : « Après » entier. Un glissement horizontal déplace un rideau vertical blanc de 3 pt avec une poignée ronde en verre de 44 pt : à gauche du rideau l'« Avant », à droite l'« Après » ; au relâchement, l'état le plus proche (plus de la moitié visible) prend toute l'image. Étiquette en verre « Avant » ou « Après » (état le plus proche) en haut à gauche ; sur « Après », M-49 inscrit dans l'image (13.1). Sous l'image : M-70. Pendant le rendu : M-77.
3. Les bords de la façade sont au même pixel dans les deux états (même photo, même cadrage).
4. `PrimaryButton` « Quelle formalité ? » (→ E-33).
« Avant » est la photo d'origine, jamais modifiée. « Après » = façade avec projet (T-13, T-15) remise dans la photo par l'homographie inverse ; seuls ajouts : le projet aux cotes et des aplats unis (vitre #9AA3AB, tuiles #6B4F3A sur une fenêtre de toit retirée, ardoise #3E4247 si `Roof` dit ardoise — choix des teintes).

### E-33 Quelle formalité ?
F-106, F-96, F-100. `DossierView` (existant) devient cet écran ; fichier `FormalityView.swift`.
Barre : retour (chevron), titre « Quelle formalité ? ». Maquette : `maquettes/E-33-quelle-formalite.png`.
1. « Qu'est-ce que tu changes ? » : rappel du projet « {nom du projet} · {ville} » (gras) ; « Visible de la rue ? » (Oui / Non / Je ne sais pas, socle partie 5 ; défaut « Je ne sais pas », qui compte comme Oui).
2. Pour porte ou fenêtre : « À l'identique ? » (calculé, R-19 et R-26, modifiable).
3. Résultat (R-11) en 22 pt gras : « Déclaration préalable probable », « Permis de construire probable », « Pas de dossier probable » ou « À confirmer après mesure » ; dessous la raison (socle R-28) et la source (« service-public F36762, vérifiée le 27/01/2023, lue le 29/12/2026 ») ; « Formulaire : cerfa 16702*03 ». M-37, M-52, M-35 selon le cas. Pour un projet avec surface : surface comparée et lien « Près d'un seuil » (→ E-17) si chevauchement.
4. « Pièces à fournir » : liste T-10, une ligne par pièce « {code} {nom} » (ex. « DPC1 plan de situation »), avec à droite son état (socle R-29) : « Prête », « À relire », « Photo à prendre » (→ E-34), « À faire » (→ l'écran qui la complète). Ligne « Une déclaration par projet ; une seule pour les deux est à demander en mairie. ».
5. Si `protectedArea == .yes` : « Secteur protégé : avis de l'architecte des Bâtiments de France, instruction de 2 mois (à vérifier). » ; puis M-59 ; pour une porte ou une fenêtre, ligne « Les portes de la rue : {n} retenue(s) » (→ E-41 ; « aucune pour l'instant » si 0).
6. `PrimaryButton` « Documents du dossier » (→ E-36).
7. Pied : M-39.

### E-34 Photos du dossier
F-93. Fichier nouveau `DossierPhotosView.swift`.
1. Une case par photo demandée (T-10) : « DPC7 · Photo de près », « DPC8 · Photo de loin », « Façade sur rue » ; et, travaux finis, « Photo après » à côté de chaque photo avant.
2. Case vide : bouton « Prendre » (→ E-35). Case pleine : vignette, date, état (« Nette », ou M-32/M-33/M-34 en rouge), « Flèche sur le plan : placée » ou « à placer » ; menu « Reprendre », « Flouter », « Retirer de la case ».
3. « Flouter » : la photo avec les visages proposés (rectangles) et les plaques lues comme du texte (T-17) ; toucher pour garder ou retirer ; dessiner un rectangle au doigt pour ajouter ; jamais de proposition sur un bâtiment. Le floutage ne touche que la copie exportée.
4. Mini-plan de la parcelle avec les flèches (point et direction), déplaçables au doigt (→ E-24).

### E-35 Viseur du dossier
F-93, F-99. Fichier nouveau `DossierCameraView.swift` (même base que E-25).
1. En haut : nom de la case (« Photo de loin ») et consigne : près : « Montre la porte et ses abords, à 3 à 5 m. » ; loin : « Montre la maison dans sa rue, depuis le trottoir, à 15 m ou plus. » ; après : « Remets-toi au même endroit : cale l'ancienne photo. » ; porte de la rue : M-58.
2. Image de la caméra ; pour « après », l'ancienne photo à 40 % de transparence par-dessus.
3. Déclencheur 72 pt.
4. Après la prise : verdict T-17 ; une photo floue, à contre-jour ou trop sombre est écartée avec sa raison (M-32 à M-34) et « Reprendre » ; « Garder quand même » reste possible. Bonne : rangée dans sa case, flèche posée sur le plan (T-17).
Position refusée : M-42, la flèche est « à placer ».

### E-36 Documents du dossier
F-34, F-99. Fichier nouveau `DossierDocumentsView.swift`.
1. Liste des pièces du projet (T-10) avec aperçu (toucher → aperçu plein écran du PDF ou de la photo).
2. « Relecture de forme » : liste des manques, chacun avec un bouton qui y mène : M-43 (→ E-24), « Échelle manquante sur {pièce} » (ne peut pas arriver avec T-18, gardé pour un document importé), M-54 (→ E-24), « Point de vue de la photo de près non placé » (→ E-24), « Pièce {code} : {état} ».
3. Case « J'ai vérifié ce plan (moi ou un professionnel) » ; décochée à chaque changement du projet.
4. Clause « Forge aide à dessiner : toi ou un professionnel relisez et validez avant tout dépôt. » à accepter une fois par export (case « J'ai compris »).
5. `PrimaryButton` « Exporter les documents du dossier » : désactivé sans les deux cases (ligne M-38) ou si M-37 ; sinon M-63 si une porte de la rue garde un visage ou une plaque proposé non flouté (T-24), puis Face ID (T-22) puis T-18 puis feuille de partage / « Enregistrer dans Fichiers ».
6. `GlassButton` « Exporter la maison complète » : Face ID, puis T-18 en mode complet.
Les manques n'empêchent pas l'export (ils sont signalés) ; seuls la case et M-37 l'empêchent.

### E-37 Où sont mes données
F-99. Fichier nouveau `HouseDataInfoView.swift`. Texte seul, 17 pt :
« Tes plans, ton relevé en 3D et tes photos restent dans Forge, sur cet iPhone. Ils sont illisibles quand l'iPhone est verrouillé, sauf le brouillon du relevé en cours.
Ils sont dans la sauvegarde de ton iPhone (iCloud ou ordinateur), parce qu'on ne refait pas ce travail. Choisis une sauvegarde chiffrée.
Les cartes de repérage du relevé et les photos brutes des scans ne sont pas sauvegardées et ne sortent jamais de l'iPhone.
Quand tu exportes, la position est retirée des photos et seuls les documents demandés sortent. L'export demande Face ID.
L'adresse du terrain part seulement vers les services publics de l'IGN (cadastre et urbanisme). »
Puis : « Place utilisée par cette maison : {Mo} Mo ».

### E-38 Porche, garage ou extension
F-33, F-52. `ImagineSection` (existant) devient aussi un écran à part pour les projets ; fichier `ExtensionProjectView.swift`.
1. Choix : « Garage », « Porche », « Agrandissement habitable », ou description (« chambre de 12 m² côté jardin », lue par `HouseProgram`/`addExtension`, existants).
2. Le moteur dessine contre l'existant (`addExtension`, existant, rendu en v2 : salle `isProject`, usage `.garage` pour un garage, `.other` pour un porche avec ses murs `.unreachable` à 0 d'épaisseur sur les côtés ouverts — choix du développeur pour la représentation, l'emprise suit R-03).
3. Plan « Existant » / « Projet » côte à côte (deux colonnes de 195 pt).
4. « Surface de plancher créée : {a} m² · Emprise au sol créée : {b} m² » (R-04) ; « Taper la surface créée à la main » (champs m², pour F-96 en attendant le dessin).
5. `PrimaryButton` « Quelle formalité ? » (→ E-33) ; « Voir avant / après » (→ E-32) si une façade existe.
Maison neuve (F-52) : inchangé (existant), le résultat est un `Building` v2 (TG-29).

### E-41 Les portes de la rue
F-111, F-93, F-106. Fichier nouveau `StreetPrecedentsView.swift` (+ feuille `PrecedentEditorSheet.swift`). Données : `PermitProject.precedents` (2.19). Règles R-24. Mise en page à 390 pt de large : marges 16 pt, contenu 358 pt, défilement vertical, `Theme.background`.
De haut en bas :
1. Barre de navigation : retour « Formalité » (ou « Porte » si l'on vient de E-28) ; titre « Les portes de la rue » (`.largeTitle`, sur deux lignes au plus).
2. Texte 17 pt : « Des portes comme la tienne dans ta rue ? Photographie-les : elles peuvent appuyer ta demande. »
3. Carte M-57, `Theme.warning`, pleine largeur, toujours visible, non refermable.
4. Liste des portes (une carte de 358 × 112 pt, `Theme.cornerRadius`, verre) dans l'ordre de R-24 : à gauche vignette 96 × 96 pt (copie floutée si des zones sont choisies) ; à droite, 17 pt, ligne 1 « {Lieu} · n° {numéro} » ou « {Lieu} · sans numéro » ; ligne 2 « Autorisée en mairie : {Oui | Non | Je ne sais pas} » et, si connue, « · {année} » ; ligne 3 pastille `RuleResultRow` « Retenue pour la notice » (`Theme.success`) ou M-61 (`Theme.danger`) ; ligne 4 « Flèche sur le plan : placée » ou « à placer » (`Theme.warning`). Toucher → feuille 6. Glisser à gauche → « Supprimer » (alerte « Supprimer cette porte de la rue ? La photo est effacée. », « Supprimer » destructif, « Annuler » ; `UndoBanner` 10 s).
5. `GlassButton` pleine largeur, 44 pt : « Ajouter une porte de la rue » → E-35, case « Porte de la rue » (consigne M-58) ; au retour, photo gardée : la feuille 6 s'ouvre. Bouton désactivé à 12 portes, ligne « 12 portes au plus. ».
6. Feuille « Porte de la rue » (`.large`) : photo 358 × 240 pt (toucher → plein écran) ; bandeau M-63 en ligne si un visage ou une plaque est proposé, bouton « Flouter » (→ floutage de E-34, zones proposées déjà cochées) ; « Où est-elle ? » : 4 boutons empilés de 44 pt « En face », « Au bout de la rue », « Chez la voisine », « Ailleurs dans la rue » ; « Numéro dans la rue (facultatif) » (champ, clavier `.numbersAndPunctuation`, 10 caractères, refus hors 2.19 : ligne « Un numéro, avec bis ou ter si besoin. ») ; « Autorisée en mairie ? » : « Oui », « Non », « Je ne sais pas » (44 pt chacun) ; si « Oui » : « Année (si tu la connais) » (sélecteur 1950 à l'année en cours, « — » par défaut) et interrupteur « Je connais le jour » (→ `DatePicker` jour) ; « Ce qui est pareil (facultatif) » (champ 80 caractères, exemple grisé « porte alu gris anthracite vitrée ») ; mini-plan de situation 358 × 200 pt, parcelle du projet en gris, flèche de la photo déplaçable au doigt (même geste que E-24 ; M-42 si position refusée) ; interrupteur « Retenir pour la notice » (désactivé et éteint si « Non ») ; `PrimaryButton` « Enregistrer ».
7. Titre 20 pt « Ce que dira la notice » ; carte `Theme.surface` : phrases de R-24 (17 pt) puis M-57 ; aucune retenue : M-62. Mise à jour à chaque changement.
8. Titre 20 pt « Planche « Insertion dans la rue » » ; aperçu 358 × 253 pt (A3 paysage réduit) rendu par T-24 ; toucher → aperçu plein écran du PDF. Sans image « après » (E-32) : ligne « Fais d'abord l'avant / après de ta porte. » (→ E-32).
9. Carte M-59, puis ligne M-60.
10. `PrimaryButton` « C'est fait » (→ E-33). Pied : M-39.
États : liste vide : texte 2, bouton 5, sections 7 et 8 masquées ; chargement de la planche : `ProgressView` + « Je prépare la planche… » ; texte agrandi (taille d'accessibilité) : la carte 4 passe la vignette au-dessus du texte, rien n'est tronqué.

---

## 9. Fiches de traitement (lot 2)

### T-10 Formalité et pièces
F-106, F-34, F-96. `GeometryKit/Permit.swift` (`PermitRules.advice(project:building:report:)` remplace `advice(newHouse:created:totalAfter:urbanZone:)` ; l'ancienne fonction reste pour la maison neuve). Règles R-11 et R-12. Pièces (bordereau du cerfa 16702*03, spécification partie 7) :
| Pièce | Porte ou fenêtre | Lucarnes | Porche, garage, agrandir |
|---|---|---|---|
| DPC1 plan de situation | oui | oui | oui |
| DPC2 plan de masse | non | oui | oui |
| DPC3 coupe | non | non exigée ; proposée en option (case décochée) pour montrer la pente | si le terrain change (question « Le terrain change de forme ? ») |
| DPC4 façades et toitures avant/après | façade de la baie | façade + plan de toiture | façades touchées |
| DPC5 aspect extérieur | oui (photo du produit, matière, couleur) | oui (détail de la lucarne) | non |
| DPC6 insertion, DPC7 photo de près, DPC8 photo de loin | si visible de la rue ou secteur protégé | idem | idem |
| DPC11 notice des matériaux | si secteur protégé | si secteur protégé | si secteur protégé |
| Planche « Insertion dans la rue » (jointe à DPC6) | si au moins une porte de la rue retenue (R-24) | idem | idem |
Permis : codes PCMI existants (`documents(for: .buildingPermit)`), sans les pièces propres à la déclaration. Ligne « 124 » : M-36.

### T-11 Recherche du secteur protégé
F-106, F-53. `App/Model/UrbanismeLookup.swift` + `GeometryKit` (construction de l'URL et lecture de la réponse, testées). Appel `GET {base}/assiette-sup-s?geom={"type":"Point","coordinates":[lon,lat]}&categorie=AC1` (nom des paramètres : à vérifier, socle partie 10), délai 10 s. Réponse : liste des entités ; nom affiché = champ libellé de la servitude (nom exact du champ : à vérifier). `found` si au moins une entité, `none` si zéro, `unavailable` si erreur ou délai. Résultat gardé dans `protectedLookup` avec sa date. Seule la position de l'adresse part. Journal : « Urbanisme : {n} servitudes AC1 » ou « Urbanisme : indisponible ({code}) ».

### T-12 Redressement de façade
F-94. Coins proposés : `VNDetectRectanglesRequest` (`maximumObservations = 1`, `minimumSize = 0.3`, `quadratureTolerance = 30`, `minimumConfidence = 0.5`) ; sans résultat : coins à 10 % des bords. Homographie : `GeometryKit/Facade.swift` (`Homography(from: [Vec2], to: [Vec2])`, pur, testé) ; image redressée : `CIPerspectiveCorrection` avec les 4 coins (ou une transformation équivalente, au choix du développeur), taille = moyenne des côtés opposés en pixels. Échelle : `sx = largeur mesurée / distance en pixels`, `sy = hauteur mesurée / distance en pixels` (deux échelles, la photo n'étant jamais parfaitement de face). Toute cote lue : `.photo`. Résultat dans `Facade`. Images en cache (`Caches/Maisons/<id>/`), régénérées depuis la photo d'origine.

### T-13 Pose de la porte
F-103, F-95. `App/Model/HouseImaging.swift`. La photo du magasin est déformée de ses 4 coins vers le rectangle de la baie dans l'image redressée (`CIPerspectiveTransform` ou homographie, au choix) : tout ce qui est hors des 4 coins disparaît ; les vitres marquées sont remplies de #9AA3AB opaque ; détourage automatique (`VNGenerateForegroundInstanceMaskRequest`) seulement en essai (pari « porte posée réaliste ») — choix. Puis reprojection dans la photo d'origine par l'homographie inverse de T-12. Aucune correction de couleur ni de lumière de la photo du magasin (choix). R-19 pour l'alerte. Pendant le calcul : M-77 ; échec (image illisible, coins dégénérés) : M-69, rien n'est enregistré. Image « après » en cache (`Caches/Maisons/<id>/`), refaite si la photo, les coins, les vitres ou la baie changent. Journal : « Porte : posée en {s} s » ou « Porte : pose en erreur : {erreur} ».

### T-14 Pente et fenêtres de toit
F-109. Pente : `CMMotionManager.deviceMotion` à 30 Hz ; angle = angle entre l'axe z de l'iPhone et la verticale (gravité), en degrés ; stable si l'écart max sur 2 s < 0,2° ; valeur = moyenne des 2 s. Fenêtres de toit et faîtage : R-15, `GeometryKit/Roof.swift`.

### T-15 Dessin des lucarnes
F-104. `GeometryKit/Roof.swift`, `Dormer.geometry(roof:facade:)` → façade (polylignes en mm), plan de toit, coupe, volume (`Mesh`). Proposition : socle 2.11 ; axe et baie du dessous : socle R-31 (`Dormer.proposed(from:roof:facade:)`, pur, testé). Profondeur dans le toit = (hauteur du faîtage du petit toit − hauteur d'égout) ÷ tan(pente du toit). Surface de plancher créée par une lucarne = largeur × min(x₀, profondeur), où x₀ = distance horizontale du nu intérieur du mur à la ligne des 1,80 m sous le rampant (R-02), si le dessous du linteau de la lucarne est au-dessus de 1,80 m du plancher des combles ; sinon 0. Exemple (TG) : largeur 1 000, bas du rampant 500, pente 45° → x₀ = 1 300 → 1,30 m². Emprise créée : 0 si `projection` ≤ 0, sinon largeur hors tout × `projection` et M-53. Calcul < 50 ms.

### T-16 Contrôle des règles du PLU et vues sur le voisin
F-105, F-107. `GeometryKit/PLU.swift` : R-13, R-14, R-16, R-17 ; textes et portée des lignes : R-27 (`PLUCheck.evaluate(dormers:selected:roof:facade:) -> [PLUCheckLine]`, chaque ligne : `kind`, `state` (`.pass`, `.fail`, `.cannotCheck`, `.notChecked`), `text`). Texte d'une photo : `VNRecognizeTextRequest` (`recognitionLevel = .accurate`, `recognitionLanguages = ["fr-FR"]`, `usesLanguageCorrection = true`), sur l'iPhone ; le texte est montré, jamais interprété : l'utilisateur choisit les contrôles.

### T-17 Photos
F-93, F-99. `App/Model/HouseImaging.swift`.
- Netteté : variance du laplacien sur l'image réduite à 1 024 px de large (calcul dans `GeometryKit/Sharpness.swift`, existant, ou équivalent). Exposition : part des pixels de luminance > 0,95 et < 0,05, et luminance moyenne. Seuils de départ (choix, réglés ensuite sur 10 photos d'essai du client) : floue si netteté < 60 % de la médiane des photos nettes d'essai (avant réglage : variance < 100) ; contre-jour si plus de 25 % de pixels > 0,95 dans le tiers haut et luminance moyenne du sujet (tiers central) < 0,3 ; trop sombre si luminance moyenne < 0,15.
- Flèche : point = position GPS projetée dans le repère de la parcelle (`Cadastre.project`, existant) ; direction = cap (`CLLocationManager` heading vrai si disponible, sinon magnétique) ; précision affichée « à {n} m près » si > 10 m.
- Visages : détection de visages Vision (à vérifier) ; plaques : `VNRecognizeTextRequest` et motif `AA-123-AA` ou `123 ABC 45` ; proposés, jamais imposés.
- Export : copie sans métadonnées de position (`CGImageDestination` avec retrait des propriétés GPS, à vérifier), floutage appliqué à la copie, JPEG qualité 0,9.

### T-18 Export des pièces du dossier
F-34, F-31, F-99. `GeometryKit/PDFWriter.swift` (PDF 1.4 vectoriel écrit à la main, polices standard Helvetica, photos JPEG incluses telles quelles) + `App/Model/DossierExporter.swift`.
| Pièce | Fichier | Format | Échelle | Contenu |
|---|---|---|---|---|
| DPC1 | « DPC1 plan de situation.pdf » | A4 | 1/2 500 (1/5 000 si le carré de parcelles ne tient pas) | parcelles voisines (WFS), parcelle du projet en gris, nord, barre d'échelle, flèches de DPC7 et DPC8 |
| DPC2 | « DPC2 plan de masse 1-200.pdf » | A4 ou A3 | 1/200 (1/500 si la parcelle ne tient pas sur A3) | parcelle, maison (emprise), projet en orange, cotes aux limites, hauteurs, nord, flèches des photos |
| DPC3 | « DPC3 coupe 1-100.pdf » | A4 ou A3 | 1/100 | coupe par la lucarne ou l'extension, ligne de 1,80 m |
| DPC4 | « DPC4 façade sur rue avant après 1-100.pdf », « DPC4 plan de toiture avant après 1-100.pdf » | A3 | 1/100 | avant et après côte à côte, cotes noires et grises |
| DPC5 | « DPC5 aspect extérieur.pdf » | A4 | sans échelle | photo du produit (sans fond), matière, couleur, cotes |
| DPC6 | « DPC6 insertion.jpg » | JPEG | — | image « après » avec M-49 |
| DPC7, DPC8 | « DPC7 photo de près.jpg », « DPC8 photo de loin.jpg » | JPEG d'origine, sans position | — | — |
| DPC11 | « DPC11 notice des matériaux.pdf » | A4 | — | tableau : élément, matière avant, matière après, couleur ; puis paragraphe « Précédents dans la rue » (T-24) |
| Planche | « DPC6 annexe insertion dans la rue.pdf » | A3 paysage | sans échelle | T-24 |
| Plans (E-19) | « {maison} {niveau} 1-100.pdf » | A4 ou A3 | 1/50, 1/100, 1/200 | plan coupé à 1 m |
Chaque PDF porte un cartouche (nom du projet, pièce, échelle, date R-22, « Document préparé avec Forge, à vérifier par le demandeur »). Dossier d'export : `tmp/Export-<date>/Dossier {projet} {date}/`, effacé à la fermeture du partage. « Maison complète » : tous les plans de niveau, façades, toit, et `niveau.usdz` de chaque niveau, sans carte du monde ni position. Chaque export ajoute une `DossierExport` (version) au projet. Échec d'écriture : « L'export n'a pas abouti : il manque de la place sur l'iPhone. » ou « L'export n'a pas abouti. Réessaie. » ; rien n'est partagé à moitié. Double appui : le bouton est désactivé pendant l'export. Journal : « Dossier : export {projet}, {n} fichiers, {Mo} Mo, {s} s ».

### T-24 Phrase de la notice et planche « Insertion dans la rue »
F-111. `GeometryKit/Precedents.swift` (pur, testé : sélection, ordre et phrases de R-24) + `App/Model/DossierExporter.swift` (planche).
- Entrée : `PermitProject.precedents`, leurs `DossierPhoto`, l'image « après » (E-32), le plan de situation (DPC1).
- Phrases : `PrecedentText.sentences(_:) -> [String]` selon R-24, puis M-57. Écrites dans DPC11 sous le titre « Précédents dans la rue » ; sans DPC11, à la fin de DPC5. Le numéro et l'adresse de la maison du demandeur n'y figurent jamais.
- Planche (PDF A3 paysage, `PDFWriter`) : à gauche, l'image « après » avec M-49 (moitié de la largeur) ; à droite, les photos des portes retenues, deux colonnes de trois au plus, chacune numérotée ①, ②… et légendée par sa phrase ; en bas à droite, le plan de situation réduit avec la flèche numérotée de chaque photo ; en bas, M-57 en 12 pt ; cartouche de T-18. Photos : copies JPEG sans position, floutage appliqué.
- Visages et plaques : à la prise (E-35), détection de T-17 ; sur une photo `.precedent`, les zones proposées sont cochées d'office. À l'export, une zone proposée ni floutée ni retirée par l'utilisateur bloque : M-63.
- Aucun précédent retenu : ni paragraphe ni planche ; M-62.
- Journal : « Portes de la rue : {n} retenues sur {m}, planche {Mo} Mo ».

---

## 11. Tests (lot 2)

### 11.1 Tests GeometryKit (automatiques)
| Test | F-xxx | Critère | Départ | Geste | Résultat exact | T |
|---|---|---|---|---|---|---|
| TG-40 | F-106 | porte sur rue | projet porte, bois → alu, visible de la rue, secteur « Non » | `advice` + pièces | « Déclaration préalable probable » ; DPC1, DPC4, DPC5, DPC6, DPC7, DPC8 | T-10 |
| TG-41 | F-106 | lucarnes | projet lucarnes, visible | idem | DPC1, DPC2, DPC4, DPC5, DPC6, DPC7, DPC8 ; DPC3 proposée en option, décochée | T-10 |
| TG-42 | F-106 | à l'identique | porte bois → bois, même couleur, même forme | idem | « Pas de dossier probable » ; source F31473 | T-10 |
| TG-43 | F-106 | secteur protégé | TG-40 avec secteur « Oui » | idem | DPC11 ajoutée ; M-52 dans les messages | T-10 |
| TG-44 | F-96 | garage hors zone urbaine | surface créée tapée 25 m², zone « Non » | `advice` | « Permis de construire probable » + source F36777 | T-10 |
| TG-45 | F-34 | 150 m² | SP totale après travaux 152 m², permis | `advice` | M-37 ; `exportAllowed == false` | T-10 |
| TG-46 | F-105 | plus large que haute | lucarne 1 200 × 1 100 | `PLUCheck.tallerThanWide` | « Ne respecte pas : plus large que haute (120 × 110 cm) » | T-16 |
| TG-47 | F-105 | 8 cm d'écart | axe lucarne 3 200, baie dessous 3 120, tolérance 50 | `.alignedOnBayBelow` | « Ne respecte pas : 8 cm d'écart avec l'axe de la baie du dessous » | T-16 |
| TG-48 | F-105 | moitié de toiture | toiture 9 800 ; 3 lucarnes 1 300 hors tout | `.maxHalfRoof` | 3 900 ≤ 4 900 : « Respecte la règle saisie » ; 4 lucarnes de 1 300 : « Ne respecte pas : 5,20 m de lucarnes pour 4,90 m permis » | T-16 |
| TG-49 | F-107 | vue oblique | lucarne dont le bord est à 400 du mur mitoyen, de côté | R-17 | M-47 « … Vue oblique : 0,40 m, repère 0,60 m. » | T-16 |
| TG-50 | F-104 | surface créée | lucarne 1 000, bas du rampant 500, pente 45°, linteau à 2 100 | T-15 | 1 300 000 mm² | T-15 |
| TG-51 | F-104 | emprise | `projection` 0 puis 200 | T-15 | 0 ; puis largeur hors tout × 200 et M-53 | T-15 |
| TG-52 | F-104 | temps | 3 lucarnes | `Dormer.geometry` ×100 | < 50 ms par appel sur Mac | T-15 |
| TG-53 | F-94 | homographie | 4 coins d'un rectangle connu vu en perspective (synthétique) | `Homography` | points intérieurs retrouvés à 0,5 px près | T-12 |
| TG-54 | F-94 | échelle | façade synthétique, porte de 900 sur 300 px, hauteur 2 150 sur 700 px | mise à l'échelle | une fenêtre de 360 px de large mesure 1 080 mm | T-12 |
| TG-55 | F-109 | faîtage | égout 5 400 `.measured`, pente 40° `.measured`, portée 8 000 noire | R-15 | 5 400 + tan 40° × 4 000 = 8 756 mm `.deduced` | T-14 |
| TG-56 | F-109 | pente hors bornes | 70° | R-15 | M-44 | T-14 |
| TG-57 | F-103 | écart de porte | produit 900 × 2 150, baie 850 × 2 050 | R-19 | M-45 « Ta porte fait 90 × 215, la baie 85 × 205. … » | E-28 |
| TG-58 | F-53, F-106 | lecture servitudes | réponse GeoJSON enregistrée (1 entité AC1), réponse vide, réponse en erreur | lecteur T-11 | `.found([nom])`, `.none`, `.unavailable` | T-11 |
| TG-59 | F-31, F-34 | PDF | plan de masse 1/200 | `PDFWriter` | page A4 ou A3 ; texte « 1/200 » ; flèche du nord présente | T-18 |
| TG-60 | F-110 | côté mitoyen | maison avec mur `.party` à 30 cm d'une limite | aimant E-24 | mur collé, distance 0 | E-24 |
| TG-80 | F-111 | phrase de la notice | 3 précédents : `.opposite` n° « 12 », `.yes`, 2021 ; `.nextDoor` n° « 14 », `.no` ; `.endOfStreet` n° « 3 », `.unknown` | `PrecedentText.sentences` | 2 phrases exactement : « Menuiserie de même aspect au n° 12 de la rue (en face, autorisée en 2021). » puis « Menuiserie de même aspect au n° 3 de la rue (au bout de la rue, autorisation non vérifiée). », suivies de M-57 ; le n° 14 absent | T-24 |
| TG-81 | F-111 | sans numéro, avec ressemblance | `.nextDoor`, sans numéro, `.yes` sans date, `likeness` « porte alu gris anthracite vitrée » | idem | « Menuiserie de même aspect (porte alu gris anthracite vitrée) chez la voisine (autorisée). » | T-24 |
| TG-82 | F-111 | aucun retenu | 2 précédents `.no` | idem | [] ; M-62 ; aucune pièce « Planche » dans la liste T-10 | T-24, T-10 |
| TG-83 | F-111 | « Non » jamais retenu | précédent `.no` avec `retained = true` forcé dans le JSON | décodage + R-24 | `retained == false` | 2.19 |
| TG-84 | F-111 | pièces | projet porte, secteur « Oui », 1 précédent retenu | `advice` + pièces | DPC1, DPC4, DPC5, DPC6, DPC7, DPC8, DPC11 et « Planche « Insertion dans la rue » » | T-10 |
| TG-86 | F-103 | différences (R-26) | bois « Marron » → aluminium « gris anthracite », forme non | `DoorChange.differences` | « la matière change : Bois → Aluminium ; la couleur change : Marron → gris anthracite » ; bois « Marron » → bois « marron » : [] | R-26 |
| TG-87 | F-105 | lignes PLU (R-27) | 1 règle, `.alignedOnBayBelow` (50) et `.tallerThanWide` actifs ; lucarne 900 × 1 350 sur l'axe de sa baie | `PLUCheck.evaluate` | 6 lignes dans l'ordre de R-27 : « Respecte la règle saisie (0 cm d'écart) », « Respecte la règle saisie (90 × 135 cm) », puis 4 « Non contrôlée : tu ne l'as pas choisie » ; sans baie dessous : 1re ligne `.cannotCheck` | R-27 |
| TG-88 | F-104 | axe depuis la fenêtre de toit (R-31) | façade 9 800, `partySide` `.right`, `fromParty` 2 350, baies aux axes 3 120, 7 450 et 8 900 | `Dormer.proposed` | axe 7 450 (9 800 − 2 350 = 7 450), baie du dessous la 2e | R-31 |
| TG-89 | F-106 | raison et état des pièces (R-28, R-29) | TG-40 sans photo de près | `advice` + états | raison « La porte change d'aspect : matière Bois → Aluminium. » ; DPC7 « Photo à prendre » | R-28, R-29 |
| TG-90 | F-104 | lucarne trop haute | faîtage 8 756, appui 7 600, hauteur 1 000 | bornes 2.11 | refusée, M-75 | 2.11 |
| TG-85 | F-29 | deux bâtiments | `Building` « Maison de Janzé » (1 `PLURule`) et « Maison de Saint-Pol-de-Léon » (0 règle) encodés puis relus | `Codable` | chaque bâtiment relu avec ses seules règles ; `address.city` gardée | R-25 |

### 11.2 Tests sur l'iPhone (manuels)
| Test | F-xxx | Critère | Départ | Geste | Résultat exact | E/T |
|---|---|---|---|---|---|---|
| TI-40 | F-53 | adresse → parcelle | réseau | E-23, adresse de la maison du client, « Chercher » | parcelle avec section, numéro et limites cotées | E-23 |
| TI-41 | F-53 | sans réseau | mode avion | importer une capture du cadastre, tracer, 2 cotes | parcelle calée, limites cotées | E-23 |
| TI-42 | F-106 | secteur protégé | adresse de la maison à Janzé | « Cherche pour moi » | M-30 (abords de l'église Saint-Martin attendus) ou M-29 ; la réponse reste celle de l'utilisateur | T-11 |
| TI-43 | F-110 | maison sur la parcelle | maison relevée, parcelle | E-24 : glisser, tourner, boussole, 2 cotes | DPC2 : 2 cotes aux limites et flèche du nord ; côté mitoyen contre la limite | E-24 |
| TI-44 | F-94 | façade cotée | façade sur rue | E-25, E-26 (porte et linteau au mètre) ; pointer la baie de la porte ; comparer au mètre | largeur affichée à 3 cm près de la cote au mètre | E-27 |
| TI-45 | F-94 | égout | TI-44 | outil « Égout » | hauteur affichée en gris « lue sur la photo » | E-27 |
| TI-46 | F-103 | porte posée | photo du magasin de la porte alu | E-28 étapes 1 à 4 | la porte remplit la baie, aucun morceau du magasin autour | E-28 |
| TI-47 | F-103 | écart | cotes 90 × 215, baie 85 × 205 | étape 3 | M-45 | E-28 |
| TI-48 | F-95 | avant / après | TI-46 | E-32, glisser | bascule d'un glissement ; bords de la façade immobiles ; « Photomontage du projet » sur l'après | E-32 |
| TI-49 | F-109 | pente | combles | iPhone posé sur un rampant | à 1° près du rapporteur | E-29 |
| TI-50 | F-109 | fenêtres de toit | combles, 2 fenêtres de toit | les relever (2 cotes chacune) | 2 fenêtres sur le plan de toit | E-29 |
| TI-51 | F-104 | redessin | E-30 | changer la largeur d'une lucarne | façade, toit et coupe à jour en moins de 1 s ; surface de plancher créée en m² | E-30 |
| TI-52 | F-105 | règle photographiée | article imprimé | « Photographier l'article » | texte lu affiché, modifiable, photo gardée, date affichée | E-31 |
| TI-53 | F-93 | photo de loin | projet porte | E-35 « Photo de loin » | rangée dans sa case ; flèche sur le plan | E-35 |
| TI-54 | F-93 | photos floues | 5 photos floues et 5 nettes du client | les passer au viseur | 5 floues écartées avec leur raison ; au plus 1 nette écartée | T-17 |
| TI-55 | F-99 | position retirée | photo exportée | Fichiers › Infos | aucune position | T-17 |
| TI-56 | F-99 | Face ID | E-36 | « Exporter la maison complète » | Face ID demandé | T-22 |
| TI-57 | F-99 | iPhone verrouillé | iPhone verrouillé, branché à un Mac (Finder, partage de fichiers) | chercher les fichiers de Forge | aucun plan ni photo de maison lisible (rien dans Documents) | T-22 |
| TI-58 | F-34 | export sans case | projet porte complet | « Exporter » sans cocher | bouton désactivé, M-38 | E-36 |
| TI-59 | F-34 | relecture de forme | nord non relevé, photo de loin sans flèche | E-36 | M-43 et M-54 affichés | E-36 |
| TI-60 | F-34 | dossier porte | projet porte complet, cases cochées | exporter dans Fichiers | 6 fichiers ou plus, nommés selon T-18, en moins de 20 s ; DPC4 imprimé à 100 % : 1 m mesure 10 mm (week-end) | T-18 |
| TI-61 | F-101 | mur mitoyen | mur marqué « Mur mitoyen » en E-11 | épaisseur saisie 45 cm ; ouvrir E-33 | le plan affiche 45 cm « estimée » ; ni façade ni photo de ce côté demandées | E-11, T-10 |
| TI-62 | F-106 | identique | porte bois → bois | E-33 | « Pas de dossier probable » et sa source | E-33 |
| TI-63 | F-33 | garage | maison relevée | E-38 « Garage » 25 m² | existant et projet côte à côte ; « Surface de plancher créée : 0,0 m² » et une emprise au sol créée de 25,0 m² au moins (29,2 m² pour un garage de 5 × 5 m posé à part, murs de 20 cm) | E-38 |
| TI-64 | F-96 | garage tapé | surface créée tapée 25 m², zone « Non » | E-33 | « Permis de construire probable » et sa source | E-33 |
| TI-65 | F-107 | vue sur le voisin | lucarne à 0,40 m du mitoyen | E-30 | M-47 « … Vue oblique : 0,40 m, repère 0,60 m. » | E-30 |
| TI-66 | F-105 | règles | lucarne 120 × 110 cm ; puis décalée de 8 cm | E-30 | « plus large que haute » en rouge ; « 8 cm d'écart » | E-30 |
| TI-80 | F-29 | deux maisons | aucune maison | créer « Maison de Janzé » puis « Maison de Saint-Pol-de-Léon », adresse saisie pour chacune ; saisir une règle dans la première | « Mes projets › Bâtiment » : 2 lignes avec leur ville, sans rue ; la règle n'apparaît pas dans E-31 de la seconde | R-25 |
| TI-81 | F-111 | ajouter une porte de la rue | projet porte de Saint-Pol-de-Léon, secteur « Oui » | E-41 « Ajouter une porte de la rue », photo depuis le trottoir, « En face », n° saisi, « Oui », année | carte de la porte avec « Retenue pour la notice » et « Flèche sur le plan : placée » | E-41, E-35 |
| TI-82 | F-111 | notice et planche | 3 portes de la rue (Oui, Non, Je ne sais pas) | E-41 sections 7 et 8 | 2 phrases puis M-57 ; la porte « Non » montre M-61 ; la planche montre 2 photos numérotées et leurs flèches | T-24 |
| TI-83 | F-111 | visage | photo d'une porte avec un passant | exporter E-36 sans flouter | M-63 ; après « Flouter », export possible et visage flou dans la planche | T-24 |
| TI-84 | F-111 | 390 pt | iPhone 15 Pro (393 pt), texte normal puis grande taille d'accessibilité | parcourir E-41 de haut en bas | aucun texte tronqué ni bouton sous 44 pt ; ordre des sections 1 à 10 | E-41 |
| TI-86 | F-103 | reprise de la porte | E-28 étape 3 remplie, app fermée | rouvrir le projet depuis E-22 | E-28 rouvre à l'étape 3, cotes, matières et couleurs remplies | E-28, 2.13 |
| TI-87 | F-95 | rideau | E-32 « Photo » | glisser jusqu'au milieu puis lâcher à 40 % | l'avant à gauche du doigt ; au relâchement « Après » entier, étiquette « Après », M-49 visible | E-32 |
| TI-88 | F-104 | décocher | E-30, 2 fenêtres cochées | décocher la 2e | M-76, lucarne 2 retirée ; « Annuler » la remet avec ses cotes | E-30 |
| TI-85 | F-111 | conseils | E-41 | lire les cartes du bas | M-59 puis M-60 affichés exactement | E-41 |
