// Face ID pour la console (F-46) : clés d'accès WebAuthn, vérifiées ici sans dépendance (WebCrypto seulement).
// L'iPhone garde la clé privée ; le serveur ne garde que la clé publique (P-256) et un compteur.

const enc = new TextEncoder();

export const b64u = (b: Uint8Array | ArrayBuffer) =>
  btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

export function deB64u(s: string): Uint8Array<ArrayBuffer> {
  const t = s.replace(/-/g, "+").replace(/_/g, "/");
  const bin = atob(t + "=".repeat((4 - (t.length % 4)) % 4));
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

export interface CleFaceId {
  id: string;
  x: string;
  y: string;
  compteur: number;
  cree: string;
}

// MARK: CBOR minimal (ce qu'utilise WebAuthn : entiers, octets, textes, tableaux, tables)

export function lireCbor(o: Uint8Array, depart = 0): { valeur: unknown; fin: number } {
  let p = depart;
  const tete = o[p++];
  const type = tete >> 5;
  let info = tete & 31;
  let n: number;
  if (info < 24) n = info;
  else if (info === 24) n = o[p++];
  else if (info === 25) { n = (o[p] << 8) | o[p + 1]; p += 2; }
  else if (info === 26) { n = ((o[p] << 24) >>> 0) + (o[p + 1] << 16) + (o[p + 2] << 8) + o[p + 3]; p += 4; }
  else throw new Error("CBOR non pris en charge");
  switch (type) {
    case 0: return { valeur: n, fin: p };
    case 1: return { valeur: -1 - n, fin: p };
    case 2: return { valeur: o.slice(p, p + n), fin: p + n };
    case 3: return { valeur: new TextDecoder().decode(o.slice(p, p + n)), fin: p + n };
    case 4: {
      const t: unknown[] = [];
      for (let i = 0; i < n; i++) { const r = lireCbor(o, p); t.push(r.valeur); p = r.fin; }
      return { valeur: t, fin: p };
    }
    case 5: {
      const m = new Map<unknown, unknown>();
      for (let i = 0; i < n; i++) {
        const k = lireCbor(o, p); const v = lireCbor(o, k.fin);
        m.set(k.valeur, v.valeur); p = v.fin;
      }
      return { valeur: m, fin: p };
    }
    case 7: { info = tete & 31; return { valeur: info === 21 ? true : info === 20 ? false : null, fin: p }; }
    default: throw new Error("CBOR non pris en charge");
  }
}

// MARK: Vérifications communes

async function sha256(b: Uint8Array<ArrayBuffer>): Promise<Uint8Array<ArrayBuffer>> {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", b));
}

function egaux(a: Uint8Array, b: Uint8Array) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a[i] ^ b[i];
  return d === 0;
}

function lireClient(clientData: Uint8Array, type: string, defi: string, origine: string) {
  const c = JSON.parse(new TextDecoder().decode(clientData));
  if (c.type !== type) throw new Error("type");
  if (c.challenge !== defi) throw new Error("défi");
  if (c.origin !== origine) throw new Error("origine");
}

/** Début des données de l'authentificateur : site, présence et vérification (Face ID), compteur. */
async function lireAuth(auth: Uint8Array<ArrayBuffer>, rpId: string) {
  if (auth.length < 37) throw new Error("données trop courtes");
  if (!egaux(auth.slice(0, 32), await sha256(enc.encode(rpId)))) throw new Error("site");
  const drapeaux = auth[32];
  if (!(drapeaux & 0x01) || !(drapeaux & 0x04)) throw new Error("Face ID non vérifié");
  const compteur = ((auth[33] << 24) >>> 0) + (auth[34] << 16) + (auth[35] << 8) + auth[36];
  return { drapeaux, compteur };
}

// MARK: Enregistrement d'une clé

export async function verifierEnregistrement(
  r: { attestationObject: string; clientDataJSON: string },
  defi: string, origine: string, rpId: string, maintenant = Date.now(),
): Promise<CleFaceId> {
  lireClient(deB64u(r.clientDataJSON), "webauthn.create", defi, origine);
  const att = lireCbor(deB64u(r.attestationObject)).valeur as Map<string, unknown>;
  const auth = new Uint8Array(att.get("authData") as Uint8Array) as Uint8Array<ArrayBuffer>;
  const { drapeaux, compteur } = await lireAuth(auth, rpId);
  if (!(drapeaux & 0x40)) throw new Error("clé absente");
  const longueur = (auth[53] << 8) | auth[54];
  const id = auth.slice(55, 55 + longueur);
  const cle = lireCbor(auth, 55 + longueur).valeur as Map<number, unknown>;
  if (cle.get(1) !== 2 || cle.get(3) !== -7 || cle.get(-1) !== 1) throw new Error("type de clé non pris en charge");
  return {
    id: b64u(id), x: b64u(cle.get(-2) as Uint8Array), y: b64u(cle.get(-3) as Uint8Array),
    compteur, cree: new Date(maintenant).toISOString(),
  };
}

// MARK: Connexion avec une clé

/** Signature ECDSA au format DER → format brut (r||s) attendu par WebCrypto. */
export function derVersBrut(der: Uint8Array): Uint8Array<ArrayBuffer> {
  if (der[0] !== 0x30) throw new Error("signature");
  let p = 2;
  const lire = () => {
    if (der[p++] !== 0x02) throw new Error("signature");
    const n = der[p++];
    let v = der.slice(p, p + n);
    p += n;
    while (v.length > 32 && v[0] === 0) v = v.slice(1);
    const out = new Uint8Array(32);
    out.set(v, 32 - v.length);
    return out;
  };
  const r = lire(), s = lire();
  const brut = new Uint8Array(64);
  brut.set(r); brut.set(s, 32);
  return brut;
}

/** Rend le nouveau compteur si la signature est bonne, sinon lève une erreur. */
export async function verifierAssertion(
  r: { id: string; clientDataJSON: string; authenticatorData: string; signature: string },
  cle: CleFaceId, defi: string, origine: string, rpId: string,
): Promise<number> {
  const client = deB64u(r.clientDataJSON);
  lireClient(client, "webauthn.get", defi, origine);
  const auth = deB64u(r.authenticatorData);
  const { compteur } = await lireAuth(auth, rpId);
  // Les clés d'accès synchronisées d'Apple gardent le compteur à 0 : on ne refuse qu'un compteur qui recule.
  if (compteur !== 0 && compteur <= cle.compteur) throw new Error("compteur");
  const publique = await crypto.subtle.importKey("jwk", { kty: "EC", crv: "P-256", x: cle.x, y: cle.y, ext: true },
    { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
  const signe = new Uint8Array(auth.length + 32);
  signe.set(auth); signe.set(await sha256(client), auth.length);
  const ok = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, publique, derVersBrut(deB64u(r.signature)), signe);
  if (!ok) throw new Error("signature");
  return compteur;
}
