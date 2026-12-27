// Service en ligne de Forge (F-51, F-41, F-46, F-47, F-44, et le relais d'IA de F-28).
// Une seule fonction, une action par demande : { "action": "...", ... } en POST.
// L'app marche sans ce service ; il sert aux comptes, à l'IA en ligne, à la console et aux contenus à jour.

import * as C from "./courriels.ts";
import {
  aleatoire, codesDeSecours, empreinte, hacherMotDePasse, lireSession, motDePasseAcceptable,
  nouveauSecretTotp, signerSession, verifierMotDePasse, verifierTotp,
} from "./securite.ts";
import { type CleFaceId, verifierAssertion, verifierEnregistrement } from "./faceid.ts";

export interface Compte {
  id: string;
  email: string;
  password_hash: string;
  email_verified_at: string | null;
  plan: string;
  monthly_quota: number;
  blocked: boolean;
  failed_attempts: number;
  locked_until: string | null;
  created_at: string;
}

export interface Admin {
  password_hash: string | null;
  totp_secret: string | null;
  totp_pending: string | null;
  recovery_code_hashes: string[];
  failed_attempts: number;
  locked_until: string | null;
  activated_at: string | null;
  /** Mot de passe provisoire envoyé avec le lien d'activation (haché, 24 h, une fois). */
  temp_password_hash: string | null;
  /** Clés Face ID enregistrées (WebAuthn) et défi en cours « défi|expiration ». */
  passkeys: CleFaceId[];
  webauthn_challenge: string | null;
}

export interface ReglagesIa {
  monthly_budget_eur: number;
  per_account_daily_cap: number;
  emergency_off: boolean;
  budget_alert_month: string | null;
}

export type Jeton = "validation" | "mot_de_passe" | "activation" | "suppression";

/** Accès à l'espace « forge » de la base. */
export interface Base {
  cleSession(): Promise<string>;
  creerCompte(email: string, hash: string): Promise<Compte | null>;
  compteParEmail(email: string): Promise<Compte | null>;
  compteParId(id: string): Promise<Compte | null>;
  majCompte(id: string, champs: Partial<Compte>): Promise<void>;
  supprimerCompte(id: string): Promise<void>;
  comptes(): Promise<Compte[]>;
  creerJeton(type: Jeton, compte: string | null, pourAdmin: boolean, empreinte: string, expire: Date): Promise<void>;
  /** Consomme un jeton encore valable : rend son compte (ou "admin"), une seule fois. */
  prendreJeton(type: Jeton, empreinte: string): Promise<string | null>;
  admin(): Promise<Admin>;
  majAdmin(champs: Partial<Admin>): Promise<void>;
  noterConnexion(l: { ip: string; user_agent: string; method: string; success: boolean; new_device: boolean; device: string }): Promise<void>;
  appareilConnu(appareil: string): Promise<boolean>;
  reglagesIa(): Promise<ReglagesIa>;
  majReglagesIa(champs: Partial<ReglagesIa>): Promise<void>;
  depenseMois(): Promise<number>;
  demandesDuJour(compte: string): Promise<number>;
  demandesDuMois(compte: string): Promise<number>;
  noterDemandeIa(l: { account_id: string; kind: string; tokens_in: number; tokens_out: number; cost_eur: number }): Promise<void>;
  contenus(): Promise<{ key: string; value: unknown; verified_on: string | null; updated_at: string }[]>;
  majContenu(cle: string, valeur: unknown, verifieLe: string | null): Promise<void>;
  compter(mode: string, resultat: string): Promise<void>;
  tableau(): Promise<Record<string, unknown>>;
  /** Clés des services, chiffrées dans le coffre de Supabase. */
  lireCle(nom: string): Promise<string | null>;
  definirCle(nom: NomCle, valeur: string): Promise<void>;
  cles(): Promise<{ nom: string; fin: string; modifiee_le: string }[]>;
}

export type NomCle = "FORGE_DEEPSEEK_KEY" | "FORGE_MAILHUB_KEY" | "FORGE_ADMIN_EMAIL";

export interface Serveur {
  base: Base;
  /** Adresse publique de cette fonction, pour les liens des e-mails. */
  adresse: string;
  /** Page de la console, pour le lien d'activation. */
  console: string;
  adminEmail?: string;
  mailhub?: { url: string; cle: string };
  deepseek?: { url: string; cle: string; modele: string };
  appeler?: typeof fetch;
  maintenant?: () => number;
  enFond?: (t: Promise<unknown>) => void;
  /** D'où vient chaque clé (console Forge, admin partagée, secret Supabase), pour la console. */
  sources?: Record<string, string>;
  /** Oublie les clés gardées en mémoire après un changement depuis la console. */
  oublierCles?: () => void;
}

