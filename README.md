# Forge

App iPhone Pro (LiDAR) qui fabrique la pièce imprimable en 3D qui manque : bouchon d'un trou, pièce de réparation réglée par une consigne écrite, jumeau en miroir, copie, ou pièce décrite en français.

## Installer l'app sur ton iPhone (compte Apple gratuit)

1. **Xcode 26** : installe-le depuis l'App Store du Mac, ouvre-le une fois et accepte l'installation des composants iOS.
2. **Ton identifiant Apple dans Xcode** : Xcode › Réglages › Comptes › « + » › Apple ID.
3. **Mode développeur sur l'iPhone** : Réglages › Confidentialité et sécurité › Mode développeur › activer (l'iPhone redémarre).
4. **Récupère le projet** : `git clone https://github.com/rudolphnativel/forge-ios.git`, ou dézippe l'archive fournie.
5. Ouvre `Forge.xcodeproj`. Clique sur le projet « Forge » à gauche › cible « Forge » › onglet **Signing & Capabilities** › **Team** : choisis « Ton nom (Personal Team) ».
   Si Xcode dit que l'identifiant `fr.rudolphnativel.forge` est déjà pris, remplace-le par un autre (par exemple `fr.rudolphnativel.forge2`).
6. Branche l'iPhone au Mac, choisis-le en haut de la fenêtre Xcode, puis appuie sur ▶︎.
7. Au premier lancement, sur l'iPhone : Réglages › Général › VPN et gestion de l'appareil › ton identifiant › **Faire confiance**.

Avec le compte gratuit, l'app expire au bout de **7 jours** : rebranche l'iPhone et appuie à nouveau sur ▶︎.

## Ce qui marche dans cette version (0.1)

- **Combler** : scanne la zone au LiDAR, touche le bord du trou point par point (au moins 5), puis règle le bouchon (jeu, profondeur, lèvre, chanfrein, creux). Ou saisis les cotes au pied à coulisse (bouton règle).
- **Réparer** : comme Combler, avec une consigne écrite (« à ras, bien serré, 5 mm de profondeur ») lue par l'assistant.
- **Miroir / Copier** : importe un scan (USDZ, OBJ, STL, PLY), symétrie gauche/droite, mise à l'échelle.
- **Créer** : décris la pièce (« entretoise ext 12, int 6,2, hauteur 15 »), elle est construite aux cotes.
- **Export** STL, 3MF ou OBJ vers Fichiers, AirDrop ou ton trancheur ; poids estimé et contrôle de maillage fermé.

## Pour les développeurs

Voir `CLAUDE.md` et `docs/`. Tests : `cd Packages/ForgeKit && swift test`.
