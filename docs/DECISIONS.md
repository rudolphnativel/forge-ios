# Décisions

| Date | Décision | Pourquoi |
|---|---|---|
| 2026-12-20 | Nom provisoire « Forge », accent orange atelier, mode clair par défaut | Choix de Rudolph |
| 2026-12-20 | Un seul paquet local `ForgeKit` avec 4 bibliothèques | Plus simple à brancher dans Xcode qu'un paquet par module, mêmes frontières |
| 2026-12-20 | Projet Xcode à dossier synchronisé (format 77) | Ajouter un fichier dans `App/` suffit, pas de conflit de projet |
| 2026-12-20 | Bouchon construit par empilement de contours décalés (loft), sans Manifold pour l'instant | Maillage fermé garanti, rapide, testable sur Linux ; Manifold viendra pour les booléens (clips, cavités ouvertes) |
| 2026-12-20 | Mode Combler v1 : on touche le bord du trou point par point sur le maillage LiDAR, + saisie au pied à coulisse | Le LiDAR seul ne montre pas toujours le trou comme un bord libre ; la photogrammétrie (Object Capture) arrive en phase 1 |
| 2026-12-20 | Mode Réparer (demande de Rudolph) : scan du bord + consigne écrite, l'assistant embarqué règle la pièce | Utilise le modèle Apple gratuit et hors ligne ; la reconstruction de forme complexe passera par le cloud (phase 4) |
| 2026-12-20 | Créer v1 : Foundation Models → fiche technique → pièces paramétriques (bouchons, entretoise, rondelle, cale) ; repli par règles si Apple Intelligence est absent | Gratuit, hors ligne ; Claude + CadQuery en phase 4 pour les pièces libres |
| 2026-12-20 | Aperçu 3D en SceneKit | Rotation et zoom au doigt sans code ; RealityKit reste pour l'AR |
| 2026-12-20 | Miroir/Copier v1 par import de fichier (USDZ, OBJ, STL, PLY) | Le scan complet toutes faces (Object Capture) arrive en phase 1 |
| 2026-12-21 | Photo → 3D v1 sans réseau de neurones : silhouette (Vision) + volume « gonflé » symétrique | Marche hors ligne sur tous les iPhone, sans dépendance ni licence ; SF3D/TripoSR embarqués restent une option à valider |
| 2026-12-21 | Multicolore : 3MF standard avec `basematerials` + OBJ/MTL | Formats lus par Bambu Studio 2.5 (import couleur 3MF), OrcaSlicer et PrusaSlicer |
| 2026-12-22 | Photo → 3D fidèle : TripoSR converti en Core ML (mickeyvanolst/triposr-coreml sur Hugging Face, licence MIT), choix de Rudolph | SF3D demandait ONNX Runtime, dont le paquet Swift officiel a disparu ; Core ML est natif (Neural Engine), sans dépendance ni licence commerciale. Modèle de 840 Mo téléchargé au premier usage et compilé sur l'iPhone, jamais livré dans l'app. Surface extraite par GeometryKit (tétraèdres marchants, testé sur Linux) ; la silhouette reste en repli |
| 2026-12-22 | Jeu vidéo et animation : export glTF binaire (.glb) écrit dans GeometryKit, squelette posé par règles (proportions du corps, pattes repérées près du sol) | Format lu par tous les moteurs de jeu et Blender, sans dépendance ; le squelette automatique suffit pour Mixamo ou un réglage rapide dans Blender |
| 2026-12-27 | Mode Photo → 3D retiré (silhouette, TripoSR, Photo + LiDAR), décision de Rudolph | Une photo ne suffit pas pour une pièce fidèle et le modèle de 840 Mo plantait l'iPhone faute de mémoire. Le scan multi-photos + LiDAR reste dans Copier. Le modèle déjà téléchargé est effacé au lancement |