const CORS = {
  "access-control-allow-origin": "*", // aucun cookie : seul le jeton envoyé donne un droit
  "access-control-allow-headers": "authorization, content-type",
  "access-control-allow-methods": "GET, POST, OPTIONS",
};

const JOUR = 24 * 3600 * 1000;
const SESSION_COMPTE = 30 * JOUR;
const SESSION_ADMIN = 30 * 60 * 1000;
const ESSAIS = 5;
const BLOCAGE = 15 * 60 * 1000;

/** Prix DeepSeek en euros par million de jetons (entrée, sortie), à mettre à jour depuis la console. */
const PRIX_DEFAUT = { entree: 0.26, sortie: 1.05 };

export async function traiter(requete: Request, s: Serveur): Promise<Response> {
  if (requete.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
  const url = new URL(requete.url);
  // Liens des e-mails : une page HTML simple.
  if (requete.method === "GET") {
    const valider = url.searchParams.get("valider");
    if (valider) return await validerAdresse(valider, s);
    return page(200, "Forge", "Ce service sert l'app Forge et sa console.");
  }
  if (requete.method !== "POST") return refus(405, "methode", "Méthode non prise en charge.");
  let d: Record<string, unknown>;
  try {
    d = await requete.json();
  } catch {
    return refus(400, "demande", "Demande illisible.");
  }
  const autorisation = requete.headers.get("authorization");
  const ip = requete.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ?? "";
  const agent = requete.headers.get("user-agent") ?? "";
  try {
    switch (d.action) {
      // App : public
      case "contenus": return reponse(200, { contenus: await s.base.contenus() });
      case "compteur": return await compteur(d, s);
      case "compte-creer": return await compteCreer(d, s);
      case "compte-valider": return await compteValider(d, s);
      case "compte-connexion": return await compteConnexion(d, s);
      case "mot-de-passe-perdu": return await motDePassePerdu(d, s);
      case "mot-de-passe-changer": return await motDePasseChanger(d, s);
      // App : compte connecté
      case "compte": return await avecCompte(autorisation, s, async (c) => reponse(200, profil(c, await s.base.demandesDuMois(c.id))));
      case "compte-supprimer": return await avecCompte(autorisation, s, (c) => compteSupprimer(c, s));
      case "ia": return await avecCompte(autorisation, s, (c) => ia(c, d, s));
      // Console
      case "admin-etat": return reponse(200, { active: !!(await s.base.admin()).activated_at });
      case "admin-activation": return await adminActivation(s);
      case "admin-activer": return await adminActiver(d, s);
      case "admin-totp-confirmer": return await adminTotpConfirmer(d, s);
      case "admin-connexion": return await adminConnexion(d, ip, agent, s);
      case "admin-mot-de-passe-perdu": return await adminMotDePassePerdu(s);
      case "admin-reinitialiser": return await adminReinitialiser(d, s);
      case "admin-faceid-defi": return await adminFaceIdDefi(s);
      case "admin-faceid-options": return await avecAdmin(autorisation, s, () => adminFaceIdOptions(s));
      case "admin-faceid-ajouter": return await avecAdmin(autorisation, s, () => adminFaceIdAjouter(d, s));
      case "admin-faceid-supprimer": return await avecAdmin(autorisation, s, () => adminFaceIdSupprimer(d, s));
      case "admin-tableau": return await avecAdmin(autorisation, s, async () => {
        const a = await s.base.admin();
        return reponse(200, { ...(await s.base.tableau()), faceId: (a.passkeys ?? []).map((k) => ({ id: k.id, cree: k.cree })) });
      });
      case "admin-ia": return await avecAdmin(autorisation, s, () => adminIa(d, s));
      case "admin-cles": return await avecAdmin(autorisation, s, () => adminCles(s));
      case "admin-cle": return await avecAdmin(autorisation, s, () => adminCle(d, s));
      case "admin-comptes": return await avecAdmin(autorisation, s, async () => reponse(200, { comptes: (await s.base.comptes()).map((c) => profil(c)) }));
      case "admin-compte": return await avecAdmin(autorisation, s, () => adminCompte(d, s));
      case "admin-contenu": return await avecAdmin(autorisation, s, () => adminContenu(d, s));
      default: return refus(400, "demande", "Demande inconnue.");
    }
  } catch (e) {
    console.error("échec", (e as Error).message);
    return refus(500, "serveur", "Le serveur n'a pas pu répondre. Réessaie dans un instant.");
  }
}

const maintenant = (s: Serveur) => (s.maintenant ?? Date.now)();
const estAdresse = (v: unknown): v is string => typeof v === "string" && v.length <= 254 && /^[^\s@,;<>]+@[^\s@,;<>]+\.[^\s@,;<>]+$/.test(v.trim());
const propre = (e: string) => e.trim().toLowerCase();
const bloque = (jusqua: string | null, s: Serveur) => !!jusqua && new Date(jusqua).getTime() > maintenant(s);

function profil(c: Compte, demandesDuMois?: number) {
  return {
    id: c.id, email: c.email, valide: !!c.email_verified_at, offre: c.plan, quota: c.monthly_quota,
    bloque: c.blocked, cree: c.created_at, ...(demandesDuMois !== undefined && { demandesDuMois }),
  };
}

async function envoyerCourriel(s: Serveur, a: string, c: C.Courriel): Promise<string | null> {
  if (!s.mailhub) return "MailHub n'est pas réglé";
  return await C.envoyer(s.mailhub.url, s.mailhub.cle, a, c, s.appeler);
}

// MARK: Comptes de l'app (F-41)

async function compteCreer(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  if (!estAdresse(d.email)) return refus(422, "email", "Cette adresse e-mail n'est pas correcte.");
  if (!motDePasseAcceptable(d.motDePasse)) return refus(422, "mot_de_passe", "Choisis un mot de passe d'au moins 10 caractères.");
  const c = await s.base.creerCompte(propre(d.email), await hacherMotDePasse(d.motDePasse));
  // Même réponse si l'adresse existe déjà : on ne dit pas qui a un compte.
  if (c) {
    const jeton = aleatoire();
    await s.base.creerJeton("validation", c.id, false, await empreinte(jeton), new Date(maintenant(s) + JOUR));
    await envoyerCourriel(s, c.email, C.validation(`${s.console}#valider=${jeton}`));
  }
  return reponse(200, { message: "Regarde tes e-mails : un lien de validation vient de partir (pense aux indésirables)." });
}

async function validerAdresse(jeton: string, s: Serveur): Promise<Response> {
  const compte = await s.base.prendreJeton("validation", await empreinte(jeton));
  if (!compte || compte === "admin") return page(410, "Lien expiré", "Ce lien a déjà servi ou a expiré. Reconnecte-toi dans Forge pour en recevoir un autre.");
  await s.base.majCompte(compte, { email_verified_at: new Date(maintenant(s)).toISOString() });
  return page(200, "Adresse validée", "C'est bon ! Retourne dans Forge : l'IA en ligne est ouverte pour toi.");
}

/** Le lien de l'e-mail ouvre la page de Forge, qui envoie le jeton ici. */
async function compteValider(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  if (typeof d.jeton !== "string") return refus(400, "demande", "Demande incomplète.");
  const compte = await s.base.prendreJeton("validation", await empreinte(d.jeton));
  if (!compte || compte === "admin") return refus(410, "lien", "Ce lien a déjà servi ou a expiré. Reconnecte-toi dans Forge pour en recevoir un autre.");
  await s.base.majCompte(compte, { email_verified_at: new Date(maintenant(s)).toISOString() });
  return reponse(200, { message: "Adresse validée ! Retourne dans Forge : l'IA en ligne est ouverte pour toi." });
}

async function compteConnexion(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  const message = "Adresse ou mot de passe incorrect.";
  if (!estAdresse(d.email) || typeof d.motDePasse !== "string") return refus(401, "identifiants", message);
  const c = await s.base.compteParEmail(propre(d.email));
  if (!c) { await hacherMotDePasse(String(d.motDePasse), 1000); return refus(401, "identifiants", message); }
  if (bloque(c.locked_until, s)) return refus(429, "bloque", "Trop d'essais : réessaie dans 15 minutes.");
  if (!(await verifierMotDePasse(d.motDePasse, c.password_hash))) {
    const n = c.failed_attempts + 1;
    await s.base.majCompte(c.id, n >= ESSAIS
      ? { failed_attempts: 0, locked_until: new Date(maintenant(s) + BLOCAGE).toISOString() }
      : { failed_attempts: n });
    return refus(401, "identifiants", message);
  }
  if (c.blocked) return refus(403, "compte_bloque", "Ce compte est suspendu. Écris-nous depuis « Aide » dans Forge.");
  await s.base.majCompte(c.id, { failed_attempts: 0, locked_until: null });
  if (!c.email_verified_at) {
    const jeton = aleatoire();
    await s.base.creerJeton("validation", c.id, false, await empreinte(jeton), new Date(maintenant(s) + JOUR));
    await envoyerCourriel(s, c.email, C.validation(`${s.console}#valider=${jeton}`));
  }
  const session = await signerSession({ sub: c.id, exp: maintenant(s) + SESSION_COMPTE }, await s.base.cleSession());
  return reponse(200, { session, compte: profil(c) });
}

async function motDePassePerdu(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  if (!estAdresse(d.email)) return refus(422, "email", "Cette adresse e-mail n'est pas correcte.");
  const c = await s.base.compteParEmail(propre(d.email));
  if (c) {
    const code = String(crypto.getRandomValues(new Uint32Array(1))[0] % 1_000_000).padStart(6, "0");
    await s.base.creerJeton("mot_de_passe", c.id, false, await empreinte(`${c.id}:${code}`), new Date(maintenant(s) + 3600_000));
    await envoyerCourriel(s, c.email, C.motDePasse(code));
  }
  return reponse(200, { message: "Si cette adresse a un compte, un code vient de partir." });
}

async function motDePasseChanger(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  if (!estAdresse(d.email) || typeof d.code !== "string") return refus(400, "demande", "Demande incomplète.");
  if (!motDePasseAcceptable(d.motDePasse)) return refus(422, "mot_de_passe", "Choisis un mot de passe d'au moins 10 caractères.");
  const c = await s.base.compteParEmail(propre(d.email));
  const pris = c && await s.base.prendreJeton("mot_de_passe", await empreinte(`${c.id}:${d.code.trim()}`));
  if (!c || !pris) return refus(400, "code", "Ce code est faux ou a expiré.");
  await s.base.majCompte(c.id, { password_hash: await hacherMotDePasse(d.motDePasse), failed_attempts: 0, locked_until: null });
  return reponse(200, { message: "Mot de passe changé. Reconnecte-toi." });
}

async function avecCompte(autorisation: string | null, s: Serveur, f: (c: Compte) => Promise<Response>): Promise<Response> {
  const session = await lireSession(autorisation, await s.base.cleSession(), maintenant(s));
  if (!session || session.sub === "admin") return refus(401, "session", "Reconnecte-toi pour continuer.");
  const c = await s.base.compteParId(session.sub);
  if (!c) return refus(401, "session", "Ce compte n'existe plus.");
  return await f(c);
}

async function compteSupprimer(c: Compte, s: Serveur): Promise<Response> {
  await s.base.supprimerCompte(c.id);
  await envoyerCourriel(s, c.email, C.compteSupprime());
  return reponse(200, { message: "Ton compte et ses données sont effacés du serveur." });
}

async function compteur(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  const modes = ["fill", "repair", "mirror", "copy", "create", "addOn", "house"];
  const resultats = ["tooTight", "perfect", "tooLoose", "clipLoose", "brokeLayers", "brokeElsewhere"];
  if (!modes.includes(String(d.mode)) || !resultats.includes(String(d.resultat))) return refus(400, "demande", "Compteur inconnu.");
  await s.base.compter(String(d.mode), String(d.resultat));
  return reponse(200, {});
}

// MARK: IA en ligne (relais DeepSeek, avec budget et plafonds)

async function ia(c: Compte, d: Record<string, unknown>, s: Serveur): Promise<Response> {
  if (!c.email_verified_at) return refus(403, "adresse", "Valide d'abord ton adresse e-mail (le lien est dans tes e-mails).");
  if (c.blocked) return refus(403, "compte_bloque", "Ce compte est suspendu.");
  const r = await s.base.reglagesIa();
  if (r.emergency_off) return refus(503, "ia_coupee", "L'IA en ligne est en pause. L'assistant de l'iPhone reste disponible.");
  const depense = await s.base.depenseMois();
  if (depense >= r.monthly_budget_eur) {
    await alerterBudget(r, depense, s);
    return refus(503, "budget", "L'IA en ligne est en pause jusqu'au mois prochain. L'assistant de l'iPhone reste disponible.");
  }
  if ((await s.base.demandesDuJour(c.id)) >= r.per_account_daily_cap) return refus(429, "plafond_jour", "Tu as atteint le nombre de demandes du jour. Réessaie demain.");
  if ((await s.base.demandesDuMois(c.id)) >= c.monthly_quota) return refus(429, "quota", "Ton quota du mois est atteint.");
  if (!s.deepseek) return refus(503, "ia_absente", "L'IA en ligne n'est pas encore branchée.");
  const messages = Array.isArray(d.messages) ? d.messages.slice(-20) : null;
  if (!messages || messages.some((m) => typeof m?.content !== "string" || !["system", "user", "assistant"].includes(m?.role))) {
    return refus(400, "demande", "Demande incomplète.");
  }
  const rep = await (s.appeler ?? fetch)(`${s.deepseek.url}/chat/completions`, {
    method: "POST",
    headers: { authorization: `Bearer ${s.deepseek.cle}`, "content-type": "application/json" },
    body: JSON.stringify({ model: s.deepseek.modele, messages, max_tokens: 2000, ...(d.json === true && { response_format: { type: "json_object" } }) }),
    signal: AbortSignal.timeout(60_000),
  });
  const corps = await rep.json().catch(() => null);
  if (!rep.ok || !corps?.choices?.[0]?.message) return refus(502, "ia", "L'IA en ligne n'a pas répondu. Réessaie dans un instant.");
  const entree = Number(corps.usage?.prompt_tokens ?? 0), sortie = Number(corps.usage?.completion_tokens ?? 0);
  const cout = (entree * PRIX_DEFAUT.entree + sortie * PRIX_DEFAUT.sortie) / 1_000_000;
  await s.base.noterDemandeIa({ account_id: c.id, kind: String(d.type ?? "assistant").slice(0, 40), tokens_in: entree, tokens_out: sortie, cost_eur: cout });
  return reponse(200, { reponse: corps.choices[0].message.content });
}

async function alerterBudget(r: ReglagesIa, depense: number, s: Serveur) {
  const mois = new Date(maintenant(s)).toISOString().slice(0, 7);
  if (r.budget_alert_month === mois || !s.adminEmail) return;
  await s.base.majReglagesIa({ budget_alert_month: mois });
  await envoyerCourriel(s, s.adminEmail, C.alerteBudget(mois, `${depense.toFixed(2)} €`, `${Number(r.monthly_budget_eur).toFixed(2)} €`));
}

// MARK: Console (F-46, F-47)

/** Premier accès : un lien à usage unique part vers l'adresse du client. Aucune autre inscription possible. */
async function adminActivation(s: Serveur): Promise<Response> {
  const a = await s.base.admin();
  if (a.activated_at) return refus(409, "deja_active", "La console est déjà activée. Utilise « Mot de passe perdu » si besoin.");
  if (s.adminEmail) {
    const jeton = aleatoire();
    const provisoire = motDePasseProvisoire();
    await s.base.majAdmin({ temp_password_hash: await hacherMotDePasse(provisoire) });
    await s.base.creerJeton("activation", null, true, await empreinte(jeton), new Date(maintenant(s) + JOUR));
    await envoyerCourriel(s, s.adminEmail, C.activationConsole(`${s.console}#activation=${jeton}`, provisoire));
  }
  return reponse(200, { message: "Si l'adresse de la console est réglée, un lien d'activation vient de partir." });
}

/** Le lien d'activation donne le droit de choisir le mot de passe, puis de régler la double authentification. */
async function adminActiver(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  if (typeof d.jeton !== "string") return refus(400, "demande", "Demande incomplète.");
  if (!motDePasseAcceptable(d.motDePasse) || d.motDePasse.length < 12) return refus(422, "mot_de_passe", "Choisis un mot de passe d'au moins 12 caractères.");
  const avant = await s.base.admin();
  if (!(await verifierMotDePasse(String(d.provisoire ?? "").trim(), avant.temp_password_hash))) {
    return refus(401, "provisoire", "Le mot de passe provisoire ne correspond pas. Recopie-le depuis l'e-mail.");
  }
  if (d.motDePasse === String(d.provisoire).trim()) return refus(422, "mot_de_passe", "Choisis un mot de passe différent du provisoire.");
  const qui = await s.base.prendreJeton("activation", await empreinte(d.jeton));
  if (qui !== "admin") return refus(410, "lien", "Ce lien a déjà servi ou a expiré. Demande-en un autre.");
  const secret = nouveauSecretTotp();
  const codes = codesDeSecours();
  await s.base.majAdmin({
    password_hash: await hacherMotDePasse(d.motDePasse), totp_pending: secret, temp_password_hash: null,
    recovery_code_hashes: await Promise.all(codes.map((c) => empreinte(c))), failed_attempts: 0, locked_until: null,
  });
  const etiquette = encodeURIComponent("Forge console");
  return reponse(200, {
    totp: `otpauth://totp/${etiquette}?secret=${secret}&issuer=Forge&digits=6&period=30`,
    secret,
    codesDeSecours: codes,
    message: "Ajoute ce code à ton app d'authentification (Mots de passe de l'iPhone), puis tape le premier code à 6 chiffres.",
  });
}

async function adminTotpConfirmer(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  const a = await s.base.admin();
  if (!a.totp_pending || !(await verifierMotDePasse(String(d.motDePasse ?? ""), a.password_hash))) return refus(400, "etape", "Recommence l'activation.");
  if (!(await verifierTotp(a.totp_pending, d.code, maintenant(s)))) return refus(400, "code", "Ce code ne correspond pas. Vérifie l'heure de ton iPhone.");
  await s.base.majAdmin({ totp_secret: a.totp_pending, totp_pending: null, activated_at: new Date(maintenant(s)).toISOString() });
  // Session courte pour enregistrer Face ID juste après.
  const session = await signerSession({ sub: "admin", exp: maintenant(s) + SESSION_ADMIN }, await s.base.cleSession());
  return reponse(200, { message: "Console activée.", session });
}

async function adminConnexion(d: Record<string, unknown>, ip: string, agent: string, s: Serveur): Promise<Response> {
  const a = await s.base.admin();
  const appareil = await empreinte(`${agent}`);
  const noter = async (ok: boolean, methode: string) => {
    const nouveau = ok && !(await s.base.appareilConnu(appareil));
    await s.base.noterConnexion({ ip, user_agent: agent.slice(0, 300), method: methode, success: ok, new_device: nouveau, device: appareil });
    return nouveau;
  };
  if (!a.activated_at) return refus(409, "inactive", "Active d'abord la console avec le lien reçu par e-mail.");
  if (bloque(a.locked_until, s)) return refus(429, "bloque", "Trop d'essais : réessaie dans 15 minutes.");
  const mdpOk = await verifierMotDePasse(String(d.motDePasse ?? ""), a.password_hash);
  let methode = "totp";
  let secondOk = false;
  let codesRestants = a.recovery_code_hashes;
  let cles: CleFaceId[] | null = null;
  if (d.faceid && typeof d.faceid === "object") {
    methode = "faceid";
    const f = d.faceid as Record<string, string>;
    const [defi, exp] = (a.webauthn_challenge ?? "").split("|");
    await s.base.majAdmin({ webauthn_challenge: null });
    const cle = (a.passkeys ?? []).find((k) => k.id === f.id);
    if (cle && defi && Number(exp) > maintenant(s)) {
      try {
        const compteur = await verifierAssertion(f as never, cle, defi, origineConsole(s), rpConsole(s));
        cles = a.passkeys.map((k) => k.id === cle.id ? { ...k, compteur } : k);
        secondOk = true;
      } catch { secondOk = false; }
    }
  } else {
    secondOk = await verifierTotp(a.totp_secret, d.code, maintenant(s));
  }
  if (!secondOk && typeof d.code === "string" && /^[0-9a-f]{4}-[0-9a-f]{4}$/i.test(d.code.trim())) {
    const h = await empreinte(d.code.trim().toLowerCase());
    if (a.recovery_code_hashes.includes(h)) { secondOk = true; methode = "secours"; codesRestants = a.recovery_code_hashes.filter((x) => x !== h); }
  }
  if (!mdpOk || !secondOk) {
    const n = a.failed_attempts + 1;
    await s.base.majAdmin(n >= ESSAIS ? { failed_attempts: 0, locked_until: new Date(maintenant(s) + BLOCAGE).toISOString() } : { failed_attempts: n });
    await noter(false, methode);
    return refus(401, "identifiants", "Mot de passe ou code incorrect.");
  }
  await s.base.majAdmin({ failed_attempts: 0, locked_until: null, recovery_code_hashes: codesRestants, ...(cles && { passkeys: cles }) });
  if (await noter(true, methode) && s.adminEmail) {
    const quand = new Date(maintenant(s)).toLocaleString("fr-FR", { timeZone: "Europe/Paris" });
    const travail = envoyerCourriel(s, s.adminEmail, C.alerteConnexion(quand, agent || "appareil inconnu"));
    s.enFond ? s.enFond(travail) : await travail;
  }
  const session = await signerSession({ sub: "admin", exp: maintenant(s) + SESSION_ADMIN }, await s.base.cleSession());
  return reponse(200, { session, codesDeSecoursRestants: codesRestants.length });
}

async function adminMotDePassePerdu(s: Serveur): Promise<Response> {
  const a = await s.base.admin();
  if (a.activated_at && s.adminEmail) {
    const jeton = aleatoire();
    await s.base.creerJeton("mot_de_passe", null, true, await empreinte(jeton), new Date(maintenant(s) + 3600_000));
    await envoyerCourriel(s, s.adminEmail, C.reinitialisationConsole(`${s.console}#reinitialiser=${jeton}`));
  }
  return reponse(200, { message: "Si la console est activée, un lien vient de partir à son adresse." });
}

/** Mot de passe perdu : le lien reçu ET un code à 6 chiffres (ou de secours) sont exigés. */
async function adminReinitialiser(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  if (typeof d.jeton !== "string") return refus(400, "demande", "Demande incomplète.");
  if (!motDePasseAcceptable(d.motDePasse) || d.motDePasse.length < 12) return refus(422, "mot_de_passe", "Choisis un mot de passe d'au moins 12 caractères.");
  const a = await s.base.admin();
  let codes = a.recovery_code_hashes;
  let ok = await verifierTotp(a.totp_secret, d.code, maintenant(s));
  if (!ok && typeof d.code === "string") {
    const h = await empreinte(d.code.trim().toLowerCase());
    if (codes.includes(h)) { ok = true; codes = codes.filter((x) => x !== h); }
  }
  if (!ok) return refus(401, "code", "Code incorrect.");
  if ((await s.base.prendreJeton("mot_de_passe", await empreinte(d.jeton))) !== "admin") return refus(410, "lien", "Ce lien a déjà servi ou a expiré.");
  await s.base.majAdmin({ password_hash: await hacherMotDePasse(d.motDePasse), recovery_code_hashes: codes, failed_attempts: 0, locked_until: null });
  return reponse(200, { message: "Mot de passe changé. Connecte-toi." });
}

// MARK: Face ID (clés d'accès WebAuthn)

const DEFI_DUREE = 5 * 60 * 1000;
const origineConsole = (s: Serveur) => new URL(s.console).origin;
const rpConsole = (s: Serveur) => new URL(s.console).hostname;

async function nouveauDefi(s: Serveur): Promise<string> {
  const defi = b64uAleatoire();
  await s.base.majAdmin({ webauthn_challenge: `${defi}|${maintenant(s) + DEFI_DUREE}` });
  return defi;
}

function b64uAleatoire(): string {
  return btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32)))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/** Défi de connexion : public, il ne donne rien sans le mot de passe et Face ID. */
