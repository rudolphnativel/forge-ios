# Spécification : Forge
État : validée par le client le 27/12/2026 (il a demandé d'avancer sans l'attendre : journée type 1 à 8 acceptée telle quelle, questions ouvertes tranchées par les recommandations et notées en hypothèses)

## 1. Résumé
Forge est une app iPhone (modèles avec LiDAR) qui fabrique des pièces à imprimer en 3D : bouchon d'un trou, cache arraché refait en miroir, copie d'un objet, pièce décrite en français, pièce ajoutée à un objet (bouchon de bouteille, pince, carénage).
Elle relève aussi une maison pour en tirer des plans cotés, une maquette imprimable et les documents du dossier de mairie. Elle garde ses loisirs : figurine, poupée articulée, personnage animé, décor de jeu vidéo.
Pour qui : le client d'abord, puis bricoleurs, garagistes, carrossiers et artisans, par abonnement.
Ce qui la rend différente : l'IA remplit une fiche et le moteur construit aux cotes ; l'app dit honnêtement ce que vaut son scan ; et elle ne s'arrête pas au fichier : elle demande « ça rentre ? » et corrige jusqu'à ce que la pièce s'emboîte.

Idées signature (validées par le client le 27/12) :
- **S1** Boucle « ça rentre ? » et le feutre (F-17, F-18)
- **S2** Scan honnête, et le scan raté qui devient un plan de mesure (F-05, F-06)
- **S3** Ajouter quelque chose à un objet (F-13, F-14)
- **S4** Carnet du véhicule (F-26)
- **S5** Maison : relevé, plans, maquette (F-29 à F-32)

## 2. Problème, objectifs et signes de réussite
**Problème.** Une petite pièce manque ou casse (cache, bouchon, clip). Elle n'est plus vendue, ou il faut attendre. La dessiner demande de savoir faire de la 3D ; la scanner avec un téléphone donne une forme, pas une cote juste ; et l'on imprime trois heures pour une pièce qui ne rentre pas.

**Objectifs.**
1. Que la pièce rentre (premier chantier choisi par le client).
2. Que le scan marche sur l'iPhone dans Combler, Réparer, Miroir et Copier.
3. Ajouter une pièce à un objet existant.
4. Relever une maison et en tirer plans, maquette et documents du dossier, relus par l'utilisateur ou un professionnel.
5. Préparer la vente : comptes, abonnement, console d'administration du client.

**Signes de réussite.**
- Sur 10 trous de 15 à 80 mm sur surface plate, 8 bouchons s'emboîtent au premier essai (après la plaque test de l'imprimante).
- 70 % des pièces déclarées « Pile » au plus tard au 2e essai.
- Miroir et Copier vont au bout sur 3 objets réels sur 3 avec l'iPhone du client.
- Une maison relevée sur 2 niveaux donne un plan coté dont les cotes confirmées sont toutes en noir.
- Aucun envoi vers l'IA en ligne sans accord affiché.

**Vente ou adoption.**
- Qui paie : bricoleurs avec imprimante (Pro), passionnés d'auto ancienne, camping-car, moto (Pro annuel), garagistes et carrossiers (Atelier), artisans (Pro ou Atelier). Dentaire écarté.
- Prix : Gratuit ; Pro 7,99 €/mois ou 59,99 €/an ; Atelier 24,99 €/mois par poste. Le bâtiment est compris dans Pro (décision du client). Paiement par l'App Store.
- Ce qui reste par vente (hypothèse : TVA 20 %, commission Apple 15 %) : Pro mensuel environ 5,66 €, Pro annuel environ 42,49 €, Atelier environ 17,70 €.
- Coût par mois au départ (hypothèse) : service en ligne sur l'offre Hostinger du client, supposé sans surcoût ; DeepSeek quelques centimes pour le client seul, budget plafonné à 20 $. Total de départ : presque nul. Le compte Apple payant (environ 8 € par mois, 99 $ par an) n'est acheté qu'avant la publication, après des tests concluants. Après le lancement : de l'ordre de 200 à 400 $ par mois de DeepSeek pour 1 000 abonnés au maximum de leur quota (hypothèse).
- Seuil : après publication, 4 abonnements Pro annuels couvrent les frais fixes ; environ 235 Pro mensuels pour dégager 1 000 € par mois.
- Premiers clients : avant le compte payant, 10 personnes rencontrées en vrai, sur l'iPhone du client (proches avec imprimante, carrossier et garagiste du quartier, club d'auto ancienne, fablab, atelier de réparation bénévole). Feu vert (hypothèse) : 5 sur 10 paient un objet imprimé, 2 s'engagent sur Pro ou Atelier.
- Lancement : tests concluants, puis achat du compte Apple payant, essai à distance par 20 à 50 personnes pendant 3 semaines, publication en France, une courte vidéo « avant / après » par semaine.
- Mesures : part des pièces déclarées « Pile » (la plus importante, visé 70 %) ; part des nouveaux qui exportent une pièce en moins de 24 h (visé 30 %) ; part des téléchargements qui paient à 30 jours (visé 2 %).

## 3. Utilisateurs et droits
| Qui | Ce qu'il peut faire |
|---|---|
| Le client (propriétaire) | Tout dans l'app ; seul compte de la console ; seul utilisateur de l'IA en ligne avant la vente |
| Utilisateur gratuit, sans compte | Tout le cœur objet (Combler, Réparer, Miroir, Copier, Créer, Ajouter, carnet du véhicule) et les loisirs, en local, avec exports ; boucle « ça rentre ? » et retouches toujours gratuites ; premier objet ajusté offert ; projets et sauvegarde (hypothèse) |
| Utilisateur avec compte (e-mail validé) | Comme le gratuit ; le compte sert à l'abonnement et à l'IA en ligne ; il peut le supprimer |
| Abonné Pro | En plus : IA en ligne (quota mensuel), bâtiment complet |
| Poste Atelier | Comme Pro, plus carnets par client et aide prioritaire ; un poste = un compte Apple |
| Personne scannée (tiers) | Donne son accord avant le scan (parents pour un enfant) |
| Professionnel relecteur (tiers, hors app) | Relit et valide les plans du bâtiment si l'utilisateur le lui demande |

## 4. Carte de l'application
| Partie | Décrite ou exclue | Fonctionnalités |
|---|---|---|
| Découverte et premier usage | décrite | F-01, F-02, F-03 |
| Cœur du service : scan | décrite ; réparation du scan = dépendance externe X-SCAN | F-04, F-05, F-06, F-07 |
| Cœur du service : Combler, Réparer, Miroir, Copier, Créer | décrite | F-08, F-09, F-10, F-11, F-12 |
| Cœur du service : Ajouter à un objet | décrite | F-13, F-14, F-15 |
| Cœur du service : boucle « ça rentre ? » et impression | décrite | F-16 à F-25 |
| Cœur du service : carnet du véhicule | décrite | F-26 |
| Cœur du service : IA locale et IA en ligne | décrite | F-27, F-28 |
| Bâtiment (relevé, plans, maquette, extension, maison neuve, terrain, documents du dossier) | décrite | F-29 à F-34, F-52, F-53 |
| Loisirs (personne ou animal, poupée, décor de jeu vidéo) | décrite ; Photo vers 3D exclu (refusé) | F-35, F-36, F-37 |
| Contenus et données (projets, versions, sauvegarde) | décrite | F-38, F-39 |
| Comptes, profils et droits | décrite | F-41 (et Mon atelier F-16) |
| Recherche et navigation | décrite | F-40 |
| Tunnel de vente, prix, paiement, factures | décrite (factures et reçus faits par Apple) | F-42 |
| Après-vente | décrite (remboursement géré par Apple ; pas de colis) | F-43 |
| Messages et notifications | décrite | F-44 |
| Page de vente, premiers clients, lancement, fidélisation | décrite ; site web public exclu (refusé) | F-45 |
| Administration et statistiques (console du client sur Hostinger) | décrite | F-51, F-46, F-47 |
| Services extérieurs (DeepSeek, envoi de mails du client, cadastre, règlement de la commune) | décrite | F-51, F-28, F-41, F-44, F-53 |
| Sécurité et sauvegardes | décrite | F-39, F-48 |
| Obligations légales et droits des tiers | décrite | F-49 |
| Affichage sur téléphone | décrite ; iPad, ordinateur et montre exclus | F-50 |

## 5. Parcours principaux

### P1. Premier usage
1. Page de bienvenue unique : « Forge fabrique la pièce qui manque, aux cotes que tu valides. » Boutons « Commencer » et « Essayer avec un exemple ».
2. L'exemple ouvre un bouchon de 22 mm déjà relevé : réglages, aperçu, export, en moins d'une minute.
3. Accueil « Mes projets » vide, gros bouton « Fabriquer » en bas.
4. « Fabriquer » : 6 cartes d'intention (F-01).
5. Premier scan : autorisation caméra expliquée, consigne animée de 3 secondes.
6. Après le premier export : « Tu as une imprimante 3D ? » → Mon atelier → plaque test (F-16).

### P2. Boucher un trou jusqu'à ce que ça rentre (parcours principal)
1. Fabriquer → « Il manque quelque chose » → « Un trou à boucher ».
2. Scan du bord : lampe, consignes de distance, toucher le bord (ou bord proposé à corriger).
3. Indicateur « Forme seulement / Bon pour poser / Bon pour emboîter » ; si besoin, l'app montre où mesurer au pied à coulisse ; la cote passe du gris au noir.
4. Scan raté : photo fléchée, deux ou trois cotes à taper (F-06).
5. « Créer le bouchon » → atelier : jeu pré-rempli par Mon atelier, profondeur, lèvre, clips.
6. Aperçu du bouchon dans le vrai trou, par la caméra.
7. « Vérifier avant d'imprimer » (contour en taille réelle, anneau d'essai), puis export : usage de la pièce, matière conseillée, avertissement, fiche de réglages. Le projet enregistre la v1.
8. Plus tard, dans le projet : « J'ai imprimé : ça rentre ? » → Forcé / Pile / Flotte. Forcé → v2 corrigée. La forme frotte → feutre et photo → retouche locale. Pile → « Réussi », photo avant/après proposée.

### P3. Ajouter un bouchon à une bouteille
1. Fabriquer → « Ajouter à un objet » → cartes : Bouchon · Pince · Support · Carénage · Autre (je le décris).
2. Bouchon → « Ton goulot est standard ? » Oui : choix dans la liste. Non : scan du goulot et deux cotes au pied à coulisse.
3. Fiche : à visser ou à emboîter, hauteur, joint souple, prise.
4. Aperçu posé sur le vrai goulot → message « Usage court » → export.
Variantes : pince de paquet de chips avec la seule largeur du paquet ; carénage de robot (F-14).

### P4. Relever ma maison, puis plans, maquette et documents du dossier
1. Fabriquer → « Ma maison, un bâtiment » → Relever : une salle, un niveau ou plusieurs niveaux.
2. Salle par salle ; « Salle suivante », « Changer de niveau », « Terminer ».
3. Plan assemblé par niveau, onglets de niveaux en bas.
4. « Vérifier les cotes » : une cote par écran, garder, taper ou dicter.
5. Extérieur et terrain : dimensions, toit en cartes, hauteurs ; parcelle et règlement de la commune tirés des données publiques, ou capture importée (F-53).
6. Résultat : plans, surfaces, volume. Actions : « Maquette à imprimer », « Imaginer une extension », « Décor de jeu », « Documents du dossier ». Une maison neuve part de « Imaginer une maison neuve » et du terrain.
7. Documents du dossier : 3 questions → type de dossier probable → liste des documents → relecteur de forme → relecture et case « J'ai vérifié ce plan » → export d'un document à l'échelle par fichier.

