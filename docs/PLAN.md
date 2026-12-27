# Plan de réalisation

Le plan complet (étude de marché, design, vente, risques) est le document :
https://claude.ai/artifact/UZdRDbf8966zhXAhCAyntz

## Où on en est

### Phase 0 · Fondations — faite (à valider sur l'iPhone)
- Projet Xcode iOS 26, paquet ForgeKit (GeometryKit, ScanKit, AIKit, DesignSystem), CI GitHub Actions.
- Design clair Liquid Glass, accueil, choix du mode, réglages.

### Phase 1 · Scan et mesure — en partie
- Fait : session ARKit avec maillage LiDAR en direct, relevé de points au toucher, anneau de couverture, aide contextuelle.
- Fait : import USDZ/OBJ/STL/PLY.
- Fait : scan complet toutes faces (Object Capture : tours guidés, retournement de la pièce, reconstruction sur l'iPhone), ouvert dans Miroir ou Copier ; correction d'échelle par une cote mesurée.
- À faire : détection d'une pièce de 2 € pour l'échelle ; outil de mesure entre deux points ; scan photogrammétrique d'un trou pour en extraire le bord automatiquement.

### Phase 2 · Combler — premier jet
- Fait : contour du trou (plan des moindres carrés, lissage), bouchon avec jeu, profondeur, lèvre, chanfrein, version creuse ; correction d'une cote au pied à coulisse ; saisie manuelle ; export STL/3MF/OBJ ; contrôle d'imprimabilité ; 24 tests.
- Fait : aperçu AR du bouchon dans le vrai trou (session du scan partagée, occlusion LiDAR, effet d'emboîtement).
- Fait : bouchon à clipser (bourrelet de retenue selon l'épaisseur de tôle), creux ouvert par-dessous pour fléchir.
- À faire : extraction automatique du bord sur scan photogrammétrique ; fentes de flexion (Manifold).

### Phase 3 · Miroir — premier jet (scan ou import + symétrie + échelle + pions de fixation posés au doigt)
- Fait : relevé du contour de l'emplacement vide, calage de la silhouette du cache retourné (ICP 2D), écart en mm et ajustement de taille.
- Fait : fixations automatiques. Sur l'image de l'emplacement vide, Vision repère trous ronds, vis apparentes et trous rectangulaires (taille réelle par projection sur le plan LiDAR). Règles : trou ≤ 6,5 mm ou vis → fût de vis auto-taraudeuse ; trou rond 6,5–16 mm → clip rond ; trou rectangulaire → clip de la même forme ; le reste est ignoré. Les fixations sont posées au dos de la pièce calée, à valider une par une, face inversable. Pose manuelle au doigt (pion, vis, clip rond, clip rectangulaire).
- À faire : scan du cache encore monté (zone, sans le démonter), plan de symétrie par 3 repères.

### Mode Réparer (ajouté le 2026-12-20)
- Fait : scan du bord + consigne écrite → réglages par l'assistant embarqué.
- À faire : pièce qui suit la surface courbe et reconstruit la partie arrachée (cloud, phase 4).

### Phase 4 · Créer — premier jet embarqué
- Fait : description → fiche technique (Foundation Models ou règles) → pièce paramétrique.
- À faire : service CAO (build123d) + Claude pour les pièces libres, STEP.

### Photo → 3D (ajouté le 2026-12-21, retiré le 2026-12-27)
- Retiré le 2026-12-27 à la demande de Rudolph : une seule photo ne donne pas une vraie pièce, le LiDAR n'y servait presque pas, et le modèle d'IA de 840 Mo saturait la mémoire de l'iPhone. Le scan multi-photos + LiDAR, c'est le mode Copier.
- Fait : détourage du sujet sur l'iPhone (Vision), volume extrapolé à partir de la silhouette (face cachée = reflet arrondi de la face visible), couleurs de la photo, socle, hauteur réglable.
- Fait : méthode « IA fidèle » avec TripoSR embarqué en Core ML (Neural Engine, aucune dépendance) : photo détourée et cadrée 512 × 512, triplan, surface fermée par tétraèdres marchants (GeometryKit), couleur par triangle, boutons Relever/Tourner, modèle de 840 Mo téléchargé au premier usage puis compilé sur l'iPhone, ou importé depuis Fichiers.
- À vérifier sur l'iPhone : temps de calcul, mémoire, sens de la pièce à la sortie du réseau, qualité des couleurs. Si la forme est trop grossière, monter la grille (112 → 160) ; SF3D reste une piste si un moteur fiable existe.

### Impression multicolore (ajouté le 2026-12-21)
- Fait : réduction des couleurs au nombre de filaments (k-moyennes), export 3MF couleurs (matières de base, lu par Bambu Studio 2.5, OrcaSlicer, PrusaSlicer) et OBJ + MTL en ZIP, part de surface par filament.
- À faire : couleurs des scans texturés (Object Capture), pinceau pour repeindre une zone.

### Personne ou animal, décor pour jeu vidéo (ajouté le 2026-12-22)
- Fait : mode « Personne ou animal » : scan en tournant autour (Object Capture) ou scan importé ; usage Imprimer (hauteur, socle, couleurs par filament, 3MF) ou Animer (maillage allégé, squelette posé automatiquement pour une personne ou un animal à quatre pattes, poids des os, export .glb pour Blender, Unity, Unreal, Godot, Mixamo).
- Fait : mode « Décor pour jeu vidéo » : balayage LiDAR d'une pièce ou d'un objet, couleurs tirées des images de la caméra, allègement (léger, moyen, fin), export .glb en mètres.
- Fait (2026-12-22) : squelette avec doigts (5 par main), mâchoire et yeux ; animal avec queue et mâchoire. Animations incluses dans le .glb : repos, marche, salut (personne), repos, marche (animal). Personnages gardés dans l'app (Documents/Personnages) et posés d'un toucher sur le sol d'un décor scanné : une seule scène .glb (décor + personnages animés).
- À faire : plan propre des murs avec RoomPlan, textures (au lieu des couleurs par sommet), plus d'animations (course, saut, attaque), retargeting vers les squelettes standard (Mixamo, Unreal).

### Poupée à partir d'une personne scannée (ajouté le 2026-12-22, demande de Rudolph)
- Idée : à partir du scan d'une personne, fabriquer une poupée imprimable à son image.
- Corps découpé aux articulations repérées par le squelette automatique (cou, épaules, coudes, hanches, genoux) ; chaque morceau est refermé et reçoit une rotule ou un pivot imprimable (boule et logement avec jeu réglable), pour que les membres bougent.
- Cheveux : jamais en mèches. Ils restent une coque pleine collée au crâne, lissée, avec les mèches fines et les pointes qui dépassent fondues dans la masse (épaisseur minimale imprimable, environ 1,2 mm). Option « coiffure en relief » (stries légères) plutôt que des cheveux séparés.
- Réglages : taille de la poupée (par exemple 15, 20 ou 30 cm), proportions réelles ou « poupée » (tête un peu plus grosse), couleurs par filament (peau, cheveux, vêtements).
- Sortie : un fichier par morceau ou une plaque d'impression, avec la liste d'assemblage.
- Fait (v1) : découpe aux 9 articulations, morceaux refermés par un couvercle plan percé d'un logement, chevilles imprimées à part (pivots), cheveux lissés en coque, plaque d'impression multicolore, choix « Poupée » dans « Personne ou animal ».
- À faire : vraies rotules (boule et logement, il faut des opérations booléennes), proportions « poupée » (tête plus grosse), mains et pieds articulés.

### Phases 5 et 6 · Vente, lancement — après validation, compte Apple payant.