async function adminFaceIdDefi(s: Serveur): Promise<Response> {
  const a = await s.base.admin();
  if (!a.activated_at || !(a.passkeys ?? []).length) return reponse(200, { disponible: false });
  return reponse(200, { disponible: true, defi: await nouveauDefi(s), rpId: rpConsole(s), cles: a.passkeys.map((k) => k.id) });
}

async function adminFaceIdOptions(s: Serveur): Promise<Response> {
  const a = await s.base.admin();
  return reponse(200, { defi: await nouveauDefi(s), rpId: rpConsole(s), dejaEnregistrees: (a.passkeys ?? []).map((k) => k.id) });
}

async function adminFaceIdAjouter(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  const a = await s.base.admin();
  const [defi, exp] = (a.webauthn_challenge ?? "").split("|");
  await s.base.majAdmin({ webauthn_challenge: null });
  if (!defi || Number(exp) < maintenant(s)) return refus(400, "defi", "Recommence l'ajout de Face ID.");
  if (typeof d.attestationObject !== "string" || typeof d.clientDataJSON !== "string") return refus(400, "demande", "Demande incomplète.");
  try {
    const cle = await verifierEnregistrement({ attestationObject: d.attestationObject, clientDataJSON: d.clientDataJSON },
      defi, origineConsole(s), rpConsole(s), maintenant(s));
    const cles = [...(a.passkeys ?? []).filter((k) => k.id !== cle.id), cle].slice(-5);
    await s.base.majAdmin({ passkeys: cles });
    return reponse(200, { message: "Face ID est prêt : la prochaine fois, ton visage remplace le code à 6 chiffres." });
  } catch {
    return refus(400, "faceid", "Face ID n'a pas pu être ajouté. Réessaie depuis Safari sur l'iPhone.");
  }
}

