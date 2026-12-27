// Accès à l'espace « forge » de la base Postgres (connexion directe, l'espace n'est pas exposé à l'API publique).
import postgres from "npm:postgres@3.4.5";
import type { Admin, Base, Compte, Jeton, ReglagesIa } from "./traiter.ts";

export function base(url: string): Base {
  const sql = postgres(url, { max: 2, prepare: false, idle_timeout: 20 });
  let cle: string | null = null;
  return {
    async cleSession() {
      if (!cle) cle = (await sql`select value from forge.server_secrets where name = 'session'`)[0].value as string;
      return cle;
    },
    async creerCompte(email, hash) {
      const r = await sql`insert into forge.accounts (email, password_hash) values (${email}, ${hash})
        on conflict ((lower(email))) do nothing returning *`;
      return (r[0] as unknown as Compte) ?? null;
    },
    async compteParEmail(email) {
      return ((await sql`select * from forge.accounts where lower(email) = ${email}`)[0] as unknown as Compte) ?? null;
    },
    async compteParId(id) {
      return ((await sql`select * from forge.accounts where id = ${id}`)[0] as unknown as Compte) ?? null;
    },
    async majCompte(id, champs) {
      if (Object.keys(champs).length) await sql`update forge.accounts set ${sql(champs as Record<string, unknown>)} where id = ${id}`;
    },
    async supprimerCompte(id) {
      await sql`delete from forge.accounts where id = ${id}`;
    },
    async comptes() {
      return (await sql`select * from forge.accounts order by created_at desc limit 500`) as unknown as Compte[];
    },
    async creerJeton(type: Jeton, compte, pourAdmin, empreinte, expire) {
      await sql`insert into forge.one_time_tokens (account_id, for_admin, kind, token_hash, expires_at)
        values (${compte}, ${pourAdmin}, ${type}, ${empreinte}, ${expire})`;
    },
    async prendreJeton(type, empreinte) {
      const r = await sql`update forge.one_time_tokens set used_at = now()
        where kind = ${type} and token_hash = ${empreinte} and used_at is null and expires_at > now()
        returning account_id, for_admin`;
      if (!r[0]) return null;
      return r[0].for_admin ? "admin" : (r[0].account_id as string);
    },
    async admin() {
      return (await sql`select * from forge.admin where id`)[0] as unknown as Admin;
    },
    async majAdmin(champs) {
      const c: Record<string, unknown> = { ...champs };
      if (c.passkeys) c.passkeys = sql.json(c.passkeys as never);
      if (Object.keys(c).length) await sql`update forge.admin set ${sql(c)} where id`;
    },
    async noterConnexion(l) {
      await sql`insert into forge.admin_logins ${sql(l)}`;
    },
    async appareilConnu(appareil) {
      return (await sql`select 1 from forge.admin_logins where device = ${appareil} and success limit 1`).length > 0;
    },
    async reglagesIa() {
      const r = (await sql`select * from forge.ai_settings where id`)[0];
      return { ...r, monthly_budget_eur: Number(r.monthly_budget_eur) } as unknown as ReglagesIa;
    },
    async majReglagesIa(champs) {
      if (Object.keys(champs).length) await sql`update forge.ai_settings set ${sql({ ...champs, updated_at: new Date() } as Record<string, unknown>)} where id`;
    },
    async depenseMois() {
      return Number((await sql`select coalesce(sum(cost_eur), 0) as s from forge.ai_requests where at >= date_trunc('month', now())`)[0].s);
    },
    async demandesDuJour(compte) {
      return Number((await sql`select count(*) as n from forge.ai_requests where account_id = ${compte} and at >= now() - interval '1 day'`)[0].n);
    },
    async demandesDuMois(compte) {
      return Number((await sql`select count(*) as n from forge.ai_requests where account_id = ${compte} and at >= date_trunc('month', now())`)[0].n);
    },
    async noterDemandeIa(l) {
      await sql`insert into forge.ai_requests ${sql(l)}`;
    },
    async contenus() {
      return (await sql`select key, value, verified_on, updated_at from forge.content order by key`) as never;
    },
    async majContenu(c, valeur, verifieLe) {
      await sql`insert into forge.content (key, value, verified_on, updated_at) values (${c}, ${sql.json(valeur as never)}, ${verifieLe}, now())
        on conflict (key) do update set value = excluded.value, verified_on = excluded.verified_on, updated_at = now()`;
    },
    async compter(mode, resultat) {
      await sql`insert into forge.fit_counters (day, mode, outcome, count) values (current_date, ${mode}, ${resultat}, 1)
        on conflict (day, mode, outcome) do update set count = forge.fit_counters.count + 1`;
    },
    async lireCle(nom) {
      return ((await sql`select forge.cle_lire(${nom}) as v`)[0]?.v as string | null) ?? null;
    },
    async definirCle(nom, valeur) {
      await sql`select forge.cle_definir(${nom}, ${valeur})`;
    },
    async cles() {
      return (await sql`select nom, fin, modifiee_le from forge.cles order by nom`) as never;
    },
    async tableau() {
      const [ajust] = await sql`select coalesce(sum(count) filter (where outcome = 'perfect'), 0) as pile, coalesce(sum(count), 0) as total
        from forge.fit_counters where day >= current_date - 30`;
      const [comptes] = await sql`select count(*) as total, count(*) filter (where email_verified_at is not null) as valides,
        count(*) filter (where plan <> 'gratuit') as abonnes from forge.accounts`;
      const reglages = await this.reglagesIa();
      const jours = await sql`select date_trunc('day', at)::date as jour, count(*) as demandes, sum(cost_eur) as cout
        from forge.ai_requests where at >= now() - interval '30 days' group by 1 order by 1`;
      const connexions = await sql`select at, ip, method, success, new_device from forge.admin_logins order by at desc limit 20`;
      return {
        tauxPile: Number(ajust.total) ? Number(ajust.pile) / Number(ajust.total) : null,
        essaisAjustement: Number(ajust.total),
        comptes: Number(comptes.total), valides: Number(comptes.valides), abonnes: Number(comptes.abonnes),
        depenseMois: await this.depenseMois(), reglagesIa: reglages,
        iaParJour: jours.map((j) => ({ jour: j.jour, demandes: Number(j.demandes), cout: Number(j.cout) })),
        connexions,
      };
    },
  };
}
