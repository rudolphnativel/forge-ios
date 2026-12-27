import { assert, assertEquals } from "jsr:@std/assert@1";
import { codeTotp } from "./securite.ts";
import { type Admin, type Base, type Compte, type ReglagesIa, type Serveur, traiter } from "./traiter.ts";

function fausseBase() {
  const comptes = new Map<string, Compte>();
  const jetons: { type: string; compte: string | null; admin: boolean; h: string; exp: Date; pris: boolean }[] = [];
  const admin: Admin = { password_hash: null, totp_secret: null, totp_pending: null, recovery_code_hashes: [], failed_attempts: 0, locked_until: null, activated_at: null, temp_password_hash: null, passkeys: [], webauthn_challenge: null };
  const reglages: ReglagesIa = { monthly_budget_eur: 20, per_account_daily_cap: 2, emergency_off: false, budget_alert_month: null };
  const connexions: { device: string; success: boolean; new_device: boolean }[] = [];
  const demandes: { account_id: string; cost_eur: number }[] = [];
  const cles = new Map<string, { v: string; modifiee_le: string }>();
  let n = 0;
  const b: Base = {
    cleSession: async () => "cle-de-test",
    creerCompte: async (email, hash) => {
      if ([...comptes.values()].some((c) => c.email === email)) return null;
      const c: Compte = { id: `c${++n}`, email, password_hash: hash, email_verified_at: null, plan: "gratuit", monthly_quota: 20, blocked: false, failed_attempts: 0, locked_until: null, created_at: "2026-12-27" };
      comptes.set(c.id, c);
      return c;
    },
    compteParEmail: async (e) => [...comptes.values()].find((c) => c.email === e) ?? null,
    compteParId: async (id) => comptes.get(id) ?? null,
    majCompte: async (id, ch) => { Object.assign(comptes.get(id)!, ch); },
    supprimerCompte: async (id) => { comptes.delete(id); },
    comptes: async () => [...comptes.values()],
    creerJeton: async (type, compte, a, h, exp) => { jetons.push({ type, compte, admin: a, h, exp, pris: false }); },
    prendreJeton: async (type, h) => {
      const j = jetons.find((x) => x.type === type && x.h === h && !x.pris && x.exp.getTime() > Date.now());
      if (!j) return null;
      j.pris = true;
      return j.admin ? "admin" : j.compte;
    },
    admin: async () => ({ ...admin }),
    majAdmin: async (ch) => { Object.assign(admin, ch); },
    noterConnexion: async (l) => { connexions.push(l); },
    appareilConnu: async (d) => connexions.some((c) => c.device === d && c.success),
    reglagesIa: async () => ({ ...reglages }),
    majReglagesIa: async (ch) => { Object.assign(reglages, ch); },
    depenseMois: async () => demandes.reduce((s, d) => s + d.cost_eur, 0),
    demandesDuJour: async (c) => demandes.filter((d) => d.account_id === c).length,
    demandesDuMois: async (c) => demandes.filter((d) => d.account_id === c).length,
    noterDemandeIa: async (l) => { demandes.push(l); },
    contenus: async () => [{ key: "seuils_batiment", value: { architecte_m2: 150 }, verified_on: null, updated_at: "" }],
    majContenu: async () => {},
    compter: async () => {},
    tableau: async () => ({}),
    lireCle: async (nom) => cles.get(nom)?.v ?? null,
    definirCle: async (nom, v) => { cles.set(nom, { v, modifiee_le: "2026-12-27" }); },
    cles: async () => [...cles].map(([nom, c]) => ({ nom, fin: c.v.slice(-4), modifiee_le: c.modifiee_le })),
  };
  return { b, comptes, admin, reglages, connexions, demandes, cles };
}