async function adminFaceIdSupprimer(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  const a = await s.base.admin();
  await s.base.majAdmin({ passkeys: (a.passkeys ?? []).filter((k) => k.id !== d.id) });
  return reponse(200, { message: "Appareil retiré." });
}

/** Mot de passe provisoire lisible : 4 groupes de 4, sans caractères qui se confondent. */
function motDePasseProvisoire(): string {
  const alphabet = "abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  const o = crypto.getRandomValues(new Uint8Array(16));
  return [...o].map((x) => alphabet[x % alphabet.length]).join("").match(/.{4}/g)!.join("-");
}

async function avecAdmin(autorisation: string | null, s: Serveur, f: () => Promise<Response>): Promise<Response> {
  const session = await lireSession(autorisation, await s.base.cleSession(), maintenant(s));
  if (session?.sub !== "admin") return refus(401, "session", "Reconnecte-toi à la console.");
  return await f();
}

// MARK: Clés des services, réglées depuis la console (jamais affichées : seulement leurs 4 derniers caractères)

const CLES: Record<NomCle, string> = {
  FORGE_DEEPSEEK_KEY: "Clé DeepSeek",
  FORGE_MAILHUB_KEY: "Clé MailHub",
  FORGE_ADMIN_EMAIL: "Adresse de la console",
};

