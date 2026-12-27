// Point d'entrée de la fonction « forge » (Supabase Edge Functions).
// Clés lues dans les secrets de la fonction, saisis par le client dans le tableau de bord Supabase :
// FORGE_ADMIN_EMAIL, FORGE_MAILHUB_KEY, FORGE_DEEPSEEK_KEY (préfixe FORGE_ : le projet est partagé avec Devoirs). Aucune clé dans le code.
import { base } from "./base.ts";
import { traiter } from "./traiter.ts";

declare const EdgeRuntime: { waitUntil(t: Promise<unknown>): void } | undefined;

const env = (n: string) => Deno.env.get(n) || undefined;
const b = base(Deno.env.get("SUPABASE_DB_URL")!);

Deno.serve((requete) =>
  traiter(requete, {
    base: b,
    adresse: `${Deno.env.get("SUPABASE_URL")}/functions/v1/forge`,
    console: env("FORGE_CONSOLE_URL") ?? "https://forge.newvisionofapps.fr/",
    adminEmail: env("FORGE_ADMIN_EMAIL"),
    mailhub: env("FORGE_MAILHUB_KEY") ? { url: env("FORGE_MAILHUB_URL") ?? "https://mail-hub.newvisionofapps.fr", cle: env("FORGE_MAILHUB_KEY")! } : undefined,
    deepseek: env("FORGE_DEEPSEEK_KEY")
      ? { url: env("FORGE_DEEPSEEK_URL") ?? "https://api.deepseek.com", cle: env("FORGE_DEEPSEEK_KEY")!, modele: env("FORGE_DEEPSEEK_MODEL") ?? "deepseek-chat" }
      : undefined,
    enFond: (t) => typeof EdgeRuntime !== "undefined" ? EdgeRuntime.waitUntil(t) : void t,
  })
);
