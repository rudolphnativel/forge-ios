# Audit du scan LiDAR de Forge (29/12/2026)

Code lu : branche `main` au commit d72ab44 (v0.019.00). Fichiers : ScanKit (FreeScanner, FullCapture, EdgeScanner, SpaceScanner, FixtureDetector, ModelImport), écrans CaptureView, FreeCaptureView, ScanEdgeView, OpeningScanView, GeometryKit (ScanCoverage, ScanConfidence).
Aucun de ces écrans n'a pu être essayé depuis le cloud : ce qui suit vient de la lecture du code, du fichier STL du bol et des deux photos du client. Chaque défaut dit s'il est **sûr** (lu dans le code) ou **à vérifier sur l'iPhone**.

## 1. Ce que le client a vécu
- Fichier « Copier piece.stl » : bloc fermé de 95 × 55 × 89 mm, 6 244 triangles, 81 cm³. Un bol creux de cette taille ferait environ 10 cm³ de matière : le creux est bouché, pas de rebord ni de bec. La pièce est couchée (le bol fait environ 95 de large pour 55 de haut ; dans le fichier la hauteur est 89).
- Objet : bol en plastique dépoli translucide, posé sur un capot d'ordinateur noir, sous un éclairage de cuisine. C'est le pire cas pour un scan optique : le laser du LiDAR traverse la paroi, les photos voient le fond à travers, le noir absorbe et reflète.
- Ses mots : « quelques petits points », « il me demande de tourner dans le même sens », « à aucun moment il demande une photo de dessus », « scan auto en superficiel », « sans déduction par photo », « le tout recalculé par une IA ».

## 2. Les quatre scans de l'app, et ce qui s'y passe vraiment

| Scan | Où | Ce qu'il fait | Rôle réel du LiDAR |
|---|---|---|---|
| Scan guidé (Copier, Miroir, personne) | FullCapture + écran d'Apple | Tours imposés, photos automatiques, recalcul par photos sur l'iPhone | Échelle et profondeur dans chaque photo ; invisible à l'écran |
| Scan libre (Copier, Miroir), v0.019 | FreeScanner | Maillage de la pièce en fil de fer, dôme de 37 points, photo + profondeur à chaque angle, recalcul par photos | Fil de fer affiché, masque de l'objet, profondeur jointe aux photos |
| Relevé de bord (Combler, Réparer, emplacement vide du Miroir) | EdgeScanner | On touche le bord point par point ; chaque toucher donne un point 3D | Maillage puis carte de profondeur sous le doigt |
| Décor / salle | SpaceScanner, RoomPlan | Maillage de la salle + couleurs | Tout le relevé |

## 3. Défauts trouvés, du plus grave au moins grave

### A. Le résultat est faux ou vide

A1. **Le fil de fer affiché n'est pas à l'échelle d'un petit objet** (sûr). Le scan libre affiche le maillage de salle d'ARKit (option de débogage `showSceneUnderstanding`). Ce maillage a des mailles de 1 à 3 cm et lisse tout : un bol de 9 cm y fait une bosse de quelques dizaines de triangles, noyée dans le maillage de toute la table et de la cuisine, en couleurs aléatoires. Le client voit des lignes, mais pas « sa pièce qui se dessine ». Ce maillage ne sert à rien dans le résultat final.

A2. **Aucun modèle n'est construit à partir du LiDAR** (sûr). La pièce finale vient uniquement du recalcul par photos d'Apple. Si les photos ne se relient pas (objet uni, translucide, brillant), le résultat est un bloc ou un échec, et les centaines de cartes de profondeur enregistrées ne sont pas utilisées pour construire quoi que ce soit. Le « repli LiDAR » prévu en v0.020 n'existe pas.

A3. **Le sol de l'objet peut être placé au mauvais endroit** (sûr dans le code, effet à vérifier). Quand le client touche l'objet, le code cherche un plan horizontal détecté sous le point. Sur un capot noir brillant, ARKit ne détecte souvent aucun plan : le « sol » devient alors la hauteur du point touché, c'est-à-dire le bord ou le flanc du bol. Tout ce qui est en dessous est exclu du masque : l'objet est coupé, ou toutes les photos sont refusées (« Garde l'objet au centre de l'écran »).

