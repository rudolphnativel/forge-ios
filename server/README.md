# Service en ligne de Forge (v0.006.00)

Une fonction Supabase Edge, `forge`, dans le projet Supabase « devoir-enfant », espace (schéma) `forge` uniquement.
Adresse : `https://ylopvewzwierhiwjuwsz.supabase.co/functions/v1/forge` (POST `{ "action": ... }`).

- Comptes de l'app (création, validation d'adresse, connexion, mot de passe perdu, suppression), IA en ligne relayée vers DeepSeek avec budget, plafonds et coupure d'urgence, contenus envoyés à l'app, compteurs anonymes « ça rentre ».
- Console : un seul compte (adresse dans le secret `FORGE_ADMIN_EMAIL`), activation par lien à usage unique, mot de passe + code à 6 chiffres (ou code de secours), blocage après 5 échecs, alerte e-mail à chaque nouvel appareil.
- Secrets à saisir par le client dans Supabase › Edge Functions › Secrets : `FORGE_ADMIN_EMAIL`, `FORGE_MAILHUB_KEY`, `FORGE_DEEPSEEK_KEY` (préfixe `FORGE_` : le projet est partagé avec Devoirs). Aucune clé dans le code.
- Dépendance : `npm:postgres` (connexion directe à la base, le schéma n'est pas exposé à l'API publique).
- Tests : `cd server/functions/forge && deno test --allow-net --allow-env --allow-read`.
