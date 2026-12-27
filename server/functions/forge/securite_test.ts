import { assert, assertEquals } from "jsr:@std/assert@1";
import { base32, codeTotp, deBase32, hacherMotDePasse, lireSession, signerSession, verifierMotDePasse } from "./securite.ts";

Deno.test("TOTP : vecteurs de la RFC 6238 (SHA-1)", async () => {
  const secret = base32(new TextEncoder().encode("12345678901234567890"));
  assertEquals(await codeTotp(secret, 59_000), "287082");
  assertEquals(await codeTotp(secret, 1_111_111_109_000), "081804");
  assertEquals(new TextDecoder().decode(deBase32(secret)), "12345678901234567890");
});

Deno.test("mot de passe haché puis vérifié", async () => {
  const h = await hacherMotDePasse("un bon mot de passe", 1000);
  assert(await verifierMotDePasse("un bon mot de passe", h));
  assert(!(await verifierMotDePasse("un autre", h)));
  assert(!h.includes("un bon"));
});

Deno.test("session signée : falsifiée ou expirée = refusée", async () => {
  const j = await signerSession({ sub: "c1", exp: 2000 }, "cle");
  assertEquals((await lireSession(j, "cle", 1000))?.sub, "c1");
  assertEquals(await lireSession(j, "cle", 3000), null);
  assertEquals(await lireSession(j, "autre", 1000), null);
  const [corps, sig] = j.split(".");
  assertEquals(await lireSession(`${corps.slice(0, -2)}xx.${sig}`, "cle", 1000), null);
});