A4. **Le masque de l'objet abîme les photos** (sûr dans le code). Le masque est calculé sur la carte de profondeur (256 × 192 points) puis agrandi par gros pavés jusqu'à la taille de la photo. Bords en escalier de 7 à 8 pixels, rebords fins rognés. Pire : sur un objet translucide ou noir, le LiDAR ne renvoie pas de profondeur fiable, donc le masque a des trous exactement là où est l'objet. Le recalcul reçoit l'ordre d'ignorer l'objet.

A5. **Photos de qualité vidéo** (sûr). Le scan libre enregistre l'image vidéo d'ARKit (1920 × 1440, compressée en JPEG sans les informations de prise de vue), alors que le scan guidé d'Apple prend de vraies photos de 12 à 48 Mpx avec leurs réglages. Aucune photo floue n'est rejetée (seule la vitesse de déplacement est surveillée, 24 cm/s tolérés), l'exposition et la mise au point bougent d'une photo à l'autre. C'est la première cause de « scan superficiel ».

A6. **Sens de la gravité non vérifié** (à vérifier sur l'iPhone). La gravité jointe à chaque photo est recalculée à la main avec une permutation d'axes écrite sans appareil pour l'essayer. Si elle est fausse, la pièce sort penchée ou couchée, et le recalcul relie moins bien les photos.

A7. **La pièce sort couchée** (constaté sur le STL du 28/12 ; corrigé en v0.018 pour le scan guidé, jamais vérifié pour le scan libre).

A8. **Niveau de détail du recalcul laissé par défaut** (sûr). La demande de modèle ne précise aucun niveau de détail : l'iPhone prend le plus bas. À vérifier dans la documentation d'Apple pour iOS 26 : quels niveaux sont permis sur iPhone Pro.

A9. **Le dessous n'est jamais vu en scan libre** (sûr). Pas de « j'ai retourné l'objet ». Le fond est inventé par le recalcul.

### B. Le guidage ne dit pas la vérité

B1. **La couverture compte la position de l'iPhone, pas ce qui a été vu** (sûr). Une case du dôme s'allume dès que l'iPhone s'y trouve, même si l'intérieur du bol est resté dans l'ombre ou si la profondeur n'a rien renvoyé. 100 % de couverture ne garantit rien sur l'objet.

B2. **On peut terminer avec 20 photos**, sans que le dessus soit vu (sûr). Le bouton « Terminer » est seulement un peu plus pâle.

B3. **Aucune détection de l'objet difficile en scan libre** (sûr). L'alerte « objet sans motif » n'existe que dans le scan guidé d'Apple. Le scan libre ne sait pas dire « le LiDAR ne voit pas cet objet » alors qu'il a tout pour le mesurer (part de points de profondeur valides sur l'objet, confiance de la profondeur).

B4. **Pas de note de fin, pas de reprise** (sûr). Après le recalcul : « Objet scanné », même si c'est un bloc. Un échec propose seulement « Recommencer » : toutes les photos sont perdues, alors qu'elles sont sur le disque et qu'on pourrait relancer ou compléter.

B5. **Réglage de la taille avant de voir l'objet** (sûr). Un curseur « taille de l'objet » en centimètres, à deviner, alors que le LiDAR peut mesurer l'objet touché et proposer la boîte tout seul.

### C. Performance et robustesse

C1. **Tout le travail de capture est sur le fil de l'écran** (sûr) : lecture de la profondeur, calcul du masque, compression JPEG, trois écritures sur disque, quatre fois par seconde. L'image saccade pendant qu'on tourne, ce qui dégrade aussi le suivi.

C2. **Aucune gestion des interruptions** en scan libre (sûr) : appel, verrouillage, passage en arrière-plan pendant le recalcul de plusieurs minutes. Le scan guidé a des points de reprise, pas le scan libre.

C3. **Les dossiers de capture ne sont jamais effacés** (sûr) : chaque scan laisse 100 à 300 Mo dans Documents/Captures (visible dans Fichiers). La spécification demande « photos brutes effacées après réussite » (F-11).

C4. **Mémoire et chauffe** (à vérifier) : pas de surveillance de la température ni de la mémoire pendant le recalcul ; chaque photo relue recrée un contexte d'image.

C5. **Points du dôme** : 37 petites sphères blanches de 4 mm, peu visibles sur un fond clair (« quelques petits points », dit le client).

### D. Relevé de bord (Combler, Réparer, Miroir)

