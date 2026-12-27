# Plan de développement : Forge
Spécification : specification.md, validée le 27/12/2026 (le client a demandé d'avancer sans l'attendre)
Plan : validé le 27/12/2026 par délégation (« continue sans moi » : passe tout jusqu'à la v1.0 exclue)
Version en cours : v0.001.00
Adresse d'essai : l'app Forge installée sur l'iPhone 18 Pro Max du client depuis son Mac (branche `claude/project-thread-bzvvoi` puis `main` du dépôt privé). Console web : sous-domaine d'essai protégé par code, à créer en v0.006.00.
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

Seuls endroits où écrire : dépôt `rudolphnativel/forge-ios` ; dossier partagé `projets/forge/`. Supabase et Hostinger : lister les projets et sites existants en v0.006.00 avant toute écriture, et n'écrire que dans ce qui sera créé pour Forge.
Le fil « essais sur l'iPhone » corrige le scan sur `main` (fichiers CaptureView, ScanEdgeView, OpeningScanView, ScanKit) : ce plan n'y touche pas.

## 3. Vue d'ensemble
| Version | Ce qui arrive | Identifiants | Statut |
|---|---|---|---|
| v0.001.00 | Des projets qui se corrigent : mots clairs, versions, contrôle qualité, « Ça rentre ? », Mon atelier et plaque test | F-03, F-38, F-54, F-25, F-16, F-17, F-08 | en cours |
| v0.002.00 | Le scan honnête : ce que vaut la mesure, plan de mesure, empreinte, vérifier avant d'imprimer, matière et réglages, mode garage | F-05, F-06, F-07, F-19, F-20, F-50, F-27 | à faire |
| v0.003.00 | Le feutre et les modes objets complets : Réparer, Miroir, Copier, données protégées, avertissements, provisoire, fusible | F-18, F-09, F-10, F-11, F-48, F-49, F-21, F-22 | à faire |
| v0.004.00 | Ajouter à un objet : accueil par envies, standards, Créer, Ajouter, carénage, personne ou animal | F-01, F-02, F-15, F-12, F-13, F-35, F-14 | à faire |
| v0.005.00 | Mes projets pour longtemps : sauvegarde, recherche, recette gravée, fiche de pose, carnet du véhicule, poupée, aide | F-39, F-40, F-24, F-23, F-26, F-36, F-43 | à faire |
| v0.006.00 | Service en ligne, console sécurisée, comptes, e-mails | F-51, F-46, F-41, F-47, F-44 | à faire |
| v0.007.00 | DeepSeek V4 en renfort et abonnement (mode essai) | F-28, F-42 | à faire |
| v0.008.00 | Ma maison : relevé, cotes, plans, maquette, décor de jeu | F-29, F-30, F-31, F-32, F-37 | à faire |
| v0.009.00 | Projets de maison : terrain, extension, maison neuve, documents du dossier | F-53, F-33, F-52, F-34 | à faire |
| v0.010.00 | Dernier jalon : fiche App Store, contrôle de fin, contrôle complet sécurité et légal | F-45, F-04 | à faire |
| v1.0 | Publication sur l'App Store | toutes | à faire |

Ouverture anticipée possible : v0.010.00 (première version où tout l'indispensable est livré).

## 4. Détail des versions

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

Versions suivantes (résumé) : v0.004.00 ajoute le mode « Ajouter à un objet » et l'accueil par envies ; v0.005.00 rend les projets durables (sauvegarde, carnet du véhicule, poupée) ; v0.006.00 à v0.007.00 posent le service en ligne, la console, les comptes, DeepSeek et l'abonnement ; v0.008.00 à v0.009.00 la maison ; v0.010.00 la fiche App Store et les contrôles finaux.

### Critères terminés plus tard
| Fonctionnalité | Critère | Version qui le termine |
|---|---|---|
| F-09, F-12, F-13 | bouton « Demander à l'IA en ligne » | v0.007.00 (F-28) |
| F-15 | mise à jour des standards à distance | v0.006.00 (F-47) |
| F-49 | pages légales hébergées | v0.006.00 (F-51) |
| F-26 | carnets par client de l'offre Atelier | v0.007.00 (F-42) |
| F-31 | seuils mis à jour depuis la console | v0.006.00 (F-47) |
| F-10, F-11 | essais réels de scan | correction du scan (autre fil) |

## 5. Tests passés à refaire avant la v1.0
(aucun pour l'instant)

## 6. Questions renvoyées et idées nouvelles
- « Double modification » de la console : hypothèse double authentification (à confirmer avant v0.006.00).
- Imprimante, plateau et matières du client : à demander avant v0.002.00 (valeurs moyennes en attendant).
- Nom du sous-domaine : à confirmer avant v0.006.00.

## 7. Plus tard
Achat à l'unité, recharge de demandes, offre fondateur ; rotules de poupée ; retargeting d'animations.

## 8. Journal des livraisons
| Date | Version | Réponse du client | Tests réussis / demandés | Contrôles faits et non faits |
|---|---|---|---|---|

Document réalisé avec la méthode skill-plan-dev, © 2026 Rudolph Nativel.