async function adminCles(s: Serveur): Promise<Response> {
  const enregistrees = new Map((await s.base.cles()).map((c) => [c.nom, c]));
  return reponse(200, {
    cles: (Object.keys(CLES) as NomCle[]).map((nom) => ({
      nom, libelle: CLES[nom], fin: enregistrees.get(nom)?.fin ?? null,
      modifieeLe: enregistrees.get(nom)?.modifiee_le ?? null, source: s.sources?.[nom] ?? "absente",
    })),
  });
}

async function adminCle(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  const nom = d.nom as NomCle;
  if (!(nom in CLES) || typeof d.valeur !== "string") return refus(400, "demande", "Demande incomplète.");
  const v = d.valeur.trim();
  if (nom === "FORGE_ADMIN_EMAIL" ? !estAdresse(v) : (v.length < 16 || v.length > 500 || /\s/.test(v))) {
    return refus(422, "valeur", nom === "FORGE_ADMIN_EMAIL" ? "Cette adresse e-mail n'est pas correcte." : "Cette clé n'a pas la bonne forme.");
  }
  const ancienne = s.adminEmail;
  await s.base.definirCle(nom, v);
  s.oublierCles?.();
  // Changer l'adresse de la console prévient l'ancienne adresse.
  if (nom === "FORGE_ADMIN_EMAIL" && ancienne && ancienne !== v) {
    await envoyerCourriel(s, ancienne, C.alerteAdresse(v));
  }
  return reponse(200, { message: `${CLES[nom]} enregistrée (se termine par ${v.slice(-4)}).` });
}

