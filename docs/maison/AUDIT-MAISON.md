# Audit du 29/12 : scan de maison, pièce qui chauffe, dossier de mairie
Lu sur main (85c42f8). Rien modifié.

## A. Scan d'une pièce (objet), libre ou guidé : « elle est chaude tout le temps »
Lecture retenue : l'iPhone chauffe pendant tout le scan (autre lecture possible : le filet reste rouge ; à confirmer).
Causes probables dans le code (ScanKit/FreeScanner.swift, GeometryKit/DepthFusion.swift) :
1. Toutes les 0,5 s, la fusion recalcule la surface ENTIÈRE (grille jusqu'à 90³ = 729 000 cases, en Double, sur le processeur) puis RealityKit reconstruit tout le filet affiché.
2. ARKit tourne avec la reconstruction de la salle (`sceneReconstruction = .mesh`) alors que ce filet n'est plus affiché ni utilisé : travail inutile en continu.
3. Deux profondeurs demandées à la fois (`sceneDepth` + `smoothedSceneDepth`), capteurs de mouvement à 30 Hz.
4. Chaque prise écrit l'image pleine résolution + la profondeur sur le disque.
5. La chaleur n'est surveillée qu'à l'état « critique » : rien ne ralentit à l'état « sérieux », donc le téléphone chauffe jusqu'à la coupure.
Pistes : une seule profondeur ; pas de maillage de salle ; mise à jour du filet seulement dans les cases touchées par la dernière prise ; cadence qui baisse quand l'iPhone chauffe ; prises espacées ; mesure de la chaleur dans le journal de l'essai gardé (F-68).

## B. Maison
Code : App/Views/House/*, GeometryKit/Building.swift, Permit.swift.
1. **On ne peut pas revoir le scan en 3D.** Le relevé d'Apple (CapturedRoom : murs, portes, fenêtres, ouvertures, objets, sols) est jeté ; seul un contour vu de dessus est gardé. Or CapturedRoom s'enregistre (Codable) et s'exporte en 3D (USDZ) : on peut le garder et le revoir.
2. **Les salles ne sont pas à leur place.** Chaque salle relevée a sa propre origine ; l'app la pose « à droite » des précédentes. Le plan assemblé est donc faux dès deux salles. Apple sait relever plusieurs salles dans le même repère (session continue, puis StructureBuilder qui fusionne, iOS 17+).
3. **Salles en L faussées** : le contour est l'enveloppe convexe des murs ; un L devient un rectangle, la surface est surestimée, les renfoncements disparaissent.
4. **Épaisseur des murs** : une seule valeur pour toute la maison, de 5 à 60 cm. Ses murs extérieurs font près d'1 m, ses cloisons 10 cm : impossible à décrire. Le relevé d'Apple ne voit que les faces intérieures ; l'épaisseur se déduit entre deux salles relevées dans le même repère, au fond d'une embrasure de fenêtre ou de porte, ou de la mesure extérieure.
5. **Fenêtre oubliée** : dans un mur d'1 m, la fenêtre est au fond d'une embrasure profonde ; la détection d'Apple cherche les fenêtres dans le plan du mur et peut la rater ou la classer en « ouverture ». Le code ignore les ouvertures (`openings`). Aucun moyen d'ajouter une fenêtre à la main.
6. **Meubles hauts, cheminée, insert, radiateur, étagère encastrée** : le code ignore tous les objets trouvés par Apple (`objects`). La liste d'Apple contient cheminée, poêle, rangement (armoires), escalier, etc. ; elle ne contient ni radiateur ni niche encastrée. Un corps de cheminée qui avance peut être lu comme des bouts de mur.
7. **Gérer une salle** : renommer et supprimer existent (glisser vers la gauche, peu visible) ; pas de « Relever à nouveau », pas de fiche de salle, pas de vue 3D.
8. **Toute la maison d'un coup** : seul « Relever une salle » existe. Pas de relevé continu d'un niveau, pas de lien entre niveaux (Apple donne un numéro d'étage `story` par salle).
9. **Extérieur** : ni relevé des façades, ni photos. Or le dossier demande des photos de près et de loin (DPC7/DPC8, PCMI7/PCMI8), une insertion « avant/après » (DPC6/PCMI6), des façades (DPC4/PCMI5), et l'endroit d'où chaque photo est prise reporté sur le plan.
10. **Seuils du dossier** (Permit.swift) : un seul chiffre « surface créée ». La loi regarde surface de plancher ET emprise au sol : un garage ou un porche ne crée presque pas de surface de plancher mais crée de l'emprise. Les travaux sans surface (nouvelle fenêtre, ravalement, changement de façade) demandent aussi une déclaration préalable : pas prévu.

## C. Règles vérifiées sur le web le 29/12/2026
- Architecte obligatoire pour un particulier au-delà de **150 m² de surface de plancher** après travaux (et si la maison dépasse déjà 150 m² et que le projet demande un permis). Jamais obligatoire pour une déclaration préalable. Source : service-public.gouv.fr/particuliers/vosdroits/f20568, « vérifié le 07 septembre 2026 ».
- Le seuil était de 170 m² jusqu'au 1er mars 2017 (de mémoire, à revérifier dans les textes). **Aucun seuil de 124 m² trouvé.**
- Extension : rien sous 5 m² ; déclaration préalable de 5 à 20 m² (jusqu'à 40 m² en zone urbaine d'un PLU) ; permis au-delà, ou entre 20 et 40 m² si le total dépasse 150 m². Seuils en surface de plancher OU emprise au sol. Source : construires.fr (synthèse R421, 2026), à confronter à Légifrance.
- Délais : DP 1 mois, PC maison 2 mois (plus en secteur des Bâtiments de France). Loi du 26/11/2025 : recours des tiers encadrés (dossiers déposés depuis le 01/01/2026).