function serveur(b: Base) {
  const courriels: { a: string; texte: string }[] = [];
  const appeler = (async (url: string | URL, init?: RequestInit) => {
    if (String(url).includes("send-mail")) {
      const c = JSON.parse(String(init!.body));
      courriels.push({ a: c.to, texte: c.text });
      return new Response(JSON.stringify({ sent: 1 }));
    }
    if (String(url).includes("chat/completions")) {
      return new Response(JSON.stringify({ choices: [{ message: { content: "Bonjour" } }], usage: { prompt_tokens: 1000, completion_tokens: 500 } }));
    }
    return new Response("{}", { status: 404 });
  }) as typeof fetch;
  const s: Serveur = {
    base: b, adresse: "https://exemple/forge", console: "https://console/", adminEmail: "admin@exemple.fr",
    mailhub: { url: "https://mail", cle: "k" }, deepseek: { url: "https://ds", cle: "k", modele: "m" }, appeler,
  };
  return { s, courriels };
}

const post = (s: Serveur, corps: unknown, session?: string, agent = "iPhone") =>
  traiter(new Request("https://exemple/forge", {
    method: "POST", body: JSON.stringify(corps),
    headers: { "content-type": "application/json", "user-agent": agent, ...(session && { authorization: `Bearer ${session}` }) },
  }), s);

Deno.test("un compte se crée, se valide par le lien, puis peut demander l'IA", async () => {
  const f = fausseBase();
  const { s, courriels } = serveur(f.b);
  assertEquals((await post(s, { action: "compte-creer", email: "Ana@Exemple.fr", motDePasse: "court" })).status, 422);
  assertEquals((await post(s, { action: "compte-creer", email: "Ana@Exemple.fr", motDePasse: "un bon mot de passe" })).status, 200);
  assertEquals(courriels.length, 1);
  const lien = courriels[0].texte.match(/valider=([0-9a-f]+)/)![1];
  const connexion = await (await post(s, { action: "compte-connexion", email: "ana@exemple.fr", motDePasse: "un bon mot de passe" })).json();
  assert(connexion.session);
  // Adresse non validée : l'IA est refusée.
  assertEquals((await post(s, { action: "ia", messages: [{ role: "user", content: "salut" }] }, connexion.session)).status, 403);
  assertEquals((await post(s, { action: "compte-valider", jeton: lien })).status, 200);
  assertEquals((await post(s, { action: "compte-valider", jeton: lien })).status, 410, "le lien ne sert qu'une fois");
  const ia = await post(s, { action: "ia", messages: [{ role: "user", content: "salut" }] }, connexion.session);
  assertEquals(ia.status, 200);
  assertEquals((await ia.json()).reponse, "Bonjour");
  // Plafond du jour (2 dans ces réglages).
  await post(s, { action: "ia", messages: [{ role: "user", content: "encore" }] }, connexion.session);
  assertEquals((await post(s, { action: "ia", messages: [{ role: "user", content: "trop" }] }, connexion.session)).status, 429);
});

Deno.test("une seconde inscription à la même adresse ne dit rien et n'envoie rien", async () => {
  const f = fausseBase();
  const { s, courriels } = serveur(f.b);
  await post(s, { action: "compte-creer", email: "a@b.fr", motDePasse: "un bon mot de passe" });
  const r = await post(s, { action: "compte-creer", email: "a@b.fr", motDePasse: "un autre mot de passe" });
  assertEquals(r.status, 200);
  assertEquals(courriels.length, 1);
  assertEquals(f.comptes.size, 1);
});

Deno.test("5 mauvais mots de passe bloquent le compte 15 minutes", async () => {
  const f = fausseBase();
  const { s } = serveur(f.b);
  await post(s, { action: "compte-creer", email: "a@b.fr", motDePasse: "un bon mot de passe" });
  for (let i = 0; i < 5; i++) assertEquals((await post(s, { action: "compte-connexion", email: "a@b.fr", motDePasse: "faux faux faux" })).status, 401);
  assertEquals((await post(s, { action: "compte-connexion", email: "a@b.fr", motDePasse: "un bon mot de passe" })).status, 429);
});