async function adminIa(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  const champs: Partial<ReglagesIa> = {};
  if (typeof d.budget === "number" && d.budget >= 0 && d.budget <= 10_000) champs.monthly_budget_eur = d.budget;
  if (typeof d.plafondJour === "number" && d.plafondJour >= 0 && d.plafondJour <= 1000) champs.per_account_daily_cap = Math.round(d.plafondJour);
  if (typeof d.coupure === "boolean") champs.emergency_off = d.coupure;
  if (Object.keys(champs).length) await s.base.majReglagesIa(champs);
  return reponse(200, { reglages: await s.base.reglagesIa(), depenseMois: await s.base.depenseMois() });
}

async function adminCompte(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  if (typeof d.id !== "string") return refus(400, "demande", "Demande incomplète.");
  if (d.supprimer === true) { await s.base.supprimerCompte(d.id); return reponse(200, { message: "Compte supprimé." }); }
  const champs: Partial<Compte> = {};
  if (typeof d.bloque === "boolean") champs.blocked = d.bloque;
  if (typeof d.offre === "string" && ["gratuit", "pro", "atelier"].includes(d.offre)) champs.plan = d.offre;
  if (typeof d.quota === "number" && d.quota >= 0 && d.quota <= 100_000) champs.monthly_quota = Math.round(d.quota);
  await s.base.majCompte(d.id, champs);
  return reponse(200, { message: "Compte mis à jour." });
}