D1. **Précision physique** : le LiDAR de l'iPhone donne la profondeur à quelques millimètres près et ne voit rien à moins de 20 cm ; un toucher du doigt ajoute 2 à 5 mm d'erreur. Un bouchon demande 0,2 mm. Le relevé donne une forme, jamais une cote : la spécification le dit déjà (F-05, F-06), l'écran pas assez.
D2. **Le bord n'est pas cherché** (sûr) : c'est l'utilisateur qui touche 6 points ou plus. Le LiDAR et la photo pourraient trouver le bord du trou tout seuls (saut de profondeur, contour sombre) et proposer le contour à valider.
D3. **Pas d'aimant sur le bord** : le point est posé là où le doigt tombe, pas sur l'arête la plus proche.
D4. **Ligne d'état technique à l'écran** (« LiDAR oui · suivi normal · 12 zones · 3000 faces ») : utile pour nous, du jargon pour le client.
D5. **Repères différents selon les scans** : le relevé de bord garde le repère d'ARKit (y en haut), le scan libre passe en z en haut. Source d'erreurs dès qu'on voudra les combiner (Miroir : pièce scannée calée sur l'emplacement relevé).

### E. Ce qui marche et qu'on garde
- Le scan guidé d'Apple pour les objets faciles (mats, avec du motif) : c'est le recalcul le plus fiable aujourd'hui.
- La fiche de conseils avant le scan, le tour par le dessus demandé, l'alerte « objet sans motif » (v0.018).
- Le calcul de couverture (ScanCoverage) et ses tests, à enrichir.
- Le journal lisible dans Fichiers (ForgeLog) : seul moyen de comprendre un essai raté à distance.
- Le toucher de bord à trois niveaux (maillage, profondeur, plan estimé).

## 4. Limites physiques à dire franchement
- LiDAR de l'iPhone : carte de 256 × 192 points, 60 images par seconde, précision de l'ordre de 1 % de la distance (2 à 5 mm à 30 cm), aveugle sous 20 cm environ. Il ne voit ni le transparent, ni le translucide, ni le noir mat profond, ni le miroir.
- Photos : il leur faut du motif (grain, rayures, texte) et un objet mat.
- Donc : un bol translucide sur un capot noir ne se scannera jamais tel quel, avec aucune app. Avec du talc ou un spray mat et une feuille de journal dessous, il se scanne.
- Une « IA » ne recrée pas aux cotes ce que ni le laser ni les photos n'ont vu. Ce qu'elle peut faire : reconnaître la forme (« c'est un bol rond à bec ») et laisser le moteur géométrique la reconstruire régulière à partir des cotes relevées, ce qui est la règle de Forge.

## 5. Pistes techniques (pour le plan, pas pour le client)
1. **Fusion de profondeur maison** : accumuler les cartes de profondeur LiDAR (avec leur confiance et la position de l'iPhone) dans une grille de petits cubes de 2 mm limitée à la boîte de l'objet (20 cm → 1 million de cubes), et en tirer une surface. Donne à la fois : le maillage fin affiché en direct sur l'objet (ce que le client demande), la vraie couverture (quelle surface a été vue, sous quels angles), le repli « LiDAR seul » quand les photos échouent, et un masque propre. Calcul en pur Swift dans GeometryKit, testable sur Linux avec des cartes de profondeur synthétiques (bol, cube, cylindre) ; accélération possible plus tard.
2. **Vraies photos** : format vidéo haute résolution d'ARKit et capture d'images haute résolution à la demande, netteté mesurée, exposition et mise au point figées après la désignation, informations de prise de vue jointes.
3. **Masque** : par la boîte 3D projetée dans la photo (et la surface fusionnée), plus de masque par pavés ; ou pas de masque et une boîte de recalcul.
4. **Sol** : plan de la table trouvé dans la profondeur (ajustement robuste) et non par la détection de plans.
5. **Niveau de détail et boîte** du recalcul réglés ; recalcul relançable sur les photos gardées.
6. **Note du scan** : comparer le modèle recalculé à la surface LiDAR fusionnée (écart moyen, zones jamais vues) → note sur 100 et zones faibles montrées sur la pièce.
7. **Forme reconnue** : pièce ronde (axe + profil), boîte, plaque : reconstruite régulière par GeometryKit aux cotes relevées, paroi mesurée par le client.
8. **Banc d'essai** : enregistrer un scan complet (photos, profondeurs, positions) dans un fichier rejouable, pour refaire le calcul sur Mac ou dans les tests sans refaire le scan. Aujourd'hui, chaque essai coûte un aller-retour avec le client.
9. **Bord automatique** (Combler) : contour du trou proposé à partir du saut de profondeur et de la photo, points aimantés sur l'arête.