### P5. Demander l'aide de l'IA en ligne
1. Dans Réparer, Créer, Ajouter ou Bâtiment, l'IA de l'iPhone dit « Je n'y arrive pas ».
2. Bouton « Demander à l'IA en ligne » (offre Pro ; avant la vente, le client seul).
3. Sans compte : créer un compte, valider l'e-mail.
4. Écran d'accord : ce qui part (texte et photos tels quels ; scan ou plan en images rendues et cotes écrites), vers qui (DeepSeek, en Chine), quota restant. Accepter ou refuser.
5. La réponse remplit la fiche ; carte « J'ai compris… c'est bien ça ? » ; l'utilisateur valide.

### P6. Tunnel de vente
1. Découverte par une vidéo ou la fiche App Store (« iPhone Pro avec LiDAR » en première ligne).
2. Installation, premier usage sans compte, exemple tout prêt.
3. Usage gratuit du cœur objet ; première pièce exportée et déclarée « Pile ».
4. Écran d'offre (au premier accès au bâtiment ou à l'IA en ligne, ou après une réussite) : 3 prix en clair, essai de 7 jours sur l'annuel, « Pas maintenant » visible.
5. Paiement par l'App Store ; « Restaurer mes achats », « Gérer mon abonnement » dans Réglages.
6. Demande d'avis seulement après un « Pile ». Résiliation : un toucher vers la page Apple ; projets et fichiers gardés.

### P7. Le client ouvre sa console
1. Première fois : lien d'activation reçu à son adresse → choix du mot de passe → clé d'accès Face ID → codes de secours.
2. Ensuite : Face ID, ou mot de passe et code de double authentification.
3. Accueil : taux « ça rentre », dépense d'IA du mois, solde DeepSeek, abonnés, alertes.

**Ce qui change sur ordinateur.** L'app reste sur iPhone seulement. Sur ordinateur : les fichiers exportés s'ouvrent dans le logiciel d'impression ; les documents du dossier s'impriment en grand format à 100 % ; la console s'ouvre dans le navigateur, avec les mêmes écrans sur une page plus large (tableaux complets au lieu de listes).

## 6. Fonctionnalités

### Découverte et premier usage

