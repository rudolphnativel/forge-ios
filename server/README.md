# Service en ligne de Forge (v0.006.00)

Une fonction Supabase Edge, `forge`, dans le projet Supabase « devoir-enfant », espace (schéma) `forge` uniquement.
Adresse : `https://ylopvewzwierhiwjuwsz.supabase.co/functions/v1/forge` (POST `{ "action": ... }`).

- Comptes de l'app (création, validation d'adresse, connexion, mot de passe perdu, suppression), IA en ligne relayée vers DeepSeek avec budget, plafonds et coupure d'urgence, contenus envoyés à l'app, compteurs anonymes « ça rentre ».
- Console : un seul compte (adresse dans le secret `FORGE_ADMIN_EMAIL`), activation par lien à usage unique, mot de passe + code à 6 chiffres (ou code de secours), blocage après 5 échecs, alerte e-mail à chaque nouvel appareil.
- Clés (DeepSeek, MailHub, adresse de la console) : se changent dans la console Forge, section « Clés des services », sans passer par Supabase. Elles sont chiffrées dans le coffre (vault) du projet sous les noms `FORGE_DEEPSEEK_KEY`, `FORGE_MAILHUB_KEY`, `FORGE_ADMIN_EMAIL` ; la table `forge.cles` ne garde que les 4 derniers caractères (fonctions `forge.cle_definir` / `forge.cle_lire`, réservées au serveur).
- À défaut, Forge reprend les clés saisies dans l'admin de New Vision of Apps (`DEEPSEEK_API_KEY`, `MAILHUB_API_KEY`, lecture seule). Un secret de fonction `FORGE_*` passe avant tout (secours). Aucune clé dans le code.
- Dépendance : `npm:postgres` (connexion directe à la base, le schéma n'est pas exposé à l'API publique).
- Tests : `cd server/functions/forge && deno test --allow-net --allow-env --allow-read`.