Deno.test("mot de passe perdu : le code reçu change le mot de passe une fois", async () => {
  const f = fausseBase();
  const { s, courriels } = serveur(f.b);
  await post(s, { action: "compte-creer", email: "a@b.fr", motDePasse: "un bon mot de passe" });
  await post(s, { action: "mot-de-passe-perdu", email: "a@b.fr" });
  const code = courriels.at(-1)!.texte.match(/\b(\d{6})\b/)![1];
  assertEquals((await post(s, { action: "mot-de-passe-changer", email: "a@b.fr", code, motDePasse: "nouveau mot de passe" })).status, 200);
  assertEquals((await post(s, { action: "mot-de-passe-changer", email: "a@b.fr", code, motDePasse: "encore un autre" })).status, 400);
  assertEquals((await post(s, { action: "compte-connexion", email: "a@b.fr", motDePasse: "nouveau mot de passe" })).status, 200);
});

Deno.test("supprimer mon compte l'efface du serveur", async () => {
  const f = fausseBase();
  const { s } = serveur(f.b);
  await post(s, { action: "compte-creer", email: "a@b.fr", motDePasse: "un bon mot de passe" });
  const { session } = await (await post(s, { action: "compte-connexion", email: "a@b.fr", motDePasse: "un bon mot de passe" })).json();
  assertEquals((await post(s, { action: "compte-supprimer" }, session)).status, 200);
  assertEquals(f.comptes.size, 0);
});

Deno.test("budget atteint : l'IA se coupe et une seule alerte part", async () => {
  const f = fausseBase();
  const { s, courriels } = serveur(f.b);
  await post(s, { action: "compte-creer", email: "a@b.fr", motDePasse: "un bon mot de passe" });
  await f.b.majCompte("c1", { email_verified_at: "2026-12-27" });
  const { session } = await (await post(s, { action: "compte-connexion", email: "a@b.fr", motDePasse: "un bon mot de passe" })).json();
  f.demandes.push({ account_id: "x", cost_eur: 25 });
  const avant = courriels.length;
  assertEquals((await post(s, { action: "ia", messages: [{ role: "user", content: "x" }] }, session)).status, 503);
  assertEquals((await post(s, { action: "ia", messages: [{ role: "user", content: "x" }] }, session)).status, 503);
  assertEquals(courriels.length, avant + 1);
  assertEquals(courriels.at(-1)!.a, "admin@exemple.fr");
});

Deno.test("console : activation par lien, double authentification, code de secours, alerte nouvel appareil", async () => {
  const f = fausseBase();
  const { s, courriels } = serveur(f.b);
  await post(s, { action: "admin-activation" });
  const jeton = courriels.at(-1)!.texte.match(/activation=([0-9a-f]+)/)![1];
  const provisoire = courriels.at(-1)!.texte.match(/\b(\w{4}-\w{4}-\w{4}-\w{4})\b/)![1];
  assertEquals((await post(s, { action: "admin-activer", jeton, provisoire: "faux", motDePasse: "mot de passe console" })).status, 401, "provisoire exigé");
  assertEquals((await post(s, { action: "admin-activer", jeton, provisoire, motDePasse: provisoire })).status, 422, "le provisoire ne reste pas");
  const act = await (await post(s, { action: "admin-activer", jeton, provisoire, motDePasse: "mot de passe console" })).json();
  assertEquals(act.codesDeSecours.length, 10);
  assertEquals((await post(s, { action: "admin-activer", jeton, provisoire, motDePasse: "mot de passe console" })).status, 401, "provisoire à usage unique");
  assertEquals((await post(s, { action: "admin-totp-confirmer", motDePasse: "mot de passe console", code: await codeTotp(act.secret) })).status, 200);
  assertEquals((await post(s, { action: "admin-activation" })).status, 409, "aucune seconde inscription");
  // Connexion : mot de passe + code.
  const sansCode = await post(s, { action: "admin-connexion", motDePasse: "mot de passe console", code: "000000" });
  assertEquals(sansCode.status, 401);
  const nb = courriels.length;
  const ok = await (await post(s, { action: "admin-connexion", motDePasse: "mot de passe console", code: await codeTotp(act.secret) }, undefined, "Mac")).json();
  assert(ok.session);
  assertEquals(courriels.length, nb + 1, "alerte de nouvel appareil");
  await post(s, { action: "admin-connexion", motDePasse: "mot de passe console", code: await codeTotp(act.secret) }, undefined, "Mac");
  assertEquals(courriels.length, nb + 1, "appareil connu : pas d'alerte");
  // Code de secours : une seule fois.
  const secours = act.codesDeSecours[0];
  assertEquals((await post(s, { action: "admin-connexion", motDePasse: "mot de passe console", code: secours }, undefined, "Mac")).status, 200);
  assertEquals((await post(s, { action: "admin-connexion", motDePasse: "mot de passe console", code: secours }, undefined, "Mac")).status, 401);
  // Une session de compte n'ouvre pas la console.
  assertEquals((await post(s, { action: "admin-tableau" }, "faux.jeton")).status, 401);
  assertEquals((await post(s, { action: "admin-tableau" }, ok.session)).status, 200);
});

