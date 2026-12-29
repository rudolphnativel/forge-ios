# Cycle 3, tour 1 — Contradicteur : ce qui fera échouer le chantier « scan fiable et rapide »

Sources : audit, fiches C1 à C17, idées I1 à I12, code de ScanKit, documentation et forum d'Apple lus le 29/12. « Sérieux » = bloque le parcours principal ou trompe sur une cote.

## 1. Faits vérifiés chez Apple
- **Un seul niveau de détail sur iPhone** : « On iOS, only one detail level – .reduced – is currently supported » (moins de 50 000 triangles). Les niveaux plus fins demandent un Mac.
- **Dans le scan libre, le laser n'aide presque pas le recalcul.** Réponse d'un ingénieur d'Apple sur le forum : la profondeur jointe à une photo qu'on fournit soi-même sert à l'échelle, pas à la forme ; on ne peut fournir ni nuage de points ni position de l'appareil. Seul l'écran de capture d'Apple (scan guidé) ramasse le nuage laser qui aide sur les objets sans motif.
- **Objets à éviter selon Apple** : brillants, transparents, très fins. Retourner un objet sans motif est « difficile » à recoller.
- **Photo haute résolution pendant l'ARKit** : possible ; la profondeur arrive avec les réglages par défaut ; les réglages personnalisés sont en partie refusés.
- **Non vérifié** : taille de ces photos, cadence possible, précision chiffrée du laser, mémoire et durée du recalcul avec des photos de 12 Mpx, recalcul en arrière-plan, déclenchement par les boutons de volume.

## 2. Objections sérieuses

**S1. « Photos et laser réunis » (C9) n'existe pas dans le scan libre.** Code vérifié : FreeScanner fournit ses propres photos, donc perd l'aide laser d'Apple. Il est par construction plus faible que le scan guidé sur un objet uni, alors que C16 en fait le scan unique. Solution : deux voies dites clairement. Voie A, le filet maison (laser seul, « Forme seulement »). Voie B, le recalcul par photos, où la capture d'Apple reste la meilleure entrée pour un objet uni. Ne pas reléguer le scan guidé avant comparaison sur les mêmes objets.

**S2. « Niveau de détail au plus haut » (A8, C9) ne rapportera rien** : il n'y en a qu'un. Le gain viendra des photos nettes, du masque et de la forme régulière. Un rendu plus fin exige un Mac, ce qui contredit « tout sur l'iPhone » : à dire au client.

**S3. Le filet à 2 mm promet plus que le laser ne donne.** Bruit de 2 à 5 mm, bords baveux, profondeur en partie devinée à partir de l'image (de mémoire). Paroi, rebord et bec ne sortiront pas ; le creux d'un bol de 9 cm, probablement, en arrondi. La dérive de position sur un tour peut doubler la surface. Solution : écrire « forme à 3 mm près environ, jamais une cote » ; critère de C4 réduit à « on reconnaît un creux » ; cubes de 3 à 4 mm d'abord.

**S4. Sans iPhone, la fusion passera les tests sur des données inventées et pourra rater sur le réel.** Le Concepteur place C17 (essai rejouable) en fin de chaîne. C'est l'inverse : sans enregistrement réel, chaque réglage coûte un week-end. Solution : C17 en premier, avec profondeur, confiance, positions, état du suivi, photos.

**S5. Le verdict de C2 / I2 peut mentir.** Sur du translucide, le laser renvoie parfois une profondeur plausible mais fausse, avec une confiance « haute ». Aucun seuil ne se fixe sans mesures réelles. Solution : première version prudente (hauteur mesurée au-dessus de la table, part de points valides), jamais bloquante ; seuils réglés sur les essais enregistrés.

**S6. Recollage après retournement ou « Compléter » (C7, C11).** Une pièce ronde n'a pas de repère en rotation ; avec 3 mm de bruit, le recalage glisse. Solution : essai avant promesse ; le repli existe (fond marqué « non vu »). C7 n'est pas « indispensable » tant que l'essai manque.

**S7. Pannes (C12).** « Le recalcul continue » en arrière-plan : non promettable (non vérifié précisément). « Filet intact après un appel » suppose que l'ARKit retrouve sa position, sans garantie. Le scan libre ne gère aujourd'hui ni interruption ni chaleur. Solution : promettre « rien n'est perdu, tu reprends ou tu ajoutes un tour ».

**S8. Table noire (C3).** Le laser ne renvoie rien sur le capot noir : chercher le plan dans la profondeur échouera aussi. Solution : la feuille imprimée dessous devient le conseil par défaut ; elle aide le sol, le suivi et les photos.

**S9. Rangement contre diagnostic.** C13 efface les prises, C9 les garde pour relancer, C17 en a besoin. Solution : rien n'est effacé avant la note validée ; « Envoyer cet essai » proposé avant l'effacement.

**S10. I9 et I12 peuvent tromper sur une cote.** « Bon pour emboîter » ne vient jamais du scan seul (3 mm contre 0,2 mm). « Ça dépasse d'un millimètre » en réalité augmentée est faux : l'image flotte de plusieurs millimètres. Solution : étiquette liée à une cote mesurée ; essayage présenté comme un aperçu.

