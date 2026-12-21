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
| 2026-12-21 | Photo → 3D fidèle : SF3D (Stability AI) embarqué via ONNX Runtime (`onnxruntime-swift-package-manager`, MIT), choix de Rudolph | Face cachée imaginée par un vrai réseau, hors ligne. Modèle (1,7 Go) téléchargé au premier usage depuis Hugging Face (jc-builds/sf3d-ios) ou importé depuis Fichiers, jamais livré dans l'app. Licence Stability AI Community : gratuite sous 1 M$ de CA, mention « Powered by Stability AI » affichée, inscription chez Stability à faire avant la vente. La surface est extraite par GeometryKit (tétraèdres marchants, testé sur Linux) ; la silhouette reste en repli |