### F-01 Choisir ce que je veux faire
- État : à corriger (8 cartes de modes au même niveau aujourd'hui).
- Besoin : un garagiste ne sait pas si son cache relève de Réparer, Miroir ou Copier.
- Comportement : « Fabriquer » ouvre 6 grosses cartes : Il manque quelque chose · Je veux le même · Ajouter à un objet · Je décris une pièce · Ma maison, un bâtiment · Loisirs. Une question de plus mène au bon mode (Réparer reste distinct de Combler) ; « Voir tous les modes » garde l'accès direct.
- Règles et cas limites : l'app ne s'installe que sur un iPhone avec LiDAR.
- Sécurité : rien de particulier.
- Critères d'acceptation : « cache arraché, autre côté intact » mène à Miroir en 3 touchers au plus.
- Dépend de : F-03
- Priorité : utile
- Origine : gardé par le client (idée 12) ; Réparer distinct, réservation au LiDAR : hypothèse

### F-02 Premier lancement et projet exemple
- État : à ajouter.
- Besoin : comprendre l'app en 30 secondes sans rien scanner.
- Comportement : une seule page de bienvenue, puis « Essayer avec un exemple » ouvre un projet tout prêt (bouchon de 22 mm déjà relevé). Caméra, photos et notifications sont demandées au premier usage, avec une phrase qui dit pourquoi. Aucun compte au lancement.
- Règles et cas limites : le message d'autorisation de la caméra cite tous les usages : objets, trous, personnes, animaux, salles.
- Sécurité : rien de particulier.
- Critères d'acceptation : à la première ouverture, l'exemple montre l'aperçu et le bouton d'export en moins d'une minute ; la caméra n'est demandée qu'au premier scan.
- Dépend de : F-38, F-25
- Priorité : utile
- Origine : hypothèse

### F-03 Des mots clairs : pièce, objet, salle
- État : à corriger.
- Besoin : le client veut distinguer la pièce d'une voiture et la pièce d'une maison.
- Comportement : « pièce » = ce qu'on imprime (bouchon, cache, vis) ; « objet » = la chose réelle qu'on scanne ; « salle » (puis son vrai nom, « Chambre 1 »), « niveau », « bâtiment » pour une maison ; « documents du dossier » pour la mairie ; « Mes projets » pour la liste. Les textes listés en partie 7 sont renommés.
- Règles et cas limites : sur un plan exporté, aucune salle n'est appelée « pièce ».
- Sécurité : rien de particulier.
- Critères d'acceptation : l'accueil affiche « Mes projets » ; la carte Décor dit « Scanne une salle ou un objet » ; aucun écran du bâtiment n'emploie « pièce ».
- Dépend de : —
- Priorité : indispensable
- Origine : demandé par le client ; liste des textes : hypothèse

### Cœur du service : le scan

### F-04 Contrôle de fin : le parcours tient sur l'iPhone
- État : à corriger (scan de Combler, Réparer, Miroir, Copier en panne ; réparation : dépendance externe X-SCAN).
- Besoin : vérifier que tout le parcours tient sur l'iPhone du client.
- Comportement : contrôle de fin, pas une fonction à construire : chaque mode va du scan à la pièce exportée, avec lampe, conseils, écran allumé.
- Règles et cas limites : un échec dit sa cause et ouvre une sortie (F-06).
- Sécurité : les images restent sur l'iPhone.
- Critères d'acceptation : sur 10 trous de 15 à 80 mm sur surface plate, 8 bouchons s'emboîtent au premier essai (PLA, « Tient sans forcer », après la plaque test) ; Miroir et Copier vont au bout sur 3 objets réels sur 3.
- Dépend de : X-SCAN, F-06, F-08, F-16, F-17
- Priorité : indispensable
- Origine : demandé par le client (retour de test) ; critères : hypothèse

### F-05 Scan honnête : ce que vaut la mesure
- État : à ajouter (un écart au plan existe, en chiffres seulement).
- Besoin : le scan voit la forme à 1 cm près ; un emboîtement demande 0,2 mm.
- Comportement : après chaque scan, un indicateur en mots : « Forme seulement », « Bon pour poser », « Bon pour emboîter ». Une cote venue du scan s'affiche en gris, une cote mesurée en noir. Un schéma montre où mesurer.
- Règles et cas limites : une pièce à emboîter restée « Forme seulement » ne s'exporte pas sans confirmation ; une pince ou une figurine garde juste l'étiquette. Une cote mesurée n'est jamais écrasée.
- Sécurité : rien de particulier.
- Critères d'acceptation : saisir le diamètre au pied à coulisse passe la cote en noir et l'indicateur à « Bon pour emboîter ».
- Dépend de : F-08
- Priorité : indispensable
- Origine : proposé par les IA et gardé par le client (S2, idée 13)

### F-06 Le scan raté devient un plan de mesure
- État : à ajouter (aujourd'hui « Le scan n'a pas abouti », sans suite).
- Besoin : un scan raté ne doit jamais bloquer.
- Comportement : quand le scan rate ou reste « Forme seulement », l'app montre la photo du scan avec 2 ou 3 flèches « Mesure ici ». Elle devine la forme (rond, ovale, rectangle arrondi) et ne demande que les cotes manquantes. Sorties visibles : Recommencer · Cotes à la main · Importer. Le brouillon est gardé.
- Règles et cas limites : sous 15 mm (à confirmer sur l'iPhone du client), passage d'office au plan de mesure.
- Sécurité : rien de particulier.
- Critères d'acceptation : un scan raté exprès (trou noir) mène à la photo fléchée ; trois cotes tapées donnent un bouchon exportable.
- Dépend de : F-05, F-08
- Priorité : indispensable
- Origine : proposé par les IA et gardé par le client (S2, idée 2)

### F-07 L'empreinte en pâte
- État : à ajouter.
- Besoin : un petit trou profond, noir ou difficile d'accès échappe au scan.
- Comportement : l'app propose « Fais une empreinte » : presser une pâte (silicone conseillée) dans le trou, la retirer, la mesurer au pied à coulisse aux endroits fléchés. Forge inverse : le plein de l'empreinte donne la forme du bouchon.
- Règles et cas limites : une empreinte de moins de 10 cm se mesure, elle ne se scanne pas.
- Sécurité : rien de particulier.
- Critères d'acceptation : un trou de 6 mm relevé par empreinte donne un bouchon qui entre au premier ou au deuxième essai.
- Dépend de : F-08
- Priorité : utile
- Origine : proposé par les IA et gardé par le client (idée 3) ; détails : hypothèse

### Cœur du service : les modes

### F-08 Combler un trou
- État : existe (bord touché au doigt, en attente de X-SCAN ; bouchon avec jeu, profondeur, lèvre, chanfrein, creux, clips ; cote corrigée au pied à coulisse ; saisie à la main ; aperçu dans le vrai trou) ; à ajouter : formes courantes en saisie (rond, oblong, rectangle arrondi), bord proposé à corriger, loupe sous le doigt.
- Besoin : boucher un trou avec une pièce qui tient.
- Comportement : relever le bord → « Créer le bouchon » → réglages → aperçu par la caméra → export.
- Règles et cas limites : sur une surface courbe, l'app prévient : « Le bouchon sera plat. »
- Sécurité : rien de particulier.
- Critères d'acceptation : un trou rond de 30 mm saisi avec une seule cote donne un bouchon ; le bouton s'appelle « Créer le bouchon ».
- Dépend de : F-25
- Priorité : indispensable
- Origine : demandé par le client (idée de départ) ; ajouts : hypothèse

### F-09 Réparer avec une consigne
- État : existe (bord relevé et consigne écrite lue par l'IA de l'iPhone) ; à ajouter : consigne dictée, carte de confirmation, pièce qui suit une surface courbe.
- Besoin : dire en français ce qu'on veut (« lèvre de 2 mm, avec des clips »).
- Comportement : après la consigne, une carte : « J'ai compris : lèvre 2 mm, 3 clips. C'est bien ça ? » avec des choix. Les réglages changés s'allument dans l'atelier. Sur une carrosserie bombée, la pièce suit la courbe relevée.
- Règles et cas limites : aucune pièce construite sans cette confirmation ; un mot mal dicté (« carnage ») est proposé corrigé (« carénage ? »).
- Sécurité : rien de particulier.
- Critères d'acceptation : la consigne dictée « bouchon avec clips » affiche la carte, puis l'atelier avec les clips activés.
- Dépend de : F-08, F-27, F-28
- Priorité : indispensable
- Origine : demandé par le client (mode existant) ; détails : hypothèse

### F-10 Miroir : refaire le côté manquant
- État : existe (scan ou import, symétrie, échelle par une cote, calage sur l'emplacement vide avec écart en mm, fixations détectées puis validées une par une, pose au doigt) ; à corriger : le scan (X-SCAN) ; à ajouter : scan du cache encore monté, alerte d'asymétrie.
- Besoin : le cache gauche est arraché, le droit est intact.
- Comportement : scanner le côté intact → symétrie → relever l'emplacement vide → calage → fixations → aperçu → export.
- Règles et cas limites : au-delà de 2 mm d'écart, « Ce côté n'est pas le reflet exact de l'autre : vérifie les fixations », et confirmation avant export.
- Sécurité : rien de particulier.
- Critères d'acceptation : un cache réel donne une pièce calée avec l'écart en mm ; un écart trop grand affiche l'alerte.
- Dépend de : X-SCAN, F-25
- Priorité : indispensable
- Origine : demandé par le client (idée de départ) ; ajouts : hypothèse

### F-11 Copier un objet
- État : existe (scan complet par plusieurs photos combinées au LiDAR, tours guidés, retournement, import, échelle par une cote) ; à corriger : le scan ; à ajouter : petits objets standard.
- Besoin : refaire un objet à l'identique.
- Comportement : tourner autour de l'objet, le retourner ; une cote confirme l'échelle. Sous 3 cm environ, l'app demande « C'est une vis, un écrou, un clip ? » et passe à une fiche tirée des standards.
- Règles et cas limites : échelle calée sur la plus grande longueur mesurée ; une reconstruction ratée se relance sans refaire les tours.
- Sécurité : photos brutes effacées après réussite.
- Critères d'acceptation : un objet de 10 cm copié mesure à 0,5 mm près après une cote ; une vis scannée fait proposer la fiche.
- Dépend de : X-SCAN, F-15, F-25
- Priorité : indispensable
- Origine : demandé par le client (scan multi-photos et LiDAR gardé) ; détails : hypothèse

### F-12 Créer une pièce décrite en français
- État : existe (bouchon, entretoise, rondelle, cale ; lecture par règles en secours) ; à ajouter : support, équerre, crochet, clip, passe-câble, pince, adaptateur, vis et écrou standard ; fiche modifiable.
- Besoin : obtenir une pièce simple sans savoir dessiner.
- Comportement : écrire ou dicter → fiche en cartes (« Diamètre 22 mm · Hauteur 8 mm · Tient sans forcer ») → modifier → construire.
- Règles et cas limites : si aucune famille ne convient, l'app le dit et propose l'IA en ligne.
- Sécurité : rien de particulier.
- Critères d'acceptation : « entretoise de 10 mm, trou de 5 » affiche la fiche puis la pièce ; une demande hors familles affiche « Je ne sais pas encore faire cette pièce ».
- Dépend de : F-27, F-25, F-28
- Priorité : indispensable
- Origine : demandé par le client (« avec un compte pro, il génère une pièce » : pièce libre en Pro) ; détails : hypothèse

### Cœur du service : ajouter à un objet

### F-13 Ajouter quelque chose à un objet
- État : à ajouter.
- Besoin : bouchon de bouteille ou de boîte, pince de paquet de chips, support, carénage de robot.
- Comportement : scanner l'objet ou donner 1 à 3 cotes → toucher l'endroit → dire ce qu'on veut (texte, voix ou cartes : fermer, accrocher, protéger, adapter) → fiche modifiable → aperçu posé sur l'objet → export. Bouchon : « Goulot standard ? » ; sinon bouchon souple à emboîter.
- Règles et cas limites : l'IA choisit un modèle de pièce et remplit sa fiche. Un filetage se choisit, il ne se scanne pas.
- Sécurité : rien de particulier.
- Critères d'acceptation : un bouchon pour bouteille d'eau standard se visse ; une pince faite avec la seule largeur du paquet le ferme.
- Dépend de : F-11 (scan d'objet seulement), F-12, F-15, F-27, F-28
- Priorité : indispensable
- Origine : demandé par le client ; détails proposés par les IA et gardés (S3)

### F-14 Carénage en écailles qui laisse bouger
- État : à ajouter.
- Besoin : habiller un robot sans gêner ses mouvements.
- Comportement : scan complet du robot ; l'utilisateur touche chaque articulation, dit si elle tourne, plie ou glisse, et donne son angle (ou scanne 2 positions extrêmes). Forge fait une coque par segment rigide, en écailles qui se chevauchent, avec 3 mm de marge autour du mouvement et des fixations démontables. Une animation montre chaque mouvement, contacts en rouge.
- Règles et cas limites : aucune coque n'enjambe une articulation ; annoncé comme le cas le plus difficile.
- Sécurité : rien de particulier.
- Critères d'acceptation : sur un robot à 2 articulations, l'animation ne montre aucun contact rouge ; les écailles imprimées laissent le bras plier jusqu'à son angle.
- Dépend de : F-13, F-35
- Priorité : indispensable
- Origine : demandé par le client (robot) ; écailles proposées par les IA et gardées (idée 10)

### F-15 Les standards, et « n'imprime pas, ça existe en magasin »
- État : à ajouter.
- Besoin : ce que le scan ne voit pas (filetage, goulot, clip fin) se choisit ; parfois le commerce fait mieux.
- Comportement : liste dans l'app : goulots courants, vis et inserts, clips de carrosserie, bouchons de tube, embouts de pied. Si la cote correspond à une pièce du commerce, l'app le dit : « Un embout de 22 mm existe en magasin. » L'utilisateur choisit.
- Règles et cas limites : aucun lien marchand ; sous 6 mm, jamais de filet imprimé (vis du commerce ou insert).
- Sécurité : rien de particulier.
- Critères d'acceptation : un trou de 22 mm fait afficher la proposition « magasin » ; une vis de 4 mm fait proposer un insert.
- Dépend de : F-47 (mise à jour à distance seulement)
- Priorité : indispensable
- Origine : proposé par les IA et gardé par le client (idée 6) ; contenu de la liste : hypothèse

### Cœur du service : que la pièce rentre

### F-16 Mon atelier : imprimante, matières, plaque test
- État : à ajouter.
- Besoin : le bon jeu dépend de l'imprimante et de la matière de chacun.
- Comportement : proposé après le premier export : imprimante, taille du plateau, buse, matières en stock. Puis « Régler Forge pour ton imprimante » : plaque test de 10 minutes (tige et bagues de 0,1 à 0,4 mm de jeu) ; l'utilisateur dit laquelle entre bien ; la correction est gardée par matière.
- Règles et cas limites : sans plaque test, l'app utilise des valeurs moyennes et l'écrit. Pièce plus grande que le plateau : alerte et découpe proposée, avec tenons.
- Sécurité : rien de particulier.
- Critères d'acceptation : après la plaque test, la correction s'affiche dans Mon atelier et le jeu pré-rempli du bouchon suivant en tient compte.
- Dépend de : F-25
- Priorité : indispensable
- Origine : hypothèse (nécessaire à S1)

### F-17 « Ça rentre ? » : ajuster après impression
- État : à ajouter (les réglages ne se rouvrent pas).
- Besoin : que la pièce rentre (premier chantier du client).
- Comportement : dans le projet, « J'ai imprimé : ça rentre ? » → Forcé · Pile · Flotte, puis au besoin Mauvaise forme (F-18) · Clip lâche · Cassée. Forge applique la correction (partie 7), crée la version suivante, l'affiche et propose de l'appliquer à Mon atelier.
- Règles et cas limites : Forcé +0,1 mm, Flotte −0,1 mm, demi-pas si le sens s'inverse. Une version ne remplace jamais la précédente ; corriger ne coûte rien.
- Sécurité : rien de particulier.
- Critères d'acceptation : « Forcé » sur une v1 à 0,15 mm crée une v2 à 0,25 mm ; « Flotte » ensuite donne 0,20 mm ; « Pile » marque « Réussi ».
- Dépend de : F-16, F-38, F-25
- Priorité : indispensable
- Origine : proposé par les IA et gardé par le client (S1) ; valeurs : hypothèse

### F-18 Le feutre : retoucher là où ça frotte
- État : à ajouter, après un essai de faisabilité (repérer l'encre effacée et la reporter sur la pièce).
- Besoin : quand la forme frotte, corriger seulement à l'endroit fautif.
- Comportement : « Passe du feutre sur le bord, enfonce, retire, photographie. » Forge repère où l'encre s'est effacée et retire 0,1 mm seulement là : « Ça frotte en haut à gauche. » Nouvelle version.
- Règles et cas limites : si l'essai échoue ou la photo est illisible, l'utilisateur touche la zone sur l'aperçu. Après 3 retouches, mesure au pied à coulisse.
- Sécurité : rien de particulier.
- Critères d'acceptation : une photo avec une zone effacée colore cette zone sur la pièce ; la v2 n'est amincie que là.
- Dépend de : F-17
- Priorité : indispensable
- Origine : proposé par les IA et gardé par le client (S1, idée 1) ; pas de 0,1 mm : hypothèse

### F-19 Vérifier avant d'imprimer
- État : à ajouter.
- Besoin : ne pas imprimer deux heures pour rien.
- Comportement : « Vérifier avant d'imprimer » propose : le contour dessiné en taille réelle sur l'écran (on pose le vieux morceau dessus) ; un gabarit papier à l'échelle si la pièce dépasse l'écran ; un anneau d'essai du contour, de 3 à 5 mm de haut, imprimé en quelques minutes.
- Règles et cas limites : le gabarit papier porte une règle de contrôle ; il s'imprime à 100 %.
- Sécurité : rien de particulier.
- Critères d'acceptation : un bouchon de 30 mm affiché sur l'écran mesure 30 mm à la règle ; l'anneau d'essai s'exporte seul.
- Dépend de : F-38, F-25
- Priorité : utile
- Origine : hypothèse

### F-20 Matière, orientation et fiche de réglages
- État : à ajouter (le contrôle d'imprimabilité existe).
- Besoin : un débutant imprime une pièce fragile et accuse l'app.
- Comportement : à l'export, « Où va servir la pièce ? » (maison, voiture à l'ombre, voiture au soleil, dehors, nourriture), avec un choix par défaut selon le mode. Forge conseille la matière, oriente la pièce, signale les supports, estime durée et filament, et joint une fiche de réglages pour le logiciel d'impression.
- Règles et cas limites : « je n'ai que du PLA » avertit sans bloquer ; zones trop fines en orange.
- Sécurité : rien de particulier.
- Critères d'acceptation : « voiture au soleil » affiche la matière conseillée et son message ; la fiche est dans le dossier exporté.
- Dépend de : F-16, F-25
- Priorité : utile
- Origine : proposé par les IA et gardé par le client (idée 14) ; détails : hypothèse

### F-21 Pièce provisoire puis définitive
- État : à ajouter.
- Besoin : la voiture est immobilisée ce soir ; la bonne pièce peut attendre demain.
- Comportement : à l'export, deux choix : « Dépannage : 20 min, tient quelques jours » et « Durable : 2 h 40 ». La provisoire porte « PROVISOIRE » en relief. Un rappel « Remplace la provisoire » reste sur le projet.
- Règles et cas limites : les deux viennent de la même fiche ; seuls parois, remplissage et matière changent.
- Sécurité : rien de particulier.
- Critères d'acceptation : exporter la provisoire affiche le rappel sur le projet ; la durable s'exporte ensuite sans rien refaire.
- Dépend de : F-20, F-38
- Priorité : utile
- Origine : proposé par les IA et gardé par le client (idée 8)

### F-22 Pièce fusible
- État : à ajouter.
- Besoin : peur d'abîmer la voiture avec une pièce trop dure.
- Comportement : pour un clip ou une patte, une carte : « Si ça casse, tu préfères que ce soit la pièce ou ton objet ? » Choix « la pièce » : Forge amincit une zone prévue pour casser la première.
- Règles et cas limites : l'effet dépend de la matière (une matière souple plie au lieu de casser) ; l'usage doit être connu avant.
- Sécurité : jamais pour une pièce de sécurité (refusée de toute façon, F-49).
- Critères d'acceptation : choisir « la pièce » montre la zone amincie en couleur sur l'aperçu.
- Dépend de : F-20, F-49
- Priorité : utile
- Origine : proposé par les IA et gardé par le client (idée 4)

### F-23 Fiche de pose pendant l'impression
- État : à ajouter.
- Besoin : arriver à la voiture prêt, sans aller-retour à l'établi.
- Comportement : pendant l'impression, l'app montre sur la photo de l'emplacement : outils, vis à prévoir (« vis de 5 × 12 »), endroit à nettoyer, sens de montage. Si un écrou ou un aimant doit être noyé, elle dit à quelle hauteur mettre l'impression en pause.
- Règles et cas limites : sans photo de l'emplacement, la fiche est une simple liste.
- Sécurité : rien de particulier.
- Critères d'acceptation : un cache avec 2 fixations à vis affiche une fiche avec 2 vis et leur taille.
- Dépend de : F-10, F-38
- Priorité : utile
- Origine : proposé par les IA et gardé par le client (idée 9)

### F-24 La pièce porte sa recette
- État : à ajouter.
- Besoin : refaire une pièce des années plus tard, même sur un autre iPhone.
- Comportement : un petit code en relief, sur la face cachée, porte la fiche de la pièce et son numéro de version. L'appareil photo le lit et recrée le projet.
- Règles et cas limites : seulement pour les pièces faites par fiche, pas pour les copies scannées ; si le code n'est pas lisible avec la buse ou la couleur, seul le numéro de version est gravé. Ce n'est pas une sauvegarde.
- Sécurité : le code ne contient aucune donnée personnelle.
- Critères d'acceptation : une pièce imprimée avec son code, lue par un autre iPhone qui a Forge, rouvre la même fiche.
- Dépend de : F-38
- Priorité : utile
- Origine : proposé par les IA et gardé par le client (idée 5)

### F-25 Exporter vers l'app Fichiers
- État : existe (formats d'impression courants, fichier multicolore réduit au nombre de filaments, partage vers Fichiers et les logiciels d'impression, contrôle d'imprimabilité) ; à ajouter : nom de fichier parlant, plaque avec les pièces séparées.
- Besoin : passer de l'iPhone à l'imprimante.
- Comportement : « Exporter » → format proposé par défaut (celui qui garde millimètres et couleurs) → Fichiers ou partage. Sur ordinateur, le fichier s'ouvre dans le logiciel d'impression, déjà orienté.
- Règles et cas limites : chaque export enregistre une version du projet ; nom du type « cache-aeration-gauche_v2 ».
- Sécurité : rien de particulier.
- Critères d'acceptation : le fichier s'ouvre dans le logiciel d'impression du client à la bonne taille en mm et porte le nom du projet et sa version.
- Dépend de : F-38, F-54
- Priorité : indispensable
- Origine : demandé par le client (export vers Fichiers)

### F-54 Contrôle qualité avant export : un modèle propre et imprimable
- État : à ajouter (le contrôle de maillage fermé existe, mais il n'arrête rien).
- Besoin : ne jamais sortir un modèle « en écailles » qui ne ressemble à rien (retour du client sur l'ancien Photo vers 3D, Fiat 500).
- Comportement : avant chaque export, Forge vérifie le modèle et affiche un verdict : « Prêt à imprimer », « Réparé automatiquement » (trous bouchés, surface lissée, morceaux isolés retirés) ou « Pas imprimable » avec la raison et quoi faire (rescanner, mesurer, autre mode).
- Règles et cas limites : surface fermée, sans faces retournées, sans petits morceaux flottants, sans pointes ni écailles, parois d'au moins 1,2 mm, posée à plat sur le plateau ; un modèle « Pas imprimable » ne s'exporte pas pour l'impression (l'export jeu vidéo reste possible avec un avertissement).
- Sécurité : rien de particulier.
- Critères d'acceptation : un scan bruité donne « Réparé automatiquement » ou « Pas imprimable », jamais un fichier en écailles ; le fichier exporté s'ouvre sans erreur ni réparation proposée dans le logiciel d'impression du client.
- Dépend de : F-38
- Priorité : indispensable
- Origine : demandé par le client (27/12) ; détails : hypothèse

### F-26 Carnet du véhicule
- État : à ajouter.
- Besoin : avoir la pièce prête avant qu'elle casse.
- Comportement : un carnet par véhicule, machine ou meuble (pour un garage : par client). On y scanne les caches, clips et bouchons fragiles encore intacts, avec la photo de leur emplacement. Le jour où l'un saute, on ouvre le carnet et on imprime.
- Règles et cas limites : tout reste sur l'iPhone ; le carnet s'exporte dans Fichiers. Offre Atelier : un carnet par client.
- Sécurité : pas de plaque d'immatriculation demandée.
- Critères d'acceptation : un carnet « Ma voiture » avec 3 pièces affiche leurs photos d'emplacement ; une pièce s'exporte en 2 touchers depuis le carnet.
- Dépend de : F-38, F-11, F-42 (carnets par client seulement)
- Priorité : indispensable
- Origine : proposé par les IA et gardé par le client (S4, idée 7)

### Cœur du service : l'IA

### F-27 L'IA de l'iPhone d'abord
- État : existe en partie (l'IA d'Apple remplit la fiche de Réparer et Créer) ; à ajouter : images, dictée.
- Besoin : le client veut une IA locale, sans réseau, y compris pour les images.
- Comportement : toute demande passe d'abord par les modèles d'Apple intégrés à l'iPhone. Ils remplissent une fiche, le moteur construit. En cas d'échec, l'app le dit et propose l'IA en ligne.
- Règles et cas limites : un modèle ouvert téléchargeable n'est ajouté que si un essai sur l'iPhone du client le justifie (qualité, taille, licence). Garde-fous du moteur : partie 7.
- Sécurité : rien ne quitte l'iPhone.
- Critères d'acceptation : en mode avion, une consigne de Réparer donne une fiche ; une paroi de 0,5 mm proposée est portée à 1,2 mm avec un message.
- Dépend de : —
- Priorité : indispensable
- Origine : demandé par le client ; choix des modèles : hypothèse

### F-28 DeepSeek V4 en renfort, avec ton accord
- État : à ajouter.
- Besoin : en renfort de l'IA locale, DeepSeek V4 officiel, avec tout type de données.
- Comportement : bouton « Demander à l'IA en ligne » (Pro ; avant la vente : le client), jamais automatique. Un écran dit ce qui part et vers qui (DeepSeek, Chine), et demande l'accord. Texte et photos partent tels quels ; scan ou plan en images et cotes écrites. La réponse remplit une fiche. Panne : retour à l'IA locale, demande gardée jusqu'à un nouveau toucher.
- Règles et cas limites : images lues par V4 Flash Vision, expérimentale ; aucun fichier 3D. Échec non décompté.
- Sécurité : clé gardée par le service en ligne.
- Critères d'acceptation : refuser l'accord n'envoie rien ; un plan apparaît à l'écran d'accord en images et cotes.
- Dépend de : F-27, F-41, F-47, F-51
- Priorité : indispensable
- Origine : demandé par le client ; accord, quotas, rendu : hypothèse

### Bâtiment

### F-29 Relever ma maison
- État : à ajouter (seul le balayage du Décor existe).
- Besoin : relever sa maison entière, sur un ou plusieurs niveaux.
- Comportement : Bâtiment → Relever → « Une salle / Tout un niveau / Plusieurs niveaux ». Conseils une fois (lumière, portes ouvertes, ne pas quitter l'app). Salle par salle, le type est proposé (« Chambre ? ») ; « Salle suivante », « Changer de niveau », « Terminer ». Suivi perdu : « Retourne dans la cuisine pour reprendre ». Résultat : plan par niveau, volume 3D.
- Règles et cas limites : le relevé est un brouillon de forme (10 à 20 cm d'erreur) ; épaisseur des murs et extérieur se saisissent. Un relevé peut devenir un décor de jeu.
- Sécurité : le relevé reste sur l'iPhone.
- Critères d'acceptation : 3 salles sur 2 niveaux donnent un plan à 2 onglets et 3 salles nommées.
- Dépend de : F-38
- Priorité : indispensable
- Origine : demandé par le client ; détails : hypothèse

### F-30 Confirmer les cotes de la maison
- État : à ajouter.
- Besoin : un plan pour la mairie ne peut pas porter des cotes fausses de 15 cm.
- Comportement : après le relevé, une liste « 12 cotes sur 30 vérifiées » : longueur, largeur et hauteur de chaque salle, portes et fenêtres, épaisseur des murs, dimensions extérieures, hauteurs du toit. Une cote par écran, gros chiffres, valeur scannée pré-remplie ; on la garde, la tape ou la dicte (« deux mètres quarante-cinq »).
- Règles et cas limites : cote scannée en gris, mesurée en noir ; écart de plus de 10 cm signalé ; une cote mesurée n'est jamais écrasée.
- Sécurité : rien de particulier.
- Critères d'acceptation : une cote dictée passe en noir ; un écart de 12 cm affiche l'alerte.
- Dépend de : F-29
- Priorité : indispensable
- Origine : demandé par le client (plans pour la mairie) ; détails : hypothèse

### F-31 Plans cotés et surfaces
- État : à ajouter.
- Besoin : des plans de chaque niveau, lisibles et justes.
- Comportement : plan coté par niveau (murs, ouvertures, nom et surface de chaque salle), façades, une coupe, toit choisi en cartes avec pente et hauteurs. Toucher un mur pour le corriger, une salle pour la renommer. Compteur « Surface de plancher : 128 m² », détail salle par salle. Sur ordinateur, les plans s'impriment à 100 %.
- Règles et cas limites : compteur orange au-dessus de 140 m² ; au-dessus de 150 m², dossier arrêté (F-34). Règles de calcul vérifiées avant usage.
- Sécurité : rien de particulier.
- Critères d'acceptation : au 1/100, un mur de 4,25 m mesure 4,25 cm sur le plan imprimé ; le détail de surface liste chaque salle.
- Dépend de : F-30, F-47 (mise à jour des seuils)
- Priorité : indispensable
- Origine : demandé par le client ; détails : hypothèse

### F-32 Maquette imprimable de la maison
- État : à ajouter.
- Besoin : voir et montrer la maison en vrai.
- Comportement : échelle au choix (1/50, 1/100, 1/200) ; un niveau = un morceau imprimable, empilé sur des pions de centrage ; toit amovible imprimé à plat ; couleurs par filament (murs, toit, menuiseries).
- Règles et cas limites : murs épaissis à au moins 1,2 mm imprimés, et l'app le dit ; maquette plus grande que le plateau : découpe proposée.
- Sécurité : rien de particulier.
- Critères d'acceptation : une maison de 10 × 12 m au 1/100 sort sur une plaque de 100 × 120 mm, niveaux empilables.
- Dépend de : F-31, F-25
- Priorité : indispensable
- Origine : proposé par les IA et gardé par le client (S5)

### F-33 Imaginer une extension
- État : à ajouter.
- Besoin : agrandir la maison relevée (deuxième usage voulu par le client).
- Comportement : depuis un relevé, décrire l'agrandissement au clavier ou à la voix (« chambre de 12 m² côté jardin ») → l'IA remplit un programme en cartes modifiables → le moteur dessine contre l'existant → retouches au doigt. Existant et projet sont deux états du même plan. Vue posée sur le vrai terrain par la caméra.
- Règles et cas limites : surfaces bornées ; type de dossier toujours « probable », la mairie fait foi ; jamais « conforme au règlement ».
- Sécurité : rien de particulier.
- Critères d'acceptation : une extension montre existant et projet côte à côte, avec la surface créée.
- Dépend de : F-31, F-27, F-28, F-53
- Priorité : indispensable
- Origine : demandé par le client ; détails : hypothèse

### F-52 Imaginer une maison neuve
- État : à ajouter.
- Besoin : imaginer une maison entière, sur un ou plusieurs niveaux (troisième usage voulu par le client).
- Comportement : décrire au clavier ou à la voix (« plain-pied, 3 chambres, garage, toit 2 pans ») → l'IA remplit un programme en cartes (niveaux, salles, surfaces, toit) → le moteur dessine chaque niveau → retouches au doigt (déplacer une cloison, ajouter une fenêtre) → vue 3D posée sur le terrain par la caméra.
- Règles et cas limites : escalier présent dès 2 niveaux ; surfaces et hauteurs bornées ; au-dessus de 150 m², architecte obligatoire (F-34).
- Sécurité : rien de particulier.
- Critères d'acceptation : la description donne un plan à 3 chambres modifiable ; 2 niveaux donnent 2 onglets et un escalier.
- Dépend de : F-31, F-27, F-28, F-53
- Priorité : indispensable
- Origine : demandé par le client ; détails : hypothèse

### F-53 Le terrain : cadastre et règlement de la commune
- État : à ajouter.
- Besoin : plan de situation, plan de masse et extension demandent la parcelle et les règles de la commune.
- Comportement : saisir l'adresse ; avec réseau, l'app récupère la parcelle sur le cadastre public et le règlement sur le portail national de l'urbanisme. Sinon : importer une capture, tracer les limites, saisir les cotes. Nord à la boussole, rue, pente. L'utilisateur recopie les règles chiffrées (hauteur, reculs, emprise) pour un contrôle d'aide.
- Règles et cas limites : le cadastre n'est pas une limite garantie ; le règlement en ligne peut être incomplet : la mairie fait foi.
- Sécurité : l'adresse ne part que vers ces services publics.
- Critères d'acceptation : une adresse donne la parcelle cotée ; sans réseau, une capture se cale avec 2 cotes.
- Dépend de : —
- Priorité : indispensable
- Origine : hypothèse (données publiques en ligne autorisées)

### F-34 Préparer les documents du dossier de mairie
- État : à ajouter.
- Besoin : des plans à déposer pour un permis de construire ou une déclaration préalable.
- Comportement : 3 questions donnent le type de dossier probable (« Vérifie en mairie »). Documents et leur état : plan de situation, plan de masse, coupe, façades, insertion, photos, notice. Un relecteur vérifie la forme (nord, échelle, points de vue). Puis l'utilisateur, ou un professionnel, relit et coche « J'ai vérifié ce plan ». Export : un document à l'échelle par fichier.
- Règles et cas limites : au-dessus de 150 m², arrêt (architecte) ; un agrandissement vient de F-33 ; clause acceptée avant export.
- Sécurité : les documents restent sur l'iPhone.
- Critères d'acceptation : export impossible sans la case cochée ; un nord manquant est signalé.
- Dépend de : F-31, F-47, F-49, F-53
- Priorité : indispensable
- Origine : demandé par le client ; relecteur gardé (idée 11) ; détails : hypothèse

### Loisirs

### F-35 Personne ou animal : figurine et personnage animé
- État : existe (scan en tournant autour ou import ; figurine avec hauteur, socle, couleurs ; personnage animé avec squelette, animations repos, marche, salut ; animal à quatre pattes) ; à corriger : l'animal pris en photo passe par le scan ; à ajouter : accord de la personne.
- Besoin : figurines et personnages pour un jeu vidéo ; les animations sont indispensables pour le client.
- Comportement : scanner → Imprimer ou Animer → exporter.
- Règles et cas limites : avant le premier scan d'une personne : « Cette personne est d'accord ? Si c'est un enfant, ses parents ? »
- Sécurité : scans de personnes rangés hors du dossier visible, verrouillables par Face ID.
- Critères d'acceptation : un personnage exporté s'ouvre dans un logiciel 3D avec ses 3 animations ; sans accord coché, le scan ne démarre pas.
- Dépend de : F-48, F-49
- Priorité : indispensable
- Origine : demandé par le client (existant) ; accord : hypothèse

### F-36 Poupée articulée
- État : existe (découpe aux 9 articulations, chevilles imprimées à part, cheveux en coque collée au crâne, plaque multicolore) ; à ajouter : vraies rotules, tête « poupée », mains et pieds articulés.
- Besoin : une poupée imprimable à l'image d'une personne scannée.
- Comportement : choisir Poupée → taille (15, 20 ou 30 cm) → proportions réelles ou « poupée » → couleurs (peau, cheveux, vêtements) → plaque et liste d'assemblage.
- Règles et cas limites : cheveux jamais en mèches (coque d'au moins 1,2 mm) ; jeu des articulations plus grand que pour une pièce posée.
- Sécurité : message « Petits morceaux : pas pour les moins de 3 ans » à l'export.
- Critères d'acceptation : la poupée imprimée bouge aux 9 articulations ; le message apparaît à l'export.
- Dépend de : F-35
- Priorité : indispensable
- Origine : demandé par le client (existant)

### F-37 Décor pour jeu vidéo
- État : existe (balayage d'une salle ou d'un objet, couleurs, allègement, personnages posés d'un toucher, une seule scène animée exportée) ; à corriger : « pièce » devient « salle » ; à ajouter : murs propres tirés du relevé de maison, textures.
- Besoin : un décor scanné avec des personnages animés, indispensable pour le client.
- Comportement : balayer → alléger → poser les personnages → exporter.
- Règles et cas limites : un relevé de maison peut aussi servir de décor.
- Sécurité : un relevé d'intérieur reste sur l'iPhone ; export seulement à la demande.
- Critères d'acceptation : la carte dit « Scanne une salle ou un objet » ; une scène avec 2 personnages s'ouvre dans un moteur de jeu avec les personnages animés.
- Dépend de : F-03, F-29, F-35
- Priorité : indispensable
- Origine : demandé par le client (existant)

### Contenus et données

### F-38 Des projets complets, avec versions
- État : à corriger (un projet ne garde que la pièce finale et un résumé).
- Besoin : rouvrir, corriger, refaire.
- Comportement : un projet garde l'objet scanné ou les cotes saisies, la zone touchée, la fiche et les réglages, la consigne, chaque version avec sa raison (« trop serré de 0,3 mm »), la matière et une vraie vignette. Renommer, dupliquer, supprimer vers une corbeille de 30 jours. Brouillon gardé à chaque étape. Place occupée affichée.
- Règles et cas limites : après une fermeture brutale, « Reprendre » est proposé. Les anciens projets restent ouverts en lecture et exportables.
- Sécurité : rien de particulier.
- Critères d'acceptation : fermer l'app au milieu d'un réglage puis la rouvrir propose « Reprendre » ; un projet supprimé se restaure depuis la corbeille.
- Dépend de : —
- Priorité : indispensable
- Origine : hypothèse (nécessaire à S1)

### F-39 Sauvegarder et restaurer mes projets
- État : à ajouter.
- Besoin : avec le compte Apple gratuit, l'app expire tous les 7 jours ; si on la supprime, tout est perdu.
- Comportement : « Sauvegarder tous mes projets » écrit une archive dans un dossier choisi dans Fichiers, hors de l'app ; « Restaurer » la relit. Rappel discret après 10 projets non sauvegardés. Bannière « Forge expire samedi : branche l'iPhone au Mac avant », et règle « Réinstalle par-dessus, ne supprime jamais Forge ».
- Règles et cas limites : l'archive contient tout ce qu'il faut pour rouvrir un projet.
- Sécurité : scans de personnes et de maisons inclus seulement si l'utilisateur coche la case.
- Critères d'acceptation : une archive restaurée sur une app réinstallée rouvre un projet avec sa v2.
- Dépend de : F-38, F-48
- Priorité : indispensable
- Origine : hypothèse

### Recherche et navigation

### F-40 Retrouver mes projets
- État : à corriger (grille de projets nommée « Mes pièces », sans recherche).
- Besoin : retrouver vite un projet, une main occupée.
- Comportement : « Mes projets » : recherche par nom, filtres Pièces · Bâtiment · Loisirs · Carnets, tri par date ou par nom, projets épinglés, « Refaire le dernier » en haut. Chaque écran a un retour qui ne perd rien ; quitter un scan demande « Garder en brouillon ? ».
- Règles et cas limites : les personnages gardés apparaissent aussi comme projets.
- Sécurité : les projets verrouillés par Face ID n'affichent pas de vignette.
- Critères d'acceptation : taper « bouchon » filtre la liste ; revenir des réglages au scan garde les points posés.
- Dépend de : F-38, F-48
- Priorité : utile
- Origine : hypothèse

### Comptes, profils et droits

### F-41 Mon compte avec e-mail validé
- État : à ajouter.
- Besoin : le client veut valider l'adresse e-mail de ses utilisateurs ; il faut savoir qui consomme l'IA en ligne et qui est abonné.
- Comportement : créer un compte (e-mail, mot de passe), lien de validation par e-mail, puis Face ID pour se reconnecter ; mot de passe perdu par e-mail. Réglages : offre, quota, déconnexion, « Supprimer mon compte et mes données ».
- Règles et cas limites : compte exigé seulement pour l'IA en ligne et l'abonnement. E-mails envoyés par le service d'envoi de mails du client.
- Sécurité : mot de passe jamais conservé en clair ; essais limités.
- Critères d'acceptation : l'e-mail de validation arrive ; un compte non validé ne peut pas demander l'IA en ligne ; « Supprimer mon compte » l'efface du serveur.
- Dépend de : F-51
- Priorité : indispensable
- Origine : demandé par le client ; détails : hypothèse

### Tunnel de vente, prix, paiement, factures

### F-42 Offres, abonnement et paiement
- État : à ajouter (après l'achat du compte Apple payant, avant la publication).
- Besoin : vendre Forge par abonnement.
- Comportement : Gratuit, sans compte : cœur objet et loisirs en local, avec exports ; premier objet ajusté offert. Pro 7,99 €/mois ou 59,99 €/an (7 jours d'essai sur l'annuel) : plus l'IA en ligne et le bâtiment. Atelier 24,99 €/mois par poste : Pro et carnets par client. Offre jamais au lancement ; « Pas maintenant ». Paiement, reçus, remboursements par l'App Store ; « Restaurer mes achats ».
- Règles et cas limites : retouches jamais payantes ; après résiliation, les projets restent. Un poste = un compte Apple.
- Sécurité : aucun numéro de carte vu par Forge.
- Critères d'acceptation : sans compte, un bouchon s'exporte ; le bâtiment affiche l'offre Pro ; « Restaurer » rétablit Pro.
- Dépend de : F-41
- Priorité : indispensable
- Origine : demandé par le client (grille déjà décidée) ; contenu des offres : hypothèse

### Après-vente

### F-43 Aide et « Signaler un problème »
- État : à ajouter (bannières d'aide pendant le scan existent).
- Besoin : se débrouiller seul, et prévenir quand ça ne marche pas.
- Comportement : fiches courtes : Comment bien scanner · Quelle matière · Ma pièce ne rentre pas · Me faire rembourser (renvoi vers Apple). « Signaler un problème » prépare un message avec la version, le modèle d'iPhone et le journal d'erreurs, envoyé par l'app Mail. Réglages → Diagnostic : journal local, scans réussis et ratés par mode.
- Règles et cas limites : journal limité à 30 jours.
- Sécurité : aucun scan joint sans accord.
- Critères d'acceptation : « Signaler un problème » ouvre un message déjà rempli ; Diagnostic affiche le nombre de scans ratés par mode.
- Dépend de : —
- Priorité : utile
- Origine : hypothèse

### Messages et notifications

### F-44 Notifications et e-mails
- État : à ajouter.
- Besoin : être prévenu sans surveiller l'écran.
- Comportement : notifications sur l'iPhone : « Ton modèle 3D est prêt », « Remplace la pièce provisoire ». E-mails par le service d'envoi de mails du client : validation d'adresse, mot de passe perdu, suppression de compte confirmée. Vibration à chaque point posé, son discret en fin de scan.
- Règles et cas limites : notifications demandées après la première attente longue ; calcul qui continue app fermée : à vérifier.
- Sécurité : e-mails authentifiés pour éviter les indésirables.
- Critères d'acceptation : une reconstruction finie app fermée déclenche la notification ; l'e-mail de validation arrive en boîte de réception.
- Dépend de : F-41, F-51
- Priorité : utile
- Origine : e-mails : demandé par le client ; notifications : hypothèse

### Page de vente, premiers clients, lancement, fidélisation

### F-45 Fiche App Store, preuves et fidélité
- État : à ajouter.
- Besoin : être trouvé et convaincre, sans site web public.
- Comportement : fiche App Store avec « iPhone Pro avec LiDAR » en première ligne, vidéo de 20 s (trou, scan, impression, ça rentre), captures avant/après, aucun logo de marque. Dans l'app : galerie « avant / après » proposée après un « Pile », partage d'un projet réussi, avis demandé seulement après un « Pile ». Pages obligatoires (confidentialité, conditions, contact) hébergées sur le sous-domaine de la console, sans site vitrine.
- Règles et cas limites : jamais « précision au millimètre », « conforme », « garanti ».
- Sécurité : la galerie reste sur l'iPhone sauf partage.
- Critères d'acceptation : la fiche ne contient aucune de ces promesses ; la demande d'avis n'apparaît qu'après un « Pile ».
- Dépend de : F-42, F-49, F-51
- Priorité : indispensable
- Origine : hypothèse

### Administration et statistiques

### F-51 Service en ligne de Forge
- État : à ajouter.
- Besoin : IA en ligne, comptes, e-mails et console demandent un service chez Hostinger.
- Comportement : sur un sous-domaine du domaine principal du client (par exemple forge.newvisionofapps.fr). Il relaie vers DeepSeek en gardant la clé, tient comptes et quotas, envoie les e-mails par mail-hub.newvisionofapps.fr, héberge console et pages obligatoires, envoie à l'app règles et listes standard, reçoit avec accord les compteurs anonymes « ça rentre ».
- Règles et cas limites : l'app marche sans lui, sauf IA en ligne et compte ; elle garde la dernière liste.
- Sécurité : connexion chiffrée ; ne répond qu'à l'app et aux comptes validés ; sauvegarde quotidienne.
- Critères d'acceptation : hors réseau, le cœur objet marche ; une liste changée dans la console arrive dans l'app à l'ouverture suivante.
- Dépend de : —
- Priorité : indispensable
- Origine : demandé par le client (Hostinger, son service d'e-mails) ; détails et noms : hypothèse

### F-46 Console : entrer en sécurité
- État : à ajouter.
- Besoin : une console web réservée au client, sur un sous-domaine de son domaine principal chez Hostinger.
- Comportement : un seul compte, à l'adresse du client. Première fois : lien d'activation à usage unique (24 h) par e-mail ; choix du mot de passe, puis clé d'accès Face ID. Ensuite : Face ID, ou mot de passe et code de double authentification. Mot de passe perdu par e-mail. Codes de secours.
- Règles et cas limites : aucune autre inscription ; blocage temporaire après 5 échecs ; sessions courtes.
- Sécurité : e-mail d'alerte à chaque nouvelle connexion ; journal des connexions.
- Critères d'acceptation : une seconde inscription est refusée ; une connexion depuis un nouvel appareil envoie l'alerte ; un code de secours rouvre l'accès.
- Dépend de : F-51
- Priorité : indispensable
- Origine : demandé par le client ; lien d'activation et codes de secours : hypothèse

### F-47 Console : piloter l'IA, les comptes et les ventes
- État : à ajouter.
- Besoin : gérer paiements, jetons d'IA DeepSeek, utilisateurs et abonnements.
- Comportement : sur ordinateur ou iPhone. Accueil : taux « ça rentre », dépense d'IA du mois sur budget, solde DeepSeek, abonnés, alertes. IA : demandes et coût par jour, plafond par personne, budget mensuel avec coupure automatique, interrupteur d'urgence, changement de clé. Comptes : offre, quota, blocage, suppression. Ventes : suivi seulement (l'App Store encaisse). Contenus : standards et règles du bâtiment, avec date de vérification.
- Règles et cas limites : aucune donnée de maison ni scan dans la console ; compteurs anonymes.
- Sécurité : clé jamais réaffichée.
- Critères d'acceptation : budget atteint, l'IA en ligne se coupe et une alerte arrive ; une règle changée se voit dans l'app.
- Dépend de : F-41, F-46, F-51
- Priorité : indispensable
- Origine : demandé par le client ; détails : hypothèse

### Sécurité et sauvegardes

### F-48 Protéger les données
- État : à corriger (les personnages sont visibles dans l'app Fichiers par quiconque a l'iPhone).
- Besoin : scans de personnes et de maisons sont sensibles.
- Comportement : promesse écrite « Rien ne quitte ton iPhone sans ton accord ». Scans de personnes et relevés de maisons rangés hors du dossier visible, verrouillables par Face ID. Photos brutes effacées après reconstruction. Bouton « Tout effacer ». Fichier importé abîmé refusé avec un message. Un éventuel modèle d'IA téléchargé : version figée et vérifiée.
- Règles et cas limites : côté service en ligne : partie 8.
- Sécurité : voir comportement.
- Critères d'acceptation : un personnage n'apparaît plus dans Fichiers ; Face ID est demandé pour un relevé verrouillé ; un fichier abîmé affiche un message sans fermer l'app.
- Dépend de : —
- Priorité : indispensable
- Origine : hypothèse

### Obligations légales et droits des tiers

### F-49 Avertissements, refus et textes légaux
- État : à corriger (une seule ligne « Pièces non structurelles » cachée dans Réglages).
- Besoin : protéger l'utilisateur et le client.
- Comportement : à l'export, une fois par projet : pas de pièce de freinage, direction, ceinture, siège enfant, coussin gonflable, carburant ; nourriture : « Usage court, rince à l'eau tiède » ; jouets : petits morceaux. Rappel : « Ne reproduis pas de logo, ne revends pas de copies de marque. » L'IA refuse armes et clés d'autrui. Bâtiment : « Forge aide à dessiner, sans vérifier structure, isolation ni règlement ; toi ou un professionnel validez. » Pages confidentialité, conditions, licences.
- Règles et cas limites : jamais le mot « alimentaire ».
- Sécurité : rien de plus.
- Critères d'acceptation : « plaquette de frein » dans Créer affiche un refus ; l'export d'un bouchon de bouteille affiche le message.
- Dépend de : F-51 (pages hébergées)
- Priorité : indispensable
- Origine : clause bâtiment : demandé par le client ; le reste : hypothèse

### Affichage sur téléphone

### F-50 Une main, des gants, un garage sombre
- État : à corriger (une trentaine de textes très petits ; message « pas de LiDAR » en bas de liste seulement).
- Besoin : l'iPhone tenu d'une main, l'autre sur l'objet, mains sales, peu de lumière.
- Comportement : actions en bas de l'écran, zones larges ; bouton lampe sur chaque écran de scan ; point posé aussi avec le bouton de volume ; loupe sous le doigt ; barre « OK » au-dessus du clavier numérique ; taille de texte de l'iPhone respectée ; alerte de chaleur et de batterie ; mode clair, accent orange.
- Règles et cas limites : la virgule est acceptée dans les cotes (« 12,5 »).
- Sécurité : rien de particulier.
- Critères d'acceptation : un point se pose avec le bouton de volume ; avec la plus grande taille de texte, aucun bouton n'est coupé ; « 12,5 » se saisit.
- Dépend de : —
- Priorité : utile
- Origine : hypothèse

## 7. Règles métier et données

**Principe de fabrication.** L'IA (locale ou DeepSeek) ne dessine jamais une pièce qui doit s'emboîter : elle remplit une fiche, le moteur construit aux cotes. Garde-fous du moteur quelle que soit l'IA : paroi d'au moins 1,2 mm, jeu entre −0,05 et 0,6 mm, pas de filet imprimé sous 6 mm, pièces de sécurité refusées. Toute valeur corrigée est annoncée.

**Jeu** (valeurs de départ par côté, buse de 0,4 mm, hypothèse tirée du spécialiste). Le chiffre vient du moteur : type d'emboîtement, matière, correction apprise dans Mon atelier.
| Choix affiché | Jeu |
|---|---|
| « Glisse librement » (couvercle, carénage) | 0,3 à 0,5 mm |
| « Tient sans forcer » (bouchon, cache posé ; défaut de Combler) | 0,1 à 0,2 mm |
| « Serré, ne bouge plus » | 0 à −0,05 mm, seulement après la plaque test |
| « Clipsé » (cache de voiture) | 0,2 mm sur le corps, bourrelet de 0,3 à 0,8 mm selon matière et épaisseur |
| « Articulé d'un bloc » (charnière, pince, poupée) | 0,2 à 0,3 mm |
Matière : PETG +0,05 à 0,1 mm de plus qu'en PLA ; souple (TPU) presque sans jeu ; ABS et ASA agrandis de 0,5 à 2 % pour compenser le retrait. Trous de vis et d'axes agrandis de 0,1 à 0,2 mm au diamètre par Forge (compensation à zéro dans le logiciel d'impression).

**Corrections après « ça rentre ? »** (hypothèse) :
- Forcé : jeu +0,1 mm ; Flotte : jeu −0,1 mm. Si le sens s'inverse (Forcé puis Flotte), le pas passe à 0,05 mm. Bornes : −0,05 et 0,6 mm ; à une borne, ou après 3 retouches sans « Pile », l'app demande une mesure au pied à coulisse.
- Clip lâche : bourrelet +0,1 mm, jusqu'à 0,8 mm ; au-delà, remesurer l'épaisseur de tôle.
- Cassée : « Où ? » Entre les couches : orientation changée (clip couché à plat). Ailleurs : paroi +0,4 mm jusqu'à 2 mm, remplissage d'au moins 40 %, et PETG ou ASA proposé à la place du PLA.
- Feutre : retrait local de 0,1 mm par retouche.
- La correction apprise par matière est la moyenne des corrections qui ont mené à « Pile ».

**Qualité.** Aucun modèle destiné à l'impression ne sort sans passer le contrôle qualité (F-54) : surface fermée et lisse, sans écailles ni morceaux flottants, parois d'au moins 1,2 mm.

**Cotes.** Toute cote a une origine : « scannée » (gris) ou « mesurée » (noir). Une cote mesurée n'est jamais écrasée. Toutes les cotes sont stockées en millimètres ; un bâtiment s'affiche en mètres et centimètres.

**Versions.** Chaque export crée une version numérotée avec sa raison. Une version ne remplace jamais la précédente. Corriger une pièce ne coûte jamais rien.

**Matière.** Voiture au soleil : ASA (ou ABS), jamais PLA ni PETG ; voiture à l'ombre : PETG ; maison : PLA ; souple : TPU. L'utilisateur peut passer outre, avec un avertissement.

**Bâtiment.** Le relevé est un brouillon de forme. Seuils affichés avec leur source et leur date de vérification, mis à jour depuis la console : au-dessus de 140 m² de surface de plancher, alerte ; au-dessus de 150 m², arrêt du dossier (architecte obligatoire). Le type de dossier est toujours « probable » ; la mairie fait foi. L'export des documents exige la case « J'ai vérifié ce plan », cochée par l'utilisateur ou après relecture d'un professionnel.

**IA.** L'IA locale d'abord, y compris pour les images : les modèles d'Apple intégrés à l'iPhone ; un modèle ouvert téléchargeable seulement si un essai sur l'iPhone du client le justifie. DeepSeek V4 seulement sur demande, avec un compte validé, l'offre Pro et un accord qui dit quoi et où. Texte et photos partent tels quels ; un scan ou un plan part en images rendues et en cotes écrites (aucun modèle DeepSeek ne lit un fichier 3D). Quota compté en demandes ; une demande échouée n'est pas décomptée ; budget mensuel global avec coupure.

**Données.**
| Donnée | Où | Durée |
|---|---|---|
| Projet (scan ou cotes, zone, fiche, consigne, versions, matière, vignette) | iPhone | jusqu'à suppression ; corbeille 30 jours |
| Photos brutes d'un scan complet | iPhone | effacées après reconstruction réussie |
| Carnet du véhicule | iPhone | jusqu'à suppression |
| Relevé de maison, terrain, documents du dossier | iPhone (l'adresse part seulement vers le cadastre et le portail de l'urbanisme) | jusqu'à suppression |
| Correction de l'imprimante par matière | iPhone | permanente |
| Compte (e-mail, offre, quota) | service en ligne (F-51) | jusqu'à suppression du compte |
| Demandes à l'IA en ligne | service en ligne : compteur et coût seulement, sans contenu | 12 mois (hypothèse) |
| Retours « ça rentre » | iPhone ; compteur anonyme vers le service en ligne avec accord | 12 mois (hypothèse) |
| Standards et règles du bâtiment | livrés avec l'app, mis à jour depuis la console par le service en ligne | dernière liste gardée |

**Textes de l'app à renommer** (règle de vocabulaire du client) :
| Texte actuel | Nouveau texte |
|---|---|
| Accueil : « Mes pièces » | « Mes projets » |
| Accueil : « Nouvelle pièce » | « Fabriquer » |
| Accueil : « Pas encore de pièce » | « Pas encore de projet » |
| Décor : « Scanne une pièce ou un objet, exporte-le pour ton jeu » | « Scanne une salle ou un objet, exporte-le pour ton jeu » |
| Scan complet : « Pose la pièce sur une table », « Détecter la pièce », « J'ai retourné la pièce », « Pièce scannée » | « Pose l'objet… », « Détecter l'objet », « J'ai retourné l'objet », « Objet scanné » |
| Import : « Pièce à retourner », « Pièce à copier », « Scanner la pièce » | « Objet à retourner », « Objet à copier », « Scanner l'objet » |
| Copier : « Refais une pièce à l'identique » | « Refais une pièce à l'identique à partir de ton objet » |
| Combler : « Créer la pièce (n) » | « Créer le bouchon » |
| Autorisation caméra : « la pièce ou le trou » | « l'objet, le trou, la personne, l'animal ou la salle à scanner » |
| « Pièce de 2 € » (repère d'échelle, prévu) | « Monnaie de 2 € » |
| Réglages : « Pièces non structurelles uniquement » | garder (c'est bien une pièce imprimée) |
| Carte « Photo → 3D » | supprimée |

## 8. Sécurité et obligations légales
- **Sur l'iPhone** : rien ne part sans accord ; scans de personnes et de maisons hors du dossier visible, verrouillables par Face ID ; photos brutes effacées ; « Tout effacer » (F-48).
- **Console** : un seul compte ; lien d'activation à usage unique ; mot de passe choisi à la première connexion ; double authentification ; clé d'accès Face ID ; codes de secours ; blocage après échecs ; sessions courtes ; alerte e-mail à chaque nouvelle connexion ; journal des connexions ; la session du sous-domaine n'est pas lisible par le site principal (F-46).
- **Messagerie du client** : elle devient la clé de tout (mot de passe perdu) ; elle doit avoir sa propre double authentification.
- **Service en ligne (F-51)** : connexion chiffrée, secrets hors du code, sauvegarde quotidienne, alerte au client s'il tombe.
- **Clé DeepSeek** : sur le service en ligne seulement, jamais affichée deux fois ; le serveur ne répond qu'à de vrais comptes validés ; crédit prépayé faible (perte maximale en cas de fuite) ; budget mensuel avec coupure ; la réponse de l'IA ne déclenche aucune action, elle remplit une fiche bornée.
- **Transfert vers la Chine** : accord explicite de chaque utilisateur, qui nomme DeepSeek et la Chine, avant le premier envoi de chaque type de données ; mention dans la politique de confidentialité ; vérification par un juriste avant la vente (protection des données européenne, RGPD).
- **Comptes** : suppression du compte et des données depuis l'app (règle Apple) ; politique de confidentialité ; registre des traitements.
- **Pièces de sécurité** : refusées par l'IA et rappelées à l'export (freinage, direction, ceinture, siège enfant, coussin gonflable, carburant, levage).
- **Contact alimentaire, jouets, personnes scannées, pièces de marque, objets dangereux** : voir F-49 et F-35.
- **Bâtiment** : clause « Forge aide à dessiner, l'utilisateur ou un professionnel relit et valide » ; Forge n'est jamais présenté comme auteur du projet ; blocage à 150 m² ; jamais « conforme », « garanti », « accepté par la mairie ». Une clause ne supprime pas toute responsabilité envers un consommateur en France : avis d'un juriste avant la vente.
- **App Store** : message caméra qui cite tous les usages ; fiche « données collectées » exacte ; accord explicite avant envoi à une IA tierce ; adresse et téléphone professionnels affichés pour un vendeur en Europe.

## 9. Contraintes données par le client
- iPhone seulement (modèles avec LiDAR), iOS 26 minimum, en français, tutoiement, mode clair, accent orange atelier.
- L'IA remplit une fiche ; le moteur construit aux cotes ; pas de forme inventée pour une pièce qui s'emboîte.
- IA locale d'abord, y compris pour les images ; DeepSeek V4, service officiel en Chine, en renfort, avec tout type de données (les scans et plans partent en images et cotes, faute de lecture des fichiers 3D).
- Compte Apple gratuit jusqu'à la publication : pas d'achat dans l'app, pas de connexion Apple, pas de nuage Apple ; export vers l'app Fichiers. Le compte payant n'est acheté qu'avant la publication, après des tests concluants.
- Livraison des versions par installation depuis le Mac du client, le week-end (il n'a son Mac que le week-end) ; l'app installée expire au bout de 7 jours.
- Pas de site web pour l'instant. Console d'administration seulement pour le client, sur un sous-domaine de son domaine principal chez Hostinger, un seul compte à son adresse.
- Mot de passe provisoire changé à la première connexion, « double modification », mot de passe perdu, Face ID.
- Les e-mails (validation d'adresse, mot de passe) passent par le service d'envoi de mails du client.
- Comptes utilisateurs avec adresse e-mail validée.
- Bâtiment compris dans Pro ; relecture et validation par l'utilisateur ou un professionnel ; clause de non-responsabilité.
- Vocabulaire : « pièce » = objet mécanique ; « salle », « niveau », « bâtiment » pour une maison ; « documents du dossier » pour la mairie.
- Cibles : bricoleurs, garagistes, carrossiers, artisans ; dentaire écarté.
- Prix : Gratuit, Pro 7,99 €/mois ou 59,99 €/an, Atelier 24,99 €/mois par poste.
- Les questions au client se posent en cartes à choix.
- Pas de dépendance extérieure non prévue ; préférence pour les outils d'Apple (un modèle d'IA ouvert seulement si un essai le justifie).

## 10. Hors périmètre
**Refusé par le client**
- Photo vers 3D (une seule photo transformée en volume, animal pris en photo puis animé), et donc le téléchargement du modèle photo de 840 Mo. Le scan de Copier par plusieurs photos combinées au LiDAR reste.
- DeepSeek limité au texte seul.
- Site web public.
- Dentaire.
- Bâtiment vendu à part (« dossier maison » à l'unité) : le client l'a mis dans Pro.

**Écarté par hypothèse**
- App sur iPad, ordinateur ou montre ; installation sur un iPhone sans LiDAR.
- Envoi d'un fichier 3D brut à DeepSeek (aucun de ses modèles ne le lit).
- Conseil de structure, d'isolation thermique, de conformité au règlement de la commune ; attestations réglementaires, étude de sol.
- Dossier de construction au-dessus de 150 m² de surface de plancher.
- Filetage imprimé sous 6 mm ; copie d'un filetage par scan.
- Vente d'objets physiques, suivi de colis, factures faites par Forge (Apple fait les reçus).
- Envoi direct à l'imprimante par le réseau.
- Galerie publique et communauté en ligne.

## 11. Priorités et dépendances
| Identifiant | Nom | Priorité | Dépend de | Signature |
|---|---|---|---|---|
| F-01 | Choisir ce que je veux faire | utile | F-03 | non |
| F-02 | Premier lancement et projet exemple | utile | F-38, F-25 | non |
| F-03 | Des mots clairs : pièce, objet, salle | indispensable | — | non |
| F-04 | Contrôle de fin : le parcours tient sur l'iPhone | indispensable | X-SCAN, F-06, F-08, F-16, F-17 | non |
| F-05 | Scan honnête : ce que vaut la mesure | indispensable | F-08 | oui (S2) |
| F-06 | Le scan raté devient un plan de mesure | indispensable | F-05, F-08 | oui (S2) |
| F-07 | L'empreinte en pâte | utile | F-08 | non |
| F-08 | Combler un trou | indispensable | F-25 | non |
| F-09 | Réparer avec une consigne | indispensable | F-08, F-27, F-28 | non |
| F-10 | Miroir : refaire le côté manquant | indispensable | X-SCAN, F-25 | non |
| F-11 | Copier un objet | indispensable | X-SCAN, F-15, F-25 | non |
| F-12 | Créer une pièce décrite en français | indispensable | F-27, F-25, F-28 | non |
| F-13 | Ajouter quelque chose à un objet | indispensable | F-11 (scan d'objet seulement), F-12, F-15, F-27, F-28 | oui (S3) |
| F-14 | Carénage en écailles qui laisse bouger | indispensable | F-13, F-35 | oui (S3) |
| F-15 | Les standards, et « n'imprime pas, ça existe en magasin » | indispensable | F-47 (mise à jour à distance seulement) | non |
| F-16 | Mon atelier : imprimante, matières, plaque test | indispensable | F-25 | non |
| F-17 | « Ça rentre ? » : ajuster après impression | indispensable | F-16, F-38, F-25 | oui (S1) |
| F-18 | Le feutre : retoucher là où ça frotte | indispensable | F-17 | oui (S1) |
| F-19 | Vérifier avant d'imprimer | utile | F-38, F-25 | non |
| F-20 | Matière, orientation et fiche de réglages | utile | F-16, F-25 | non |
| F-21 | Pièce provisoire puis définitive | utile | F-20, F-38 | non |
| F-22 | Pièce fusible | utile | F-20, F-49 | non |
| F-23 | Fiche de pose pendant l'impression | utile | F-10, F-38 | non |
| F-24 | La pièce porte sa recette | utile | F-38 | non |
| F-25 | Exporter vers l'app Fichiers | indispensable | F-38, F-54 | non |
| F-54 | Contrôle qualité avant export | indispensable | F-38 | non |
| F-26 | Carnet du véhicule | indispensable | F-38, F-11, F-42 (carnets par client seulement) | oui (S4) |
| F-27 | L'IA de l'iPhone d'abord | indispensable | — | non |
| F-28 | DeepSeek V4 en renfort, avec ton accord | indispensable | F-27, F-41, F-47, F-51 | non |
| F-29 | Relever ma maison | indispensable | F-38 | oui (S5) |
| F-30 | Confirmer les cotes de la maison | indispensable | F-29 | oui (S5) |
| F-31 | Plans cotés et surfaces | indispensable | F-30, F-47 (mise à jour des seuils) | oui (S5) |
| F-32 | Maquette imprimable de la maison | indispensable | F-31, F-25 | oui (S5) |
| F-33 | Imaginer une extension | indispensable | F-31, F-27, F-28, F-53 | non |
| F-34 | Préparer les documents du dossier de mairie | indispensable | F-31, F-47, F-49, F-53 | non |
| F-35 | Personne ou animal : figurine et personnage animé | indispensable | F-48, F-49 | non |
| F-36 | Poupée articulée | indispensable | F-35 | non |
| F-37 | Décor pour jeu vidéo | indispensable | F-03, F-29, F-35 | non |
| F-38 | Des projets complets, avec versions | indispensable | — | non |
| F-39 | Sauvegarder et restaurer mes projets | indispensable | F-38, F-48 | non |
| F-40 | Retrouver mes projets | utile | F-38, F-48 | non |
| F-41 | Mon compte avec e-mail validé | indispensable | F-51 | non |
| F-42 | Offres, abonnement et paiement | indispensable | F-41 | non |
| F-43 | Aide et « Signaler un problème » | utile | — | non |
| F-44 | Notifications et e-mails | utile | F-41, F-51 | non |
| F-45 | Fiche App Store, preuves et fidélité | indispensable | F-42, F-49, F-51 | non |
| F-46 | Console : entrer en sécurité | indispensable | F-51 | non |
| F-47 | Console : piloter l'IA, les comptes et les ventes | indispensable | F-41, F-46, F-51 | non |
| F-48 | Protéger les données | indispensable | — | non |
| F-49 | Avertissements, refus et textes légaux | indispensable | F-51 (pages hébergées) | non |
| F-50 | Une main, des gants, un garage sombre | utile | — | non |
| F-51 | Service en ligne de Forge | indispensable | — | non |
| F-52 | Imaginer une maison neuve | indispensable | F-31, F-27, F-28, F-53 | non |
| F-53 | Le terrain : cadastre et règlement de la commune | indispensable | — | non |
| X-SCAN | Réparation du scan (autre chantier, dépendance externe) | indispensable | — | non |

X-SCAN n'est pas construit ici. Critère pour le tenir pour livré : sur l'iPhone du client, 5 relevés de bord sur 5 donnent un contour, et 3 scans complets sur 3 donnent une forme à l'échelle.

## 12. Évolutions possibles
**Mises de côté**
- DeepSeek hébergé en Europe : proposé, non retenu par le client (il a choisi le service officiel). Solution de repli si le juriste refuse le transfert vers la Chine.
- Bâtiment réservé au client seul : non retenu (le client l'a mis dans Pro).

**Jamais montrées au client**
- Achat à l'unité (4,99 € la pièce, 12,99 € les 3), recharge de 100 demandes d'IA à 1,99 €, offre de fondateur (39,99 € l'an pour les 100 premiers), Atelier à l'année.
- Mètre ruban ou laser lu par la caméra ; ombre de l'extension sur le voisin, en vue caméra.
- Demandes d'IA offertes contre la photo d'une pièce posée.
- Cache pris sur une autre voiture identique ; pièce « greffée » qui épouse un objet ; adaptateur entre deux objets ; bouchon qui verse ou dose ; rail coulissant pour paquet.
- Détection d'une monnaie de 2 € ou d'une carte bancaire pour l'échelle.
- Impression à la demande par un partenaire, ou « je scanne et je te livre » ; « dessine-le pour moi » fait à la main.
- Bibliothèque de pièces partagées entre utilisateurs ; carnets partagés entre postes d'un atelier.
- Sauvegarde automatique dans le nuage d'Apple (après le compte payant).
- Envoi direct à l'imprimante.
- Découpe automatique d'une pièce ou d'une maquette trop grande en morceaux à tenons, en fiche à part (aujourd'hui une règle dans F-16 et F-32).
- Personnages : animations course, saut, attaque ; passage vers les squelettes standard des moteurs de jeu ; textures au lieu des couleurs ; pinceau pour repeindre une zone.

## 13. Hypothèses et questions ouvertes
**Hypothèses importantes (20)**
1. « Double modification » veut dire double authentification : un code en plus du mot de passe.
2. Le mot de passe provisoire de la console est remplacé par un lien d'activation à usage unique, valable 24 h, envoyé à l'adresse du client.
3. IA locale : modèles d'Apple intégrés à l'iPhone d'abord ; un modèle ouvert téléchargeable seulement si un essai sur l'iPhone 18 Pro Max du client le justifie.
4. Avant tout envoi à DeepSeek, chaque utilisateur voit ce qui part et où, et donne son accord ; refuser n'envoie rien.
5. DeepSeek : texte et photos tels quels (images lues par V4 Flash Vision, expérimentale depuis août 2026) ; scans et plans en images rendues et cotes écrites.
6. Le compte n'est exigé que pour l'IA en ligne et l'abonnement ; tout le reste marche sans compte.
7. Service en ligne sur un sous-domaine du domaine principal du client (par exemple forge.newvisionofapps.fr, nom à confirmer), e-mails envoyés par son service mail-hub.newvisionofapps.fr.
8. Les pages obligatoires (confidentialité, conditions, contact) sont hébergées par ce service, sans site vitrine.
9. Offre gratuite : sans compte, tout le cœur objet et les loisirs en local avec exports ; premier objet ajusté offert ; retouches jamais payantes ; IA en ligne, bâtiment et Atelier demandent un abonnement.
10. Un projet garde scan, réglages et versions (F-38) ; Mon atelier et la plaque test (F-16) servent de base au jeu.
11. Jeux et corrections chiffrés de la partie 7 (Forcé et Flotte ±0,1 mm puis demi-pas ; clip lâche ; cassée).
12. Le feutre (F-18) est faisable : un essai le vérifie avant de le promettre ; sinon, zone touchée au doigt.
13. Critère du contrôle de fin : 8 bouchons sur 10 au premier essai, trous de 15 à 80 mm, surface plate, PLA, après la plaque test.
14. Seuils : passage d'office au plan de mesure sous 15 mm ; alerte d'asymétrie au-delà de 2 mm ; petit objet standard sous 3 cm ; écart de cote de maison signalé au-delà de 10 cm ; plaque test de 10 minutes ; anneau d'essai de 3 à 5 mm.
15. Bâtiment : alerte à 140 m², arrêt à 150 m² de surface de plancher ; seuils de déclaration préalable à 20 et 40 m² ; règles de calcul des surfaces à vérifier dans les textes.
16. Cadastre et règlement de la commune tirés des données publiques en ligne ; sinon capture importée.
17. Quotas d'IA en ligne comptés en demandes ; budget global de 20 $ au départ avec coupure automatique.
18. Sauvegarde par archive dans Fichiers et rappel d'expiration à 7 jours ; anciens projets gardés en lecture seule.
19. Réparer reste un mode distinct de Combler.
20. Coûts et seuils de rentabilité (commission Apple 15 %, hébergement sans surcoût) ; données côté service gardées 12 mois.

**Questions ouvertes (à poser en cartes lors de la validation)**
1. « Double modification » : un code en plus du mot de passe, ou une confirmation en deux temps ?
2. Quelle imprimante, quelle taille de plateau, quelles matières as-tu ?
3. Réparer reste-t-il un mode à part, ou devient-il une consigne facultative dans Combler ?
4. Offre gratuite : que couvre exactement « premier objet ajusté offert », puisque le cœur objet est déjà gratuit ?
5. Le compte avec e-mail validé est-il obligatoire pour tous, ou seulement pour l'IA en ligne et l'abonnement ?
6. Le nom du sous-domaine du service en ligne te convient-il ?

## 14. Consignes pour skill-plan-dev
- **Premier chantier choisi par le client : que la pièce rentre.** Commencer par F-38, F-25, F-16, F-17, puis l'essai de faisabilité de F-18, avec F-05 et F-06 qui ne dépendent que de Combler (F-08), pas du scan en panne.
- **Réparation du scan** (Combler, Réparer, Miroir, Copier) : dépendance externe X-SCAN, menée dans un autre chantier, sans date. Ne pas la recoder. Critère pour la tenir pour livrée : sur l'iPhone du client, 5 relevés de bord sur 5 donnent un contour et 3 scans complets sur 3 donnent une forme à l'échelle. F-04 est le contrôle de fin du parcours, pas un préalable.
- **Idées signature à ne pas perdre** : S1 « ça rentre ? » et feutre ; S2 scan honnête et plan de mesure ; S3 Ajouter à un objet ; S4 carnet du véhicule ; S5 maison : relevé, plans, maquette.
- **Règles critiques** : l'IA remplit une fiche, le moteur construit ; garde-fous et corrections chiffrées de la partie 7 ; cotes grises et noires ; une version ne remplace jamais la précédente ; corriger n'est jamais payant ; IA locale d'abord, DeepSeek seulement avec accord ; clé DeepSeek jamais dans l'app ; blocage à 150 m² ; case « J'ai vérifié ce plan » ; vocabulaire pièce, objet, salle, niveau, bâtiment, documents du dossier.
- **Dépendances partielles** : la dépendance à F-28 de F-09, F-12, F-13, F-33 et F-52 ne vaut que pour le bouton « Demander à l'IA en ligne » ; celle de F-15, F-31 et F-34 à F-47 ne vaut que pour la mise à jour à distance (les listes sont d'abord livrées avec l'app) ; F-13 n'a besoin de F-11 que pour le scan d'objet (la pince s'en passe) ; F-26 n'a besoin de F-42 que pour les carnets par client.
- **Photo vers 3D** est supprimé : retirer la carte, l'écran et le téléchargement du modèle photo de 840 Mo ; le scan de Copier reste.
- **IA locale** : modèles d'Apple intégrés d'abord ; un modèle ouvert seulement après un essai concluant sur l'iPhone du client (licence vérifiée).
- **Ordre du bâtiment voulu par le client** : relever sa maison (F-29 à F-32), puis extension (F-33), puis maison neuve (F-52) ; documents du dossier (F-34) après la vérification des cotes.
- **Compte Apple** : gratuit jusqu'à la publication ; les versions sont livrées par installation depuis le Mac du client, le week-end, et l'app expire en 7 jours (d'où F-39). L'abonnement (F-42), la fiche App Store (F-45) et l'essai à distance attendent l'achat du compte payant, fait seulement après des tests concluants. Le service en ligne, la console, les comptes et DeepSeek peuvent servir au client seul avant.
- **À vérifier avant toute mise en vente**
  - Juriste : clause de responsabilité du bâtiment (elle ne protège pas de tout envers un consommateur) ; transfert de données vers la Chine et RGPD ; pièces de sécurité automobile et responsabilité de l'éditeur ; pièces de carrosserie protégées et logos ; scan de personnes et de mineurs.
  - Compte Apple payant pris, et inscription au programme de commission réduite.
  - Licences des modèles d'IA (modèles d'Apple, éventuel modèle ouvert, conditions de DeepSeek V4 pour une app vendue) ; statut expérimental de V4 Flash Vision.
  - Règles de l'App Store : accord avant envoi à une IA tierce, fiche des données collectées, message caméra, suppression du compte dans l'app, installation réservée aux iPhone avec LiDAR.
  - Statut d'entreprise, assurance professionnelle, adresse et téléphone professionnels affichés en Europe.
  - Contrôle de fin F-04 atteint (8 bouchons sur 10) et 10 objets imprimés essayés en vrai.

