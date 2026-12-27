// Point d'entrée de la fonction « forge » (Supabase Edge Functions).
// Les clés (DeepSeek, MailHub, adresse de la console) se règlent dans la console Forge : elles sont chiffrées
// dans le coffre de Supabase. À défaut, Forge reprend les clés déjà saisies dans l'admin de New Vision of Apps
// (DEEPSEEK_API_KEY, MAILHUB_API_KEY). Un secret FORGE_* de la fonction passe avant tout. Aucune clé dans le code.
import { base } from "./base.ts";
import { type Serveur, traiter } from "./traiter.ts";

declare const EdgeRuntime: { waitUntil(t: Promise<unknown>): void } | undefined;

const env = (n: string) => Deno.env.get(n) || undefined;
const b = base(Deno.env.get("SUPABASE_DB_URL")!);

type Cles = Pick<Serveur, "adminEmail" | "mailhub" | "deepseek" | "sources">;
let memoire: { t: number; cles: Cles } | null = null;

/** Lit les clés (gardées une minute en mémoire). */
async function cles(): Promise<Cles> {
  if (memoire && Date.now() - memoire.t < 60_000) return memoire.cles;
  const sources: Record<string, string> = {};
  const trouver = async (nom: string, partagee?: string) => {
    if (env(nom)) { sources[nom] = "secret Supabase"; return env(nom); }
    const v = await b.lireCle(nom).catch(() => null);
    if (v) { sources[nom] = "console Forge"; return v; }
    if (partagee) {
      const p = await b.lireCle(partagee).catch(() => null);
      if (p) { sources[nom] = "admin New Vision of Apps"; return p; }
    }
    sources[nom] = "absente";
    return undefined;
  };
  const [deepseek, mailhub, adminEmail] = await Promise.all([
    trouver("FORGE_DEEPSEEK_KEY", "DEEPSEEK_API_KEY"),
    trouver("FORGE_MAILHUB_KEY", "MAILHUB_API_KEY"),
    trouver("FORGE_ADMIN_EMAIL"),
  ]);
  const c: Cles = {
    adminEmail,
    mailhub: mailhub ? { url: env("FORGE_MAILHUB_URL") ?? "https://mail-hub.newvisionofapps.fr", cle: mailhub } : undefined,
    deepseek: deepseek
      ? { url: env("FORGE_DEEPSEEK_URL") ?? "https://api.deepseek.com", cle: deepseek, modele: env("FORGE_DEEPSEEK_MODEL") ?? "deepseek-chat" }
      : undefined,
    sources,
  };
  memoire = { t: Date.now(), cles: c };
  return c;
}

Deno.serve(async (requete) =>
  traiter(requete, {
    base: b,
    adresse: `${Deno.env.get("SUPABASE_URL")}/functions/v1/forge`,
    console: env("FORGE_CONSOLE_URL") ?? "https://forge.newvisionofapps.fr/",
    ...(await cles()),
    oublierCles: () => { memoire = null; },
    enFond: (t) => typeof EdgeRuntime !== "undefined" ? EdgeRuntime.waitUntil(t) : void t,
  })
);