async function adminContenu(d: Record<string, unknown>, s: Serveur): Promise<Response> {
  if (typeof d.cle !== "string" || !/^[a-z0-9_]{2,60}$/.test(d.cle) || d.valeur === undefined) return refus(400, "demande", "Demande incomplète.");
  const verifie = typeof d.verifieLe === "string" && /^\d{4}-\d{2}-\d{2}$/.test(d.verifieLe) ? d.verifieLe : null;
  await s.base.majContenu(d.cle, d.valeur, verifie);
  return reponse(200, { message: "Contenu enregistré : l'app le reçoit à sa prochaine ouverture." });
}

// MARK: Réponses

const refus = (status: number, erreur: string, message: string) => reponse(status, { erreur, message });

function reponse(status: number, corps: unknown): Response {
  return new Response(JSON.stringify(corps), { status, headers: { ...CORS, "content-type": "application/json; charset=utf-8" } });
}

function page(status: number, titre: string, texte: string): Response {
  const e = (t: string) => t.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);
  return new Response(`<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>${e(titre)}</title></head>
<body style="margin:0;font-family:-apple-system,Helvetica,Arial,sans-serif;background:#f6f3ee;color:#2a2622"><main style="max-width:480px;margin:15vh auto;padding:32px;background:#fff;border-radius:24px">
<p style="color:#e8772e;font-weight:700;margin:0 0 8px">Forge</p><h1 style="margin:0 0 12px;font-size:26px">${e(titre)}</h1><p style="font-size:18px;line-height:1.5">${e(texte)}</p></main></body></html>`,
    { status, headers: { "content-type": "text/html; charset=utf-8" } });
}
