// Outils de sécurité du service Forge : mots de passe, jetons, sessions signées, codes à 6 chiffres (TOTP).
// Uniquement WebCrypto : aucune dépendance.

const enc = new TextEncoder();

export const hex = (b: ArrayBuffer | Uint8Array) =>
  [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");

export function aleatoire(octets = 32): string {
  return hex(crypto.getRandomValues(new Uint8Array(octets)));
}

/** Empreinte d'un jeton à usage unique : la base ne garde jamais le jeton lui-même. */
export async function empreinte(jeton: string): Promise<string> {
  return hex(await crypto.subtle.digest("SHA-256", enc.encode(jeton)));
}

const ITERATIONS = 210_000;

/** Mot de passe → « pbkdf2$iterations$sel$hash ». Jamais conservé en clair. */
export async function hacherMotDePasse(mdp: string, iterations = ITERATIONS): Promise<string> {
  const sel = crypto.getRandomValues(new Uint8Array(16));
  return `pbkdf2$${iterations}$${hex(sel)}$${await pbkdf2(mdp, sel, iterations)}`;
}

export async function verifierMotDePasse(mdp: string, stocke: string | null | undefined): Promise<boolean> {
  if (!stocke) return false;
  const [algo, it, selHex, attendu] = stocke.split("$");
  if (algo !== "pbkdf2" || !selHex || !attendu) return false;
  const sel: Uint8Array<ArrayBuffer> = new Uint8Array(selHex.match(/../g)!.map((h) => parseInt(h, 16)));
  return egal(await pbkdf2(mdp, sel, Number(it)), attendu);
}

async function pbkdf2(mdp: string, sel: Uint8Array<ArrayBuffer>, iterations: number): Promise<string> {
  const cle = await crypto.subtle.importKey("raw", enc.encode(mdp), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt: sel, iterations }, cle, 256);
  return hex(bits);
}

/** Comparaison en temps constant. */
export function egal(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

/** Règle commune des mots de passe : 10 caractères au moins. */
export const motDePasseAcceptable = (m: unknown): m is string => typeof m === "string" && m.length >= 10 && m.length <= 200;

// MARK: Sessions signées

export interface Session {
  /** « admin » ou l'identifiant du compte. */
  sub: string;
  exp: number;
}

const b64url = (b: Uint8Array) => btoa(String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const deB64url = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));

async function hmac(cle: string, donnee: string): Promise<Uint8Array> {
  const k = await crypto.subtle.importKey("raw", enc.encode(cle), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", k, enc.encode(donnee)));
}

export async function signerSession(s: Session, cle: string): Promise<string> {
  const corps = b64url(enc.encode(JSON.stringify(s)));
  return `${corps}.${b64url(await hmac(cle, corps))}`;
}

export async function lireSession(jeton: string | null | undefined, cle: string, maintenant = Date.now()): Promise<Session | null> {
  if (!jeton) return null;
  const [corps, sig] = jeton.replace(/^Bearer /, "").split(".");
  if (!corps || !sig) return null;
  if (!egal(b64url(await hmac(cle, corps)), sig)) return null;
  try {
    const s = JSON.parse(new TextDecoder().decode(deB64url(corps))) as Session;
    return typeof s.sub === "string" && typeof s.exp === "number" && s.exp > maintenant ? s : null;
  } catch {
    return null;
  }
}

// MARK: Double authentification (RFC 6238, codes à 6 chiffres toutes les 30 s)

const B32 = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

export function base32(octets: Uint8Array): string {
  let bits = 0, valeur = 0, sortie = "";
  for (const o of octets) {
    valeur = (valeur << 8) | o;
    bits += 8;
    while (bits >= 5) { sortie += B32[(valeur >>> (bits - 5)) & 31]; bits -= 5; }
  }
  if (bits > 0) sortie += B32[(valeur << (5 - bits)) & 31];
  return sortie;
}

export function deBase32(s: string): Uint8Array<ArrayBuffer> {
  const propre = s.toUpperCase().replace(/[^A-Z2-7]/g, "");
  let bits = 0, valeur = 0;
  const sortie: number[] = [];
  for (const c of propre) {
    valeur = (valeur << 5) | B32.indexOf(c);
    bits += 5;
    if (bits >= 8) { sortie.push((valeur >>> (bits - 8)) & 255); bits -= 8; }
  }
  return new Uint8Array(sortie);
}

export const nouveauSecretTotp = () => base32(crypto.getRandomValues(new Uint8Array(20)));

export async function codeTotp(secret: string, instant = Date.now(), pas = 30): Promise<string> {
  const compteur = Math.floor(instant / 1000 / pas);
  const msg = new Uint8Array(8);
  new DataView(msg.buffer).setBigUint64(0, BigInt(compteur));
  const k = await crypto.subtle.importKey("raw", deBase32(secret), { name: "HMAC", hash: "SHA-1" }, false, ["sign"]);
  const h = new Uint8Array(await crypto.subtle.sign("HMAC", k, msg));
  const o = h[h.length - 1] & 15;
  const n = ((h[o] & 127) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
  return String(n % 1_000_000).padStart(6, "0");
}

/** Accepte le code de la période en cours et de ses deux voisines (décalage d'horloge). */
export async function verifierTotp(secret: string | null | undefined, code: unknown, instant = Date.now()): Promise<boolean> {
  if (!secret || typeof code !== "string" || !/^\d{6}$/.test(code.trim())) return false;
  for (const d of [-1, 0, 1]) if (egal(await codeTotp(secret, instant + d * 30_000), code.trim())) return true;
  return false;
}

/** Dix codes de secours « xxxx-xxxx », montrés une seule fois. */
export function codesDeSecours(n = 10): string[] {
  return Array.from({ length: n }, () => {
    const h = aleatoire(4);
    return `${h.slice(0, 4)}-${h.slice(4)}`;
  });
}