// MARK: Face ID : une vraie clé P-256 joue le rôle de l'iPhone.

function cbor(v: unknown): Uint8Array {
  const tete = (type: number, n: number) => n < 24 ? [type << 5 | n] : n < 256 ? [type << 5 | 24, n] : [type << 5 | 25, n >> 8, n & 255];
  if (typeof v === "number") return new Uint8Array(v >= 0 ? tete(0, v) : tete(1, -1 - v));
  if (typeof v === "string") { const b = new TextEncoder().encode(v); return new Uint8Array([...tete(3, b.length), ...b]); }
  if (v instanceof Uint8Array) return new Uint8Array([...tete(2, v.length), ...v]);
  const m = v as Map<unknown, unknown>;
  return new Uint8Array([...tete(5, m.size), ...[...m].flatMap(([k, x]) => [...cbor(k), ...cbor(x)])]);
}

const b64 = (b: Uint8Array | ArrayBuffer) => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

function derDe(brut: Uint8Array): Uint8Array {
  const entier = (x: Uint8Array) => { let v = [...x]; while (v.length > 1 && v[0] === 0) v = v.slice(1); if (v[0] & 0x80) v = [0, ...v]; return [2, v.length, ...v]; };
  const corps = [...entier(brut.slice(0, 32)), ...entier(brut.slice(32))];
  return new Uint8Array([0x30, corps.length, ...corps]);
}

Deno.test("console : Face ID s'enregistre puis remplace le code à 6 chiffres", async () => {
  const f = fausseBase();
  const { s, courriels } = serveur(f.b);
  s.console = "https://forge.exemple.fr/";
  await post(s, { action: "admin-activation" });
  const texte = courriels.at(-1)!.texte;
  const jeton = texte.match(/activation=([0-9a-f]+)/)![1];
  const provisoire = texte.match(/\b(\w{4}-\w{4}-\w{4}-\w{4})\b/)![1];
  const act = await (await post(s, { action: "admin-activer", jeton, provisoire, motDePasse: "mot de passe console" })).json();
  const conf = await (await post(s, { action: "admin-totp-confirmer", motDePasse: "mot de passe console", code: await codeTotp(act.secret) })).json();
  assert(conf.session, "session pour ajouter Face ID");

  const paire = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const jwk = await crypto.subtle.exportKey("jwk", paire.publicKey);
  const deb = (t: string) => Uint8Array.from(atob(t.replace(/-/g, "+").replace(/_/g, "/") + "==".slice(0, (4 - t.length % 4) % 4)), (c) => c.charCodeAt(0));
  const rpHash = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode("forge.exemple.fr")));
  const idCle = crypto.getRandomValues(new Uint8Array(16));
  const cose = cbor(new Map<number, unknown>([[1, 2], [3, -7], [-1, 1], [-2, deb(jwk.x!)], [-3, deb(jwk.y!)]]));
  const options = await (await post(s, { action: "admin-faceid-options" }, conf.session)).json();
  const authReg = new Uint8Array([...rpHash, 0x45, 0, 0, 0, 0, ...new Uint8Array(16), 0, 16, ...idCle, ...cose]);
  const clientReg = new TextEncoder().encode(JSON.stringify({ type: "webauthn.create", challenge: options.defi, origin: "https://forge.exemple.fr" }));
  const att = cbor(new Map<string, unknown>([["fmt", "none"], ["authData", authReg], ["attStmt", new Map()]]));
  assertEquals((await post(s, { action: "admin-faceid-ajouter", attestationObject: b64(att), clientDataJSON: b64(clientReg) }, conf.session)).status, 200);
  assertEquals(f.admin.passkeys.length, 1);

  const signer = async (origine: string) => {
    const { defi } = await (await post(s, { action: "admin-faceid-defi" })).json();
    const auth = new Uint8Array([...rpHash, 0x05, 0, 0, 0, 0]);
    const client = new TextEncoder().encode(JSON.stringify({ type: "webauthn.get", challenge: defi, origin: origine }));
    const signe = new Uint8Array([...auth, ...new Uint8Array(await crypto.subtle.digest("SHA-256", client))]);
    const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, paire.privateKey, signe));
    return { id: b64(idCle), clientDataJSON: b64(client), authenticatorData: b64(auth), signature: b64(derDe(sig)) };
  };
  const ok = await post(s, { action: "admin-connexion", motDePasse: "mot de passe console", faceid: await signer("https://forge.exemple.fr") });
  assertEquals(ok.status, 200);
  assertEquals((await post(s, { action: "admin-connexion", motDePasse: "faux mot de passe", faceid: await signer("https://forge.exemple.fr") })).status, 401, "Face ID ne suffit pas sans le mot de passe");
  assertEquals((await post(s, { action: "admin-connexion", motDePasse: "mot de passe console", faceid: await signer("https://pirate.exemple") })).status, 401, "autre site refusé");
});