## 3. Vie privée et stockage (non sérieux, à régler)
- Les photos montrent la cuisine, l'ordinateur, des papiers, parfois un reflet. Le dossier est visible dans Fichiers et pris dans les sauvegardes de l'iPhone. Solution : l'exclure des sauvegardes, aucune position GPS, nettoyage dans les réglages.
- « Envoyer cet essai » : rien ne part seul. Montrer avant : nombre de photos, poids, vignettes, option « flouter hors de la boîte ». 100 à 300 Mo ne passent pas par courriel.
- Le développeur est une IA dans le cloud : le client choisit où il dépose (question 1).

## 4. Téléphone, une main, gants (non sérieux, sauf le dernier point)
- Texte sur l'image de la caméra : plaque de verre derrière, un seul message à la fois, 17 points au moins.
- Poignées (C3) et points de bord (C14) : 44 points au moins, 60 en mode gants. Avec de vrais gants l'écran ne répond pas : boutons de volume, à essayer.
- I3 : le bouton silencieux coupe les sons ; une vibration brève double toujours le son.
- Le laser est aveugle sous 20 cm : au-dessus du bol, lever l'iPhone à 30 cm. À dessiner dans C1, sinon le passage « dedans » échoue.

## 5. Idées de l'Inventeur

| Idée | Surprise | Verdict |
|---|---|---|
| I1 coin palpeur | surprenante : jamais dans une app de scan | à essayer d'abord |
| I2 feu vert | surprenante : ailleurs l'alerte vient pendant le tour | faisable, seuils à régler |
| I3 à l'oreille | surprenante | faisable |
| I4 place vide | surprenante | à essayer d'abord |
| I5 ordonnance | surprenante | à essayer, après I6 |
| I6 l'app devine | surprenante | à essayer ; testable sans iPhone |
| I7 attente utile | surprenante | faisable |
| I8 image fantôme | courante : méthode connue pour retrouver sa position | faisable |
| I9 zone qui touche | surprenante | faisable, avec S10 |
| I10 symétrie | surprenante | faisable ; testable sans iPhone |
| I11 canette | courante : objet étalon | à essayer, autre objet |
| I12 essayage | courante : ARPartPreview existe déjà | faisable comme aperçu |

Il reste **9 surprenantes** : 5 faisables (I2, I3, I7, I9, I10), 4 à essayer (I1, I4, I5, I6), aucune à écarter.

**I1, la dérive.** Le suivi regarde le décor. Quand le coin touche l'objet, la caméra est collée à une surface proche et floue : le suivi faiblit au pire moment. Erreur attendue : plusieurs millimètres sur 9 cm. La coque ajoute 1 à 3 mm inconnus. Une règle fait mieux. Sérieux si l'écran affiche « 91 mm » comme une cote. Solution : essai sur une règle de 100 mm, dix fois ; au-delà de 2 mm d'écart, étiquette « environ ».

**I4, le transparent.** Comparer au décor vide ne marche que pour la feuille à plat, recalculée sous chaque angle. On obtient l'**extérieur** de l'objet ; le creux reste invisible (bol plein). Dépoli : sans doute. Verre clair : le journal reste lisible à travers, contour troué, et l'ombre compte comme objet. Utile avec C15 (profil extérieur + paroi tapée). Ne pas promettre le verre clair.

**I10** mesure une erreur minimale : écrire « au moins 1,8 mm ». **I11** : une canette est brillante, le pire objet selon Apple ; prendre un objet mat à motif (brique de lait).

## 6. Ordre de livraison le plus sûr
1. **Version « honnête », sûre sans iPhone** : fil de fer de salle retiré ; « Terminer » bloqué sans passage au-dessus ; note « Raté : creux bouché » ; photos gardées et « Relancer » ; conseil feuille + talc ; taille mesurée au toucher ; calcul hors du fil de l'écran ; **enregistreur d'essai (C17)**.
2. **Filet simple** : points laser gardés dans la boîte, reliés, gris puis orange, avec la vraie part vue (C4, C6, C8). Plus robuste qu'une surface fine ; le client voit sa pièce se dessiner.
3. En parallèle, sans iPhone : forme régulière (C15, I6, I10) dans GeometryKit, avec tests.
4. Après retour des enregistrements : surface fine, feu vert réglé, sons, photos haute résolution.
5. Ensuite : bord proposé (C14), retournement et complément, I1, I4.

**Essais avant de promettre** (un week-end, avec la version 1) : trois objets enregistrés (tasse mate, bol talqué sur journal, bol nu) ; sens de la gravité ; cadence et chauffe des photos haute résolution ; mémoire du recalcul ; reprise après un appel ; dérive sur un tour ; I1 sur une règle.

## 7. Questions au client
1. Acceptes-tu un essai enregistré de 15 minutes sur trois objets, et où veux-tu déposer le fichier (environ 300 Mo, ta cuisine y est visible) ?
2. Le scan donnera une forme à 3 mm près environ ; les cotes d'emboîtement viendront d'une règle ou d'un pied à coulisse. En as-tu un, et cela te convient-il ?
3. Scannes-tu parfois avec des gants ou une main prise, et le son est-il allumé à l'atelier ?
