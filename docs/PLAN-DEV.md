# Plan de développement : Forge
Spécification : specification.md, validée le 27/12/2026 (le client a demandé d'avancer sans l'attendre)
Plan : validé le 27/12/2026 par délégation (« continue sans moi » : passe tout jusqu'à la v1.0 exclue)
Version en cours : v0.017.00 (en test) ; v1.0 attend le « oui » du client (plan revu le 28/12 : création libre de bout en bout, app sans fonction à moitié faite) ; plan complété le 29/12 par le chantier « scan fiable » (v0.022.00 à v0.028.00, F-68 à F-84), validé par délégation, à relire par le client
Adresse d'essai : l'app Forge installée sur l'iPhone 18 Pro Max du client depuis son Mac (branche `claude/project-thread-bzvvoi` puis `main` du dépôt privé). Console web : https://forge.newvisionofapps.fr/ (créée le 27/12, mot de passe + double authentification, absente des moteurs de recherche).
Adresse définitive : App Store (compte Apple payant, après tests concluants) ; console sur un sous-domaine de newvisionofapps.fr (nom à confirmer).

## 1. Choix techniques
| Besoin | Choix | Pourquoi | Coût par mois |
|---|---|---|---|
| App iPhone | Swift 6, SwiftUI, iOS 26, existante | On part du code en place | 0 |
| Géométrie, qualité, ajustement | GeometryKit (pur Swift, testé sur Linux et Mac) | Règle du projet : tout calcul a son test | 0 |
| Données des projets | SwiftData sur l'iPhone (versions, contour, réglages) | Pas de cloud Apple avec le compte gratuit | 0 |
| Essai sur l'iPhone | CI GitHub (tests + compilation) puis installation depuis le Mac | Compte Apple gratuit, Mac le week-end | 0 |
| IA locale | Modèles Apple intégrés (Foundation Models, Vision) | Locale d'abord (choix du client) | 0 |
| IA en ligne | DeepSeek V4 officiel via le service en ligne (clé côté serveur) | Choix du client | budget plafonné 20 $ |
| Service en ligne et console | Hostinger (sous-domaine de newvisionofapps.fr) + base Supabase du projet existant du client | Choix du client | inclus dans ses offres (hypothèse) |
| E-mails | mail-hub.newvisionofapps.fr (service du client) | Choix du client | 0 |
| Paiement | Achats intégrés de l'App Store | Seule voie pour un abonnement dans une app iPhone | commission Apple |

### Style
L'app existe : on garde son style. Liquid Glass, mode clair par défaut, accent orange atelier (`Theme.accent`) réservé à l'action principale et aux alertes, textes en français, tutoiement, phrases courtes, pas de jargon 3D. Gros boutons utilisables avec des gants (F-50). Vocabulaire : « pièce » = objet mécanique ; maison = « salle », « niveau ».

## 2. Connecteurs
| Connecteur | Rôle | État |
|---|---|---|
| GitHub (gh) | Code, PR, CI, étiquette par version | disponible |
| Ordinateur du client (Mac relié) | Compilation et installation sur l'iPhone | disponible quand le Mac est allumé |
| Supabase | Comptes, quotas, journal d'IA (v0.006.00) | disponible |
| Hostinger | Service en ligne et console (v0.006.00) | disponible |
| Stripe, Gmail, Google Drive | Non utilisés (App Store encaisse ; e-mails par mail-hub) | — |

Seuls endroits où écrire : dépôt `rudolphnativel/forge-ios` ; dossier partagé `projets/forge/`.
Inventaire en lecture seule du 27/12 (4 h 30) : Supabase a deux projets, « leontine-essai » et « devoir-enfant », qui ne sont pas à Forge : n'y rien écrire. Hostinger : 9 sites sur newvisionofapps (dont mail-hub, admin-leontine, devoirs, organisateur) : aucun pour Forge. Proposé : un nouveau projet Supabase « forge » (le plan gratuit en compte 2 par organisation, un 3e peut être payant) et le sous-domaine admin-forge.newvisionofapps.fr, sur le modèle d'admin-leontine. Rien créé avant son accord. Supabase et Hostinger : lister les projets et sites existants en v0.006.00 avant toute écriture, et n'écrire que dans ce qui sera créé pour Forge.
Le fil « essais sur l'iPhone » corrige le scan sur `main` (fichiers CaptureView, ScanEdgeView, OpeningScanView, ScanKit) : ce plan n'y touche pas.

## 3. Vue d'ensemble
| Version | Ce qui arrive | Identifiants | Statut |
|---|---|---|---|
| v0.001.00 | Des projets qui se corrigent : mots clairs, versions, contrôle qualité, « Ça rentre ? », Mon atelier et plaque test | F-03, F-38, F-54, F-25, F-16, F-17, F-08 | en test (PR #1, CI verte le 27/12) |
| v0.002.00 | Le scan honnête : ce que vaut la mesure, plan de mesure, empreinte, vérifier avant d'imprimer, matière et réglages, mode garage | F-05, F-06, F-07, F-19, F-20, F-50, F-27 | en test (PR #1, CI verte) |
| v0.003.00 | Le feutre et les modes objets complets : Réparer, Miroir, Copier, données protégées, avertissements, provisoire, fusible | F-18, F-09, F-10, F-11, F-48, F-49, F-21, F-22 | en test (PR #1, CI verte) |
| v0.004.00 | Ajouter à un objet : accueil par envies, standards, Créer, Ajouter, carénage, personne ou animal | F-01, F-02, F-15, F-12, F-13, F-35, F-14 | en test (PR #1, CI verte) |
| v0.005.00 | Mes projets pour longtemps : sauvegarde, recherche, recette gravée, fiche de pose, carnet du véhicule, poupée, aide | F-39, F-40, F-24, F-23, F-26, F-36, F-43 | en test (PR #1, CI verte) |
| v0.006.00 | Service en ligne, console sécurisée, comptes, e-mails | F-51, F-46, F-41, F-47, F-44 | en test (PR #2 fusionnée) : reste les 3 clés à saisir par le client |
| v0.007.00 | DeepSeek V4 en renfort ; abonnement reporté au compte Apple payant | F-28, F-42 | en test (PR #3 fusionnée dans main) : « Demander à l'IA en ligne » dans Créer et Réparer ; F-42 attend le compte payant |
| v0.008.00 | Ma maison : relevé, cotes, plans, maquette, décor de jeu | F-29, F-30, F-31, F-32, F-37 | en test (PR #1, CI verte), livrée avant v0.006 et v0.007 car sans serveur |
| v0.009.00 | Projets de maison : terrain, extension, maison neuve, documents du dossier | F-53, F-33, F-52, F-34 | en test (PR #1, CI verte) |
| v0.010.00 | Dernier jalon : fiche App Store, contrôle de fin, contrôle complet sécurité et légal | F-45, F-04 | en test (PR #3 fusionnée dans main) : fiche docs/APPSTORE.md, partage et avis après « Pile », en-têtes de sécurité ; F-04 attend les tests du client sur l'iPhone |
| v0.011.00 | Création libre : formes, trous, pas de vis, partir d'un scan, retravailler en phrase (demande du client du 27/12 soir) | F-55, F-12, F-13 | en test (PR #6 fusionnée le 27/12, 18 h 45) |
| v0.012.00 | Ce que je crée sort entier, se creuse et se visse ; l'IA dit ce qu'elle a compris | F-56, F-57, F-58, F-61 | en test (PR #7 fusionnée le 28/12, 2 h 05 ; 178 tests et compilation OK) |
| v0.013.00 | Une seule porte « Créer une pièce », Réparer fondu dans Combler, enregistrement automatique, projets qui se rouvrent et se renomment, « Plus » | F-67, F-01, F-38 | en test (PR #8 fusionnée le 28/12, CI verte) |
| v0.014.00 | « Ici » : toucher la pièce pour poser l'ajout, mesurer, cotes qui touchent tenues (S6) | F-59, F-60, F-66 | en test (PR #9 fusionnée le 28/12, CI verte) |
| v0.015.00 | Finitions et morceaux prêts : arrondir, graver, répéter, charnière, clip, logements | F-63, F-64 | en test (PR #10 fusionnée le 28/12, CI verte) |
| v0.016.00 | Modifier la pièce scannée (couper, percer, épaissir, négatif), après essai sur vrais scans ; Mes morceaux | F-62, F-65 | en test (PR #11 fusionnée le 28/12, 199 tests OK) |
| v0.017.00 | Dernier jalon : contrôle de fin sur l'iPhone, finitions visibles, contrôle sécurité et légal, abonnement si compte payant | F-04, F-42, F-45 | en test (PR #12 fusionnée le 28/12, CI verte) : fiche App Store revue, tests iPhone listés (tests-iphone.md) ; F-04 attend les essais du client, F-42 attend le compte Apple payant |
| v0.018.00 à v0.021.00 | Scan Copier : conseils, tour par le dessus, scan libre, repli sur le laser, table retirée, pièce ronde, note sur 100 (fil « Rendre le scan LiDAR fiable ») | F-11, F-10 | en test (PR #14 fusionnée, PR #15 ouverte) ; jamais essayé sur l'iPhone |
| v0.022.00 | Le scan qui dit vrai : boîte d'un toucher, « Terminer » honnête, rien de perdu, rangement, « Garder cet essai » | F-68, F-69, F-75, F-79, F-80 | à faire |
| v0.023.00 | Le filet vivant sur la pièce, ce qui manque montré dessus, feu vert avant de tourner (S7) | F-71, F-73, F-70 | à faire |
| v0.024.00 | Prises nettes, recalcul à deux voies (photos, laser), contrôle et note du scan | F-72, F-76, F-77 | à faire |
| v0.025.00 | La forme devinée, la zone qui touche, l'attente qui travaille, guidage à l'oreille | F-82, F-83, F-74 | à faire |
| v0.026.00 | Le bord du trou proposé, un seul scan pour tous les modes | F-81, F-84 | à faire |
| v0.027.00 | Compléter un scan et retourner la pièce (après essai), réglage des seuils | F-78 | à faire |
| v0.028.00 | Contrôle de fin du scan sur l'iPhone | F-04 | à faire |
| v0.029.00 | Ma maison en 3D : salles à leur vraie place, un L reste un L, « Voir en 3D », deux maisons, surfaces calculées ; Face ID sur les exports de maison ; 3 essais maison | F-98, F-85 (1er temps), F-29, F-87, F-108 | à faire (spécification du 29/12, à relire par le client) |
| v0.030.00 | Gérer mes salles (revoir, relever à nouveau, supprimer), cotes confirmées, murs mitoyens, façade cotée, photos protégées | F-88, F-30, F-101, F-94, F-99, F-53 | à faire |
| v0.031.00 | La porte alu posée sur la façade, avant / après, formalité et pièces, photos du dossier, maison sur sa parcelle | F-96, F-106, F-93, F-95, F-103, F-110 | à faire |
| v0.032.00 | Le dossier de la porte (Saint-Pol-de-Léon) prêt à déposer, avec les portes de la rue | F-111, F-34 (sans surface créée) | à faire |
| v0.033.00 | Mes lucarnes contrôlées (Janzé) : toit relevé, règles du PLU saisies, vues sur le voisin ; sans export | F-109, F-105, F-104, F-107 | à faire ; attend l'article du PLU |
| v0.034.00 | Épaisseur de chaque mur, fenêtre oubliée, cheminée, insert, radiateur, niche ; changement de salle seul si l'essai passe | F-89, F-90, F-91, F-85 (2e temps) | à faire |
| v0.035.00 | Étages empilés, plans cotés, « Près d'un seuil », dossier des lucarnes | F-86, F-31, F-100, F-34 (surface créée, DPC2) | à faire |
| v0.036.00 | Maquette de la maison, la niche devient une pièce, scan sans surchauffe | F-32, F-102, F-97 | à faire ; F-97 côté scan de pièce après la v0.028 |
| v0.037.00 | Porche ou garage, puis maison neuve | F-33, F-52 | à faire |
| v1.0 | Publication sur l'App Store | toutes | à faire |

Ouverture anticipée possible : v0.026.00 (première version où tout l'indispensable est livré, scan fiable compris ; avant le 29/12 : v0.014.00).

## 4. Détail des versions
### Chantier « scan fiable » (ajouté le 29/12, après l'audit du scan)
Audit : `echanges/cycle3-audit-scan.md`. Débat des IA : `echanges/cycle3-tour1-*.md`. Fiches : F-68 à F-84.
Point de départ : v0.021.00 (PR #15 : table retirée, repli sur le laser, pièce ronde, note sur 100). Rien de v0.018 à v0.021 n'a encore été essayé sur l'iPhone.
Développement : fait par Opus (demande du client du 29/12), une version par PR, sur une branche à part. Pas de compilateur Swift dans le cloud : la CI GitHub juge, puis le client essaie.

Ce que ce chantier ne promettra jamais (à garder dans tous les textes) : une cote tirée du scan. Le scan donne une forme à 3 mm près environ.

Faits vérifiés le 29/12 dans la documentation et le forum d'Apple (à relire avant de coder) :
- sur iPhone, le recalcul par photos n'a qu'un niveau de finesse (`.reduced`, moins de 50 000 triangles) ;
- quand l'app fournit ses propres photos, la profondeur jointe ne sert qu'à l'échelle ; seul l'écran de capture d'Apple ramasse le nuage laser qui aide sur un objet sans motif. Le scan guidé reste donc la meilleure entrée du recalcul par photos pour un objet uni ;
- la photo haute résolution pendant une session ARKit existe ; taille, cadence et réglages figés : à essayer sur l'iPhone.

#### Choix techniques du scan
| Besoin | Choix | Pourquoi |
|---|---|---|
| Rejouer un essai sans le client | Format « essai » lu par GeometryKit (Foundation seule) : un dossier avec `essai.json` (version, appareil, boîte, sol, liste des prises) et, par prise, profondeur Float32, confiance UInt8, position 4 × 4, paramètres de caméra, état du suivi, gravité lue par ARKit et par CoreMotion, message affiché ; photos en JPEG à côté | Les tests de la CI rejouent le calcul sur un vrai essai ; chaque seuil se règle sur des données |
| Données d'essai sans iPhone | `SyntheticScan` dans GeometryKit : cartes de profondeur calculées par lancer de rayons sur un bol, un cube, un cylindre posés sur un plan, avec bruit de 3 mm et dérive réglables | Tester la fusion et la couverture sur Linux |
| Sol et boîte | Plan de la table ajusté dans la profondeur autour du toucher (tirage robuste), objet = points au-dessus du plan reliés au point touché | La détection de plans d'ARKit échoue sur une table sombre |
| Le filet vivant | Fusion des profondeurs du laser dans une grille de cubes de 4 mm limitée à la boîte (moyenne pondérée par la confiance, distance tronquée à 12 mm), surface tirée par l'extracteur existant (`Triplane.extract`) deux fois par seconde hors du fil de l'écran | Affiche la pièce seule, donne la vraie part vue et le modèle « laser seul » |
| Masque des photos | Boîte projetée dans la photo, à la taille de la photo | Remplace le masque en pavés troué par les défauts du laser |
| Photos | Format haute résolution d'ARKit, netteté mesurée (variance du laplacien, fonction pure testée), réglages figés après le toucher ; repli sur l'image vidéo si l'appareil refuse | Le recalcul d'Apple vit de photos nettes |
| Choisir entre photos et laser | Recalage de la pièce « photos » sur la surface « laser » (itérations de plus proche point, GeometryKit + tests), carte des écarts | Note du scan, alerte « creux bouché », choix de la meilleure pièce |
| Aucune dépendance nouvelle | Tout en Swift dans GeometryKit et ScanKit | Règle du projet |

### v0.022.00 Le scan qui dit vrai
- Le client voit : il touche la pièce, une boîte se pose autour avec sa taille en mm (plus de curseur à deviner) ; si la table est trop sombre, « Glisse une feuille de journal dessous » ; « Terminer » liste ce qui manque au lieu de calculer un bloc ; un calcul raté propose « Relancer » sans refaire le tour ; un appel ne fait plus perdre le scan ; dans Réglages, la place prise par les scans et « Tout nettoyer » ; un interrupteur « Garder cet essai » range l'essai complet dans Fichiers.
- Fonctionnalités : F-68, F-69, F-75, F-79, F-80
- Dépend de : v0.021.00 (PR #15 fusionnée)
- Tâches de développement :
  1. GeometryKit : `ScanTake` (format d'essai, écriture et lecture, test d'aller-retour), `SyntheticScan` (bol, cube, cylindre, bruit, dérive), `PlaneFit` (plan robuste dans un nuage, test avec 30 % de points parasites), `ObjectBox` (objet au-dessus du plan relié au point touché, test : bol de 90 mm → boîte de 85 à 100 mm), `BoxMask` (polygone de la boîte projetée, test).
  2. `FreeScanner` : toucher lu dans la profondeur du laser (comme `EdgeScanner.depthPoint`), sol par `PlaneFit`, boîte par `ObjectBox`, deux poignées ; plus de sol pris à la hauteur du point touché (défaut A3 de l'audit).
  3. Capture hors du fil de l'écran : copie de la profondeur et de la confiance, puis écriture par un acteur dédié ; une prise sautée si l'écriture précédente n'est pas finie.
  4. Masque : `BoxMask` à la taille de la photo (défaut A4).
  5. Gravité : ne plus deviner la permutation d'axes ; écrire dans l'essai la gravité d'ARKit et celle de CoreMotion pour chaque prise, garder celle de CoreMotion pour le recalcul (défaut A6, tranché sur le premier essai gardé).
  6. `Terminer` : liste de ce qui manque (d'après `ScanCoverage` pour l'instant), « Terminer quand même ».
  7. Brouillons : `ScanDrafts` (dossier, vignette, date, état), « Relancer », « Ajouter un tour », effacement à la validation et après 7 jours, exclusion de la sauvegarde de l'iPhone, refus sous 1 Go libre, écran Réglages › Scans.
  8. Interruptions : délégué de session (reprendre `SessionWatcher`), passage en arrière-plan, température de l'appareil ; journal de chaque prise refusée et de sa raison.
- Connecteurs : GitHub (PR, CI) ; Mac du client pour l'installation.
- Protections livrées avec : rien ne part de l'iPhone ; essais et brouillons effaçables ; aucun lieu dans les fichiers.
- Contrôle mobile : CI (tests + compilation iPhone) ; écrans à regarder sur l'iPhone.
- Tests du client sur l'iPhone :
  1. Réglages : tu lis « v0.022.00 ».
  2. Copier → Scan libre, touche une tasse posée sur une feuille : une boîte l'entoure et affiche sa taille, à 1 cm près de la vraie.
  3. Pose la tasse sur une surface noire brillante et touche-la : l'app te demande de glisser une feuille dessous.
  4. Fais dix photos d'un seul côté, touche « Terminer » : une liste dit ce qui manque.
  5. Pendant le tour, verrouille l'iPhone puis reviens : « Reprendre » est là, le compteur de photos n'a pas bougé.
  6. Active « Garder cet essai », fais un tour complet de la tasse, puis ouvre Fichiers › Forge › Essais : le dossier de l'essai est là. Copie-le dans Documents sur ton Mac.
  Si tu n'en fais qu'un : le 6 (c'est lui qui permet de régler tout le reste sans toi).
- Encore fictif : rien. Le filet affiché reste celui de la salle jusqu'à la v0.023.00.
- Statut : à faire

### v0.023.00 Le filet vivant
- Le client voit : un filet fin se tisse sur la pièce seule, gris puis orange ; les zones que le laser ne voit pas sont hachurées ; une flèche mène à la plus grande zone non vue ; « Passe au-dessus » et « Regarde dedans » sont annoncés dès le début ; trois secondes après le toucher, « Je la vois bien », « Je la vois mal » ou « Je ne la vois pas », avec le remède.
- Fonctionnalités : F-71, F-73, F-70
- Dépend de : v0.022.00 ; idéalement un essai gardé du client (tasse mate, bol talqué, bol nu) pour régler les seuils.
- Tâches de développement :
  1. GeometryKit : `DepthFusion` (grille de 4 mm, intégration d'une carte de profondeur avec sa position et sa confiance, surface par `Triplane.extract`, nombre de vues et d'angles par cube). Tests sur `SyntheticScan` : le creux du bol existe (volume du modèle inférieur à 40 % de son enveloppe), cube de 60 mm rendu à 3 mm près avec 3 mm de bruit, aucun triangle hors de la boîte. Test de rejeu sur un essai gardé s'il existe.
  2. GeometryKit : `SurfaceCoverage` (part de la surface vue sous deux angles au moins, plafonnée tant que le dessus n'est pas vu, plus grande zone non vue), tests ; `ScanCoverage` devient un indice secondaire.
  3. Affichage : retirer `showSceneUnderstanding` ; filet dessiné à partir de la surface fusionnée (lignes ; si RealityKit ne trace pas de lignes sur iOS 26, arêtes en rubans fins), couleur selon le nombre de vues, hachures pour les cubes traversés sans retour du laser. Mise à jour limitée à deux par seconde.
  4. `SeeCheck` (feu vert) : sur trois secondes, part de points valides dans la boîte, confiance moyenne, stabilité de la profondeur, hauteur au-dessus du sol, contraste de l'image dans la boîte, clarté du fond. Verdict en trois niveaux, jamais bloquant, toutes les mesures écrites dans le journal et dans l'essai. Seuils de départ prudents, marqués « à régler ».
  5. Le modèle « laser seul » devient la surface fusionnée (à la place du maillage de salle rogné de la v0.020.00).
  6. Question « creuse · pleine · je ne sais pas ».
- Protections livrées avec : rien de nouveau ne quitte l'iPhone.
- Contrôle mobile : CI ; fluidité de l'image à regarder sur l'iPhone (objectif : pas de saccade visible).
- Tests du client sur l'iPhone :
  1. Réglages : « v0.023.00 ».
  2. Tasse mate sur une feuille : en dix secondes, tu reconnais la tasse dans le filet ; la table n'a aucun trait.
  3. Sans passer au-dessus, la part vue reste sous 70 % et l'app demande « Passe au-dessus ».
  4. Bol nu sur le capot noir : « Je la vois mal » ou « Je ne la vois pas », avec le conseil du talc et de la feuille.
  5. Bol talqué sur une feuille de journal : « Je la vois bien », et le creux apparaît dans le filet après le passage au-dessus.
  Si tu n'en fais qu'un : le 5.
- Encore fictif : rien.
- Statut : à faire

### v0.024.00 Des prises nettes et un recalcul à deux voies
- Le client voit : des photos nettes prises seules, les floues écartées ; à la fin, deux pièces calculées (photos, laser) et la meilleure gardée, en le disant ; la pièce debout à côté d'une photo, une note en mots et sur 100, les zones faibles en couleur, « Le creux est bouché » si c'est le cas, et sur une pièce ronde « précision : au moins x mm ».
- Fonctionnalités : F-72, F-76, F-77
- Dépend de : v0.023.00
- Tâches de développement :
  1. Photos haute résolution d'ARKit, repli sur l'image vidéo ; `Sharpness` (fonction pure, testée sur images nettes et floutées) ; réglages figés après le toucher ; informations de prise de vue jointes aux photos ; cadence adaptée à la chauffe.
  2. GeometryKit : `MeshAlign` (recalage rigide par plus proche point, départ : gravité, centre, échelle 1 ; test : pièce tournée de 20° et décalée de 15 mm retrouvée à 1 mm), `MeshDeviation` (écart moyen, 95e centile, carte par triangle).
  3. Choix : si la pièce « photos » s'écarte trop du laser ou bouche un creux que le laser voit, garder la pièce « laser », étiquette « Forme seulement ».
  4. Note : fondée sur la part de surface vue et l'écart photos/laser (remplace la note d'après les angles) ; alerte « creux bouché » ; `SymmetryCheck` (écart entre les deux moitiés d'une pièce symétrique, annoncé « au moins »), tests.
  5. Écran de fin : Relancer · Compléter (grisé jusqu'à la v0.027.00) · Plan de mesure ; conseil « essaie le scan guidé » si le feu vert a vu un objet sans motif.
- Tests du client sur l'iPhone :
  1. Réglages : « v0.024.00 ».
  2. Secoue l'iPhone pendant le tour : le compteur de photos ne monte pas.
  3. Bol talqué : la pièce sort debout et creuse, avec une note et une précision en mm.
  4. Bol nu : la pièce sort « d'après le laser, forme seulement », ou la note dit « Raté » et propose le plan de mesure. Jamais « Objet scanné » sur un bloc.
  5. Coupe le calcul (quitte l'app), reviens : « Relancer » repart sans rouvrir la caméra.
  Si tu n'en fais qu'un : le 3.
- Statut : à faire

Versions suivantes du chantier scan (résumé) :
- **v0.025.00 La forme devinée** (F-82, F-83, F-74) : « On dirait un bol rond », la forme régulière posée sur la pièce pendant le tour et seuls les écarts colorés ; une pièce ronde sort d'office en copie régulière aux cotes (choix du client) ; la zone qui touche ; les questions posées pendant le calcul ; sons et vibrations quand l'écran n'est pas visible. S'appuie sur `RoundPart` (v0.021.00).
- **v0.026.00 Le bord du trou et un seul scan** (F-81, F-84) : contour du trou proposé et aimanté pour Combler et l'emplacement vide du Miroir, ligne technique retirée, même repère pour la pièce scannée et l'emplacement, même écran de scan depuis Copier, Miroir et Créer ; le scan guidé reste offert.
- **v0.027.00 Compléter et retourner** (F-78) : après un essai réussi sur l'iPhone seulement ; réglage de tous les seuils sur les essais gardés ; calcul accéléré si le filet saccade.
- **v0.028.00 Contrôle de fin du scan** (F-04) : 5 relevés de bord sur 5 donnent un contour, 3 scans complets sur 3 donnent une forme à l'échelle, sur l'iPhone du client ; rappel de tous les tests de scan passés.

Essais de faisabilité à faire sur l'iPhone avant de promettre (avec la v0.022.00, 15 minutes) : trois objets gardés (tasse mate, bol talqué sur journal, bol nu) ; sens de la gravité ; photos haute résolution (taille, cadence, chauffe) ; mémoire du recalcul ; reprise après un appel ; dérive sur un tour complet.


### v0.001.00 Des projets qui se corrigent
- Le client voit : « Mes projets » au lieu de « Mes pièces » ; un projet de bouchon garde son contour et ses réglages ; à l'export, un verdict « Prêt à imprimer / Réparé automatiquement / Pas imprimable » ; dans le projet, « Ça rentre ? » (Forcé, Pile, Flotte, Clip lâche, Cassée) crée la version 2 corrigée ; « Mon atelier » dans les réglages avec la plaque test à imprimer.
- Fonctionnalités : F-03, F-38, F-54, F-25, F-16, F-17, F-08
- Dépend de : rien (le scan est corrigé à part)
- Tâches : textes renommés (hors écrans de scan) ; Project enrichi (contour, réglages, versions, matière) avec migration douce ; MeshQuality dans GeometryKit (soudure, retrait des morceaux flottants et triangles dégénérés, verdict) + tests ; FitAdjuster (règles de la partie 7) + tests ; plaque test d'ajustement + tests ; écran « Ça rentre ? » ; Mon atelier ; nom de fichier « nom_vN ».
- Protections livrées avec : rien ne part de l'iPhone ; une version ne remplace jamais la précédente.
- Contrôle mobile : CI (compilation iPhone) ; captures impossibles depuis le cloud, à regarder sur l'iPhone.
- Tests du client sur l'iPhone :
  1. Réglages : lire le numéro de version « 0.001.00 ».
  2. Saisie manuelle d'un bouchon (bouton règle), Enregistrer, puis l'ouvrir dans « Mes projets » : la fiche affiche « Version 1 ».
  3. Dans ce projet, « Ça rentre ? » → « Forcé » : une version 2 apparaît avec un jeu plus grand de 0,1 mm.
  4. Exporter : le contrôle affiche « Prêt à imprimer » et le fichier s'appelle « …_v2.3mf ».
  5. Réglages → Mon atelier → « Plaque test » : un aperçu de bagues s'affiche, exportable.
  Si tu n'en fais qu'un : le 3.
- Encore fictif : rien.
- Statut : en cours

### v0.002.00 Le scan honnête
- Le client voit : après un scan, une étiquette « Forme seulement / Bon pour poser / Bon pour emboîter » ; sous 15 mm ou si le scan rate, un plan de mesure « mesure ici » ; l'empreinte en pâte ; un calque 1:1 à l'écran avant d'imprimer ; matière conseillée (ASA en voiture au soleil) et fiche de réglages jointe ; boutons plus gros et lampe en mode garage.
- Fonctionnalités : F-05, F-06, F-07, F-19, F-20, F-50, F-27
- Dépend de : v0.001.00 ; correction du scan (autre fil) pour les essais réels.
- Statut : à faire

### v0.003.00 Le feutre et les modes objets complets
- Le client voit : photo de la pièce marquée au feutre → retrait local ; Réparer, Miroir, Copier qui gardent leurs projets et passent le contrôle qualité ; données protégées par Face ID ; avertissements de sécurité ; pièce provisoire puis définitive ; pièce fusible.
- Fonctionnalités : F-18, F-09, F-10, F-11, F-48, F-49, F-21, F-22
- Dépend de : v0.002.00 ; essai de faisabilité du feutre avant promesse.
- Statut : à faire

### v0.012.00 Ce que je crée sort entier, se creuse et se visse
- Le client voit : la pièce exportée contient bien les formes ajoutées ; chaque forme peut « Ajouter » ou « Creuser » ; « boîte évidée paroi 2 mm », « bouchon pour bouteille d'eau » (filet intérieur du goulot), « cylindre fileté » ; après chaque phrase, « J'ai compris : … », et une question à choix s'il manque la taille de vis.
- Fonctionnalités : F-56, F-57, F-58, F-61
- Dépend de : v0.011.00
- Tâches : soudure des ajouts avant le contrôle qualité (MeshQuality ne retire plus un morceau voulu) + test ; moteur de fusion et de creusement pur Swift dans GeometryKit + tests ; trous qui traversent toute la pièce ; filet extérieur et intérieur sur cylindre, goulots standard ; FreeAssistant : creuser, évider, filet, phrase « J'ai compris », question quand la vis n'a pas de taille ; écran Créer : interrupteur Ajouter/Creuser, ligne comprise, choix de réponse.
- Protections livrées avec : filtre F-49 sur chaque phrase ; aucune image envoyée à l'IA en ligne.
- Contrôle mobile : CI ; écrans à regarder sur l'iPhone.
- Tests du client sur l'iPhone :
  1. Réglages : lire « 0.012.00 ».
  2. Créer → « bouchon pour bouteille d'eau » : un bouchon creux avec filet à l'intérieur.
  3. « boîte 40 × 40 × 20 évidée, paroi 2 mm » : boîte creuse ouverte en haut.
  4. Pars d'une pièce scannée, ajoute « un cylindre de 10 », exporte : le fichier ouvert dans le trancheur contient le cylindre.
  5. « un bouchon avec un trou pour une vis » : l'app demande M6, M8 ou M10.
  Si tu n'en fais qu'un : le 4.
- Encore fictif : rien.
- Statut : en cours

### v0.013.00 Une seule porte
- Le client voit : l'accueil tient en un écran : « Créer une pièce » (pièce scannée, trou à boucher, objet à copier ou retourner, rien), « Mes projets », « Plus » ; Combler a la barre « Dis ce que tu veux » ; les projets s'enregistrent seuls, se rouvrent dans leur écran, se renomment ; plus de jargon.
- Fonctionnalités : F-67, F-01, F-38
- Dépend de : v0.012.00 ; le fil scan garde ses écrans.
- Statut : à faire

### v0.014.00 Ici
- Le client voit : il touche la pièce, l'ajout s'y colle ; « centrer sur ce trou » ; il mesure deux points ; les cotes qui touchent l'objet ont un cadenas.
- Fonctionnalités : F-59, F-60, F-66
- Dépend de : v0.012.00
- Statut : à faire

Versions suivantes (résumé) : v0.004.00 ajoute le mode « Ajouter à un objet » et l'accueil par envies ; v0.005.00 rend les projets durables (sauvegarde, carnet du véhicule, poupée) ; v0.006.00 à v0.007.00 posent le service en ligne, la console, les comptes, DeepSeek et l'abonnement ; v0.008.00 à v0.009.00 la maison ; v0.010.00 la fiche App Store et les contrôles finaux.

### Critères terminés plus tard
| Fonctionnalité | Critère | Version qui le termine |
|---|---|---|
| F-09, F-12, F-13 | bouton « Demander à l'IA en ligne » | v0.007.00 (F-28) |
| F-15 | mise à jour des standards à distance | v0.006.00 (F-47) |
| F-49 | pages légales hébergées | v0.006.00 (F-51) |
| F-26 | carnets par client de l'offre Atelier | v0.007.00 (F-42) |
| F-31 | seuils mis à jour depuis la console | v0.006.00 (F-47) |
| F-10, F-11 | essais réels de scan | v0.028.00 (chantier scan fiable) |
| F-75 | liste de ce qui manque fondée sur la surface vue (avant : sur les angles vus) | v0.023.00 (F-73) |
| F-70 | seuils du feu vert réglés sur des essais gardés | v0.027.00 |
| F-76 | bouton « Compléter » | v0.027.00 (F-78) |

## 5. Tests passés à refaire avant la v1.0
Tests du matin (27/12), envoyés ensemble pour v0.001 à v0.009 :
1. Réglages : « Version d'essai » affiche v0.009.00.
2. Saisie manuelle d'un bouchon → Enregistrer → ouvrir le projet → « Ça rentre ? » → Forcé : une version 2 apparaît, jeu +0,1 mm.
3. Exporter ce projet : « Prêt à imprimer », option « Graver la recette V2 J… ».
4. Réglages → Sauvegarder mes projets dans Fichiers, puis Restaurer : « Tous ces projets sont déjà là ».
5. Fabriquer → Bâtiment → Ma maison → « plain-pied, 3 chambres, garage » → Préparer → Dessiner : 3 chambres, surface de plancher affichée.
6. Dans cette maison : Relever une salle (RoomPlan) ; puis Terrain → ton adresse → Chercher : la parcelle s'affiche.
Si tu n'en fais qu'un : le 2.
(aucun pour l'instant)

## 6. Questions renvoyées et idées nouvelles
- « Double modification » de la console : hypothèse double authentification (à confirmer avant v0.006.00).
- Imprimante, plateau et matières du client : à demander avant v0.002.00 (valeurs moyennes en attendant).
- Nom du sous-domaine : à confirmer avant v0.006.00.
- 27/12 soir : le client trouve la création « verrouillée » (familles fixes). Ajout de F-55 (création libre), placée en v0.011.00 avant la v1.0.
- 28/12 : complément (brainstorming cycle 2 + audit de l'app) : F-56 à F-67 placées de v0.012.00 à v0.016.00 ; ancien dernier jalon v0.010.00 complété par v0.017.00. Questions tranchées par les recommandations (spécification, partie 13, points 7 à 11), à confirmer par le client.
- 29/12 : audit du scan et complément de spécification (cycle 3) : F-68 à F-84, signature S7, versions v0.022.00 à v0.028.00. Réponses du client le 29/12 à 01 h 44 : pièce ronde = copie régulière aux cotes ; il a un pied à coulisse ; il fera l'essai gardé sur trois objets (tasse mate, bol talqué, bol nu) avec la v0.022.00 et le déposera dans Documents sur son Mac.
- 29/12 : le recalcul par photos n'a qu'un niveau de finesse sur iPhone. Si le client veut un rendu plus fin, il faudrait calculer sur son Mac : idée à lui présenter après la v0.024.00, pas avant.

## 7. Plus tard
Scan (29/12) : coin palpeur, place vide d'abord, scan sur ordonnance, image fantôme, objet d'essai noté, boutons de volume avec des gants, recalcul fin sur le Mac.
Achat à l'unité, recharge de demandes, offre fondateur ; rotules de poupée ; retargeting d'animations.

## 8. Journal des livraisons
| Date | Version | Réponse du client | Tests réussis / demandés | Contrôles faits et non faits |
|---|---|---|---|---|
| 28/12 | v0.012.00 | en attente | 0/5 | Algorithme de creusement vérifié sur un portage Python (volumes exacts, maillage fermé sur perçage, encoche, évidement) ; tests Swift ajoutés (creux, évidement, trou traversant, encoche, bouchon fileté, petits morceaux gardés, questions de l'IA) ; PR #7 fusionnée, CI verte (178 tests) ; écrans non vus sur iPhone |
| 28/12 | v0.013.00 | en attente | 0/4 | Une porte « Créer une pièce » + « Plus », phrase dans le bouchon, enregistrement automatique, renommer/supprimer ; PR #8, CI verte ; écrans non vus sur iPhone |
| 28/12 | v0.014.00 | en attente | 0/4 | Toucher pour poser l'ajout (dessus, dessous, flanc), mesure en 2 points, cotes tenues ; tests de placement et de cote tenue ; PR #9, CI verte ; le toucher n'a pas pu être essayé sur un vrai écran |
| 28/12 | v0.015.00 | en attente | 0/5 | Arêtes arrondies, texte en relief ou gravé, rangée, cercle, symétrie, trous en cercle, morceaux prêts (charnière, clip, ergot, nervure, passe-câble, crochet) ; tests ajoutés ; PR #10 |
| 28/12 | v0.016.00 | en attente | 0/5 | Scan fermé : couper à une hauteur (coupe refermée), percer à l'endroit touché, épaissir, bloc de calage à sa forme ; pièce de départ gardée dans le projet (avant, la rouvrir la perdait) ; Mes morceaux, variante ; « Ça rentre ? » sur une pièce créée (seul ce qui s'emboîte bouge de 0,2 mm). Tests : coupe fermée (bas, haut, avec trou), épaississement, perçage, calage, phrases. Pas d'essai sur un vrai scan |
| 28/12 | v0.017.00 | en attente | 0/13 | Fiche App Store revue sans promesse interdite ; recherche de clés secrètes dans le dépôt : aucune ; liste des 13 tests du matin (tests-iphone.md). Non fait : essais sur l'iPhone (F-04), abonnement (F-42, compte payant) |
| 28/12 | v0.017.01 | en attente | 0/13 | Contrôle d'avant v1.0 (point 1) : aucune clé dans le dépôt ; schéma forge fermé à l'API publique (RLS sans règle, voulu) ; pages confidentialité, conditions, contact en ligne (provisoires, à faire relire) ; page mentions légales absente (il faut l'identité de l'éditeur) ; un texte à jargon corrigé ; PR #13, CI verte. Restent pour le client : tests iPhone, compte Apple payant (F-42), relecture des textes légaux, « oui » de publication |
| 27/12 | v0.011.00 | en attente | 0/5 | CI verte (tests du paquet dont FreePart et FreeAssistant, compilation de l'app) ; écrans non vus sur iPhone ; IA embarquée non essayée (règles testées) |
| 27/12 | v0.006.01 (clés dans la console) | en attente | 0/1 | Clés DeepSeek et MailHub trouvées dans l'admin New Vision of Apps (coffre chiffré) et reprises par Forge ; section « Clés des services » dans la console (jamais affichées, 4 derniers caractères) ; adresse de la console posée ; 12 tests Deno ; fonction v3 et console republiées, vérifiées en ligne ; PR #4 fusionnée ; non vérifié : envoi réel d'un e-mail (attend son clic sur « Recevoir le lien ») |
| 27/12 | v0.009.00 | en attente | 0/5 | Tests GeometryKit (lecture du cadastre sur une vraie réponse IGN, adresse WFS, programme lu en français, 3 chambres, escalier sur 2 niveaux, extension et surface créée, type de dossier, nord manquant, plan de masse) ; services IGN essayés depuis le cloud (adresse et parcelle trouvées) ; boussole jamais essayée ; pas de capture à caler sans réseau, ni vue sur le terrain par la caméra, ni retouches au doigt, ni façades/coupe/insertion ; assistant IA pas encore branché sur le programme (lecture par règles) ; v0.008 : premier essai CI en échec sur un test (écart scan/mesure effacé après confirmation), corrigé dans ce commit |
| 27/12 | v0.007.00 et v0.010.00 | en attente | 0/0 | 4 tests AIKit (fiches DeepSeek bornées) ; écran d'accord : rien ne part sans « Envoyer » ; console : HTTPS forcé, CSP, X-Frame-Options vérifiés en ligne ; conseiller sécurité Supabase : rien sur forge sauf RLS sans règle (voulu) ; fiche App Store sans promesse interdite ; non vérifié : réponse réelle de DeepSeek (clé absente), demande d'avis et partage sur iPhone, F-04 (scans sur l'iPhone) |
| 27/12 | v0.006.00 (Face ID, provisoire, iPhone Pro 15+) | en attente | 0/0 | Face ID de la console essayé de bout en bout avec un authentificateur virtuel de Chrome (vraie clé, vraie signature) ; mot de passe provisoire exigé et à usage unique ; 11 tests Deno ; console republiée et vérifiée en ligne ; non vérifié : Face ID dans Safari sur un vrai iPhone, avertissement iPhone non Pro (pas d'appareil) |
| 27/12 | v0.006.00 (partie serveur) | en attente | 0/0 | Schéma `forge` isolé (RLS sans règle, API publique fermée) ; fonction `forge` déployée, 10 tests Deno ; vérifié en ligne : contenus lus, console non activée, tableau refusé sans session, mauvais mot de passe refusé ; console vue à 360, 390 et 1280 px (tableau avec données fictives) ; non vérifié : e-mails (clé MailHub absente), DeepSeek (clé absente), page servie par forge.newvisionofapps.fr (hôte bloqué depuis le cloud) |
| 27/12 | v0.008.00 | en attente | 0/5 | Tests GeometryKit (niveaux, surfaces, seuils 140/150 m², cote mesurée et écart, plan au 1/100, maquette 10 × 12 m, enveloppe des murs, porte sur le bon mur) ; RoomPlan jamais essayé sur l'iPhone ; plusieurs relevés posés côte à côte (pas encore recalés entre eux) ; dictée de cote non faite (clavier) ; façades, coupe, toit en pente, pions de centrage et ouvertures dans la maquette : à faire ; seuils non mis à jour à distance (attend v0.006) ; F-37 : le relevé ne devient pas encore un décor |
| 27/12 | v0.005.00 | en attente | 0/5 | Test GeometryKit (recette gravée) ; sauvegarde/restauration jamais essayées sur l'iPhone ; F-23 sans photo de l'emplacement ni comptage des vis (liste par mode) ; F-26 carnet = champ « Carnet » + filtres sur l'accueil, sans photo d'emplacement ; F-36 seulement le message « moins de 3 ans » (rotules : Plus tard) ; F-40 recherche + tri, sans épingles ni brouillon de scan |
| 27/12 | v0.004.00 | en attente | 0/5 | Tests GeometryKit (goulots, vis, bouchon vissé, pince, écailles) ; filet du bouchon jamais imprimé en vrai |
| 27/12 | v0.003.00 | en attente | 0/4 | Tests GeometryKit (sécurité, variantes, retrait local) ; Face ID et « Tout effacer » non essayés sur l'iPhone |
| 27/12 | v0.002.00 | en attente | 0/5 | Tests GeometryKit (confiance du scan, matière, fiche) ; F-50 limité à la taille du texte et des boutons (lampe dans les écrans de scan : autre fil) ; F-27 existe déjà (assistant embarqué) |
| 27/12 | v0.001.00 | en attente | 0/5 | Tests GeometryKit écrits (qualité, ajustement, plaque) ; pas de compilateur Swift dans le conteneur : CI GitHub sur la PR #1 ; écrans non vus (pas de capture iPhone possible depuis le cloud) |


<!-- Reprise : v0.006, v0.007, v0.010 codées. PR #2 fusionnée ; PR #3 (v0.007 + v0.010) fusionnée dans main le 27/12 à 11 h 20. Clés réglées depuis la console (PR #4, plus rien dans Supabase) ; v0.011.00 création libre fusionnée (PR #6), à tester sur l'iPhone ; le client doit activer la console. Reste avant la v1.0 : F-42 abonnement (compte Apple payant), F-04 tests réels sur l'iPhone, passage v1.0 (contrôle complet + accord). -->

Document réalisé avec la méthode skill-plan-dev, © 2026 Rudolph Nativel.

## 4 bis. Chantier maison et dossier de mairie (complément du 29/12)
Spécification : specification.md (F-85 à F-111, complément du 29/12, à relire par le client) ; spécification technique : specification-technique.md + lots 1 à 3 ; maquettes : maquettes/E-01, E-08, E-28, E-30, E-32, E-33. Débat : echanges/cycle4-plan-*.md (Ingénieur, Concepteur, Contradicteur ; liste du Contradicteur retenue).
Ce chantier peut avancer en parallèle du chantier scan (v0.024 à v0.028) : fichiers séparés, sauf F-97 (FreeScanner) qui attend la v0.028 côté scan de pièce. Une seule chaîne de migrations des données (maison et F-68). Rien n'est développé avant le « oui » du client.

### v0.029.00 Ma maison en 3D
- Le client voit : ses deux maisons (Janzé, Saint-Pol-de-Léon) dans « Mes projets » ; un niveau relevé salle après salle (« Salle suivante ») avec les salles à leur vraie place ; une salle en L reste en L ; « Voir en 3D » sur la maison et sur chaque salle ; surface de plancher et emprise au sol.
- Fonctionnalités : F-98, F-85 (premier temps), F-29, F-87, F-108
- Dépend de : v0.017.00 (projets), rien du chantier scan
- Tâches : garder le relevé brut d'Apple (jamais écrasé) et le convertir par le polygone du sol (fini l'enveloppe convexe) avec ouvertures et objets ; une seule session pour tout le niveau, carte du lieu écrite en fin de salle ; fusion des salles ; visionneuse 3D ; brique de calcul des surfaces dans GeometryKit avec ses tests ; migration des maisons existantes (épaisseur unique → par mur, T-21) ; écran « Essais maison » : façade (4 coins + 2 cotes), photo du magasin posée, secteur protégé cherché à partir de l'adresse.
- Protections livrées avec : fichiers de la maison hors de l'app Fichiers et protégés ; Face ID sur les exports de maison déjà livrés ; « ce qui part » affiché avant toute recherche d'adresse ; reprise après coupure (brouillon toutes les 10 s) ; règle de chaleur du relevé (salle finie en l'état si trop chaud).
- Contrôle : CI verte (compilation + tests GeometryKit) ; captures de l'app impossibles sans iPhone : le client regarde d'abord la vue 3D et le passage d'une salle à l'autre.
- Tests du client sur l'iPhone :
  1. Réglages : la version affiche v0.029.00.
  2. Relève 3 salles voisines du rez-de-chaussée avec « Salle suivante » : sur le plan, les portes communes se touchent (moins de 10 cm d'écart).
  3. « Voir en 3D » : tu tournes la maison au doigt, la cheminée et les fenêtres sont à leur place.
  4. Une salle en L garde sa forme en L et sa surface s'affiche.
  5. « Essais maison » : fais les 3 essais sur l'une de tes deux maisons.
  Si tu n'en fais qu'un : le 2.
- Encore fictif : épaisseurs (une valeur par défaut), façades, dossier.
- Statut : à faire

### v0.030.00 Mes salles et ma façade cotée
- Le client voit : la fiche de chaque salle (revoir, relever à nouveau avec comparaison avant/après, supprimer avec « Annuler » 10 s, renommer) ; la liste des cotes à confirmer ; les murs mitoyens marqués ; la façade sur rue redressée et cotée (photo + 4 coins + 2 cotes au mètre).
- Fonctionnalités : F-88, F-30, F-101, F-94, F-99, F-53
- Dépend de : v0.029.00
- Protections : position retirée des photos exportées, floutage des visages et des plaques proposé, photos de maison rangées hors de l'app Fichiers.
- Tests : 1. version v0.030.00 ; 2. relève à nouveau une salle : l'ancienne et la nouvelle s'affichent côte à côte, tu choisis ; 3. supprime une salle puis touche « Annuler » : elle revient ; 4. façade de Saint-Pol-de-Léon : la largeur de la porte affichée est à 2 cm près de ta mesure au mètre. Si tu n'en fais qu'un : le 4.
- Encore fictif : la porte posée, le dossier.
- Statut : à faire

### v0.031.00 La porte posée, avant / après
- Le client voit : sa porte alu (photo du magasin) posée dans la baie par ses 4 coins, à la bonne taille ; l'avant et l'après côte à côte, marqués « Photomontage du projet » ; la formalité probable (déclaration préalable, avis des Bâtiments de France, 2 mois) et la liste des pièces ; le viseur des photos de près et de loin, avec l'endroit de prise sur le plan ; la maison posée sur sa parcelle.
- Fonctionnalités : F-96, F-106, F-93, F-95, F-103, F-110
- Dépend de : v0.030.00
- Protections : aucune IA ne retouche la photo ; jamais « conforme ».
- Tests : 1. version v0.031.00 ; 2. pose la photo de ta porte du magasin sur ta façade : elle remplit la baie, la poignée à la bonne hauteur ; 3. « Quelle formalité ? » affiche « Déclaration préalable » et « Avis de l'architecte des Bâtiments de France » ; 4. prends la photo de loin : son point s'ajoute sur le plan de situation. Si tu n'en fais qu'un : le 2.
- Encore fictif : l'export du dossier.
- Statut : à faire

### Versions suivantes (résumé)
- v0.032.00 Le dossier de la porte : pièces DPC1 à DPC8 et DPC11 exportées une par fichier, à l'échelle, après la case « J'ai vérifié ce plan », sous Face ID ; « Les portes de la rue » (précédents, phrase de notice, planche). Essai : pente du toit sur un rampant.
- v0.033.00 Mes lucarnes contrôlées : toit relevé (pente, fenêtres de toit depuis les combles), lucarnes dessinées aux cotes, règles du PLU saisies (« respecte la règle saisie », jamais « conforme »), vues sur le voisin ; pas encore d'export.
- v0.034.00 à v0.037.00 : murs et ouvertures justes (épaisseur par mur, fenêtre en embrasure, cheminée, insert, radiateur, niche) ; étages empilés, plans cotés, « Près d'un seuil » et dossier des lucarnes ; maquette, niche à imprimer, scan sans surchauffe ; porche ou garage, puis maison neuve.

### Questions renvoyées (chantier maison)
- Article du PLU de Janzé pour les lucarnes (zone agricole probable, sens de « alignées ») : bloque l'export des lucarnes (v0.035), pas leur dessin (v0.033).
- Cotes de la porte alu et de la baie actuelle (Saint-Pol-de-Léon) : avant la v0.031.
- Les portes de la rue ont-elles été autorisées en mairie ? Avant la v0.032.
- Laquelle des deux maisons est mitoyenne, et de quel côté ? Avant la v0.030.
- Accès réseau à apicarto.ign.fr (recherche du secteur protégé) : à autoriser dans l'environnement cloud pour le tester hors iPhone ; sinon essai sur l'iPhone en v0.029.

Document réalisé avec la méthode skill-projet-complet, © 2026 Rudolph Nativel.