Deno.test("console : les clés se changent sans passer par Supabase et ne s'affichent jamais", async () => {
  const f = fausseBase();
  const { s, courriels } = serveur(f.b);
  let oubliees = 0;
  s.oublierCles = () => { oubliees++; };
  s.sources = { FORGE_DEEPSEEK_KEY: "admin New Vision of Apps" };
  await post(s, { action: "admin-activation" });
  const texte = courriels.at(-1)!.texte;
  const jeton = texte.match(/activation=([0-9a-f]+)/)![1];
  const provisoire = texte.match(/\b(\w{4}-\w{4}-\w{4}-\w{4})\b/)![1];
  const act = await (await post(s, { action: "admin-activer", jeton, provisoire, motDePasse: "mot de passe console" })).json();
  const { session } = await (await post(s, { action: "admin-totp-confirmer", motDePasse: "mot de passe console", code: await codeTotp(act.secret) })).json();

  assertEquals((await post(s, { action: "admin-cle", nom: "FORGE_DEEPSEEK_KEY", valeur: "sk-nouvelle-cle-0123456789" })).status, 401);
  assertEquals((await post(s, { action: "admin-cle", nom: "AUTRE", valeur: "sk-nouvelle-cle-0123456789" }, session)).status, 400);
  assertEquals((await post(s, { action: "admin-cle", nom: "FORGE_DEEPSEEK_KEY", valeur: "court" }, session)).status, 422);
  assertEquals((await post(s, { action: "admin-cle", nom: "FORGE_DEEPSEEK_KEY", valeur: "sk-nouvelle-cle-0123456789" }, session)).status, 200);
  assertEquals(f.cles.get("FORGE_DEEPSEEK_KEY")!.v, "sk-nouvelle-cle-0123456789");
  assertEquals(oubliees, 1);

  const liste = await (await post(s, { action: "admin-cles" }, session)).text();
  assert(!liste.includes("nouvelle-cle"), "la clé ne ressort jamais");
  assert(liste.includes("6789"));

  assertEquals((await post(s, { action: "admin-cle", nom: "FORGE_ADMIN_EMAIL", valeur: "pas une adresse" }, session)).status, 422);
  assertEquals((await post(s, { action: "admin-cle", nom: "FORGE_ADMIN_EMAIL", valeur: "nouvelle@exemple.fr" }, session)).status, 200);
  assertEquals(courriels.at(-1)!.a, "admin@exemple.fr", "l'ancienne adresse est prévenue");
});
