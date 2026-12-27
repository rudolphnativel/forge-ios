// E-mails de Forge, envoyés par MailHub (l'app d'envoi d'e-mails de New Vision of Apps).
// API : POST {MAILHUB_URL}/api/send-mail, en-tête x-api-key ; réussite si la réponse dit sent = 1.

export interface Courriel {
  sujet: string;
  html: string;
  texte: string;
}

const echapper = (t: string) => t.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);
const POLICE = "font-family:-apple-system,'Segoe UI',Roboto,Helvetica,Arial,sans-serif";

/** Logo servi par la console (aucun suivi de lecture : même image pour tous). */
const LOGO = "https://forge.newvisionofapps.fr/icones/logo-mail.png";

/** Même contenu en texte et en HTML ; une seule image (le logo), aucun suivi de lecture. */
export function composer(o: { sujet: string; titre: string; intro: string; bouton?: { texte: string; lien: string }; code?: string; notes: string[] }): Courriel {
  const texte = [
    "Bonjour,",
    o.intro,
    ...(o.bouton ? [`${o.bouton.texte} : ${o.bouton.lien}`] : []),
    ...(o.code ? [o.code] : []),
    ...o.notes,
    "Forge, une application de New Vision of Apps",
  ].join("\n\n");
  const html = `<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light"><title>${echapper(o.sujet)}</title></head>
<body style="margin:0;padding:0;background:#f6f3ee">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#f6f3ee"><tr><td align="center" style="padding:24px 12px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px">
<tr><td style="background:#e8772e;border-radius:20px 20px 0 0;padding:16px 28px;${POLICE};font-size:20px;font-weight:700;color:#ffffff"><img src="${LOGO}" width="40" height="40" alt="" style="vertical-align:middle;border:2px solid #ffffff;border-radius:12px;margin-right:12px">Forge</td></tr>
<tr><td style="background:#ffffff;border:1px solid #e6ddd0;border-top:0;border-radius:0 0 20px 20px;padding:32px 28px;${POLICE}">
<h1 style="margin:0 0 16px;font-size:24px;line-height:30px;color:#2a2622">${echapper(o.titre)}</h1>
<p style="margin:0 0 24px;font-size:17px;line-height:26px;color:#2a2622">Bonjour,<br>${echapper(o.intro)}</p>
${o.bouton ? `<p style="margin:0 0 28px"><a href="${echapper(o.bouton.lien)}" style="display:inline-block;background:#e8772e;color:#ffffff;text-decoration:none;font-weight:700;font-size:17px;padding:16px 24px;border-radius:14px">${echapper(o.bouton.texte)}</a></p>` : ""}
${o.code ? `<p style="margin:0 0 28px;padding:18px 8px;background:#fdf0e6;border:2px solid #e8772e;border-radius:14px;font:700 26px/32px Menlo,Consolas,monospace;letter-spacing:4px;text-align:center;color:#2a2622">${echapper(o.code)}</p>` : ""}
${o.notes.map((n) => `<p style="margin:0 0 8px;font-size:15px;line-height:23px;color:#6b635a">${echapper(n)}</p>`).join("")}
</td></tr>
<tr><td align="center" style="padding:20px 12px 0;${POLICE};font-size:13px;color:#6b635a">Forge, une application de New Vision of Apps</td></tr>
</table></td></tr></table></body></html>`;
  return { sujet: o.sujet, html, texte };
}

export const validation = (lien: string) =>
  composer({
    sujet: "Valide ton adresse pour Forge",
    titre: "Encore un geste",
    intro: "Touche le bouton pour valider ton adresse. Ensuite, tu pourras demander l'aide de l'IA en ligne dans Forge.",
    bouton: { texte: "Valider mon adresse", lien },
    notes: ["Le lien sert une fois et expire dans 24 heures.", "Tu n'as pas créé de compte Forge ? Ignore ce message."],
  });

export const motDePasse = (code: string) =>
  composer({
    sujet: "Ton code Forge pour changer de mot de passe",
    titre: "Choisis un nouveau mot de passe",
    intro: "Voici ton code. Tape-le dans Forge, dans « Mot de passe perdu ».",
    code,
    notes: ["Il sert une seule fois et expire dans une heure.", "Tu n'as rien demandé ? Ignore ce message : ton mot de passe ne change pas."],
  });

export const compteSupprime = () =>
  composer({
    sujet: "Ton compte Forge est supprimé",
    titre: "C'est fait",
    intro: "Ton compte et ses données sont effacés de notre serveur. Tes projets restent sur ton iPhone.",
    notes: ["Tu peux recréer un compte quand tu veux."],
  });

export const activationConsole = (lien: string, provisoire: string) =>
  composer({
    sujet: "Active ta console Forge",
    titre: "Ta console t'attend",
    intro: "Voici ton mot de passe provisoire. Touche le bouton, tape-le, puis choisis ton vrai mot de passe, le code à 6 chiffres et Face ID.",
    code: provisoire,
    bouton: { texte: "Activer la console", lien },
    notes: ["Le lien et le mot de passe provisoire servent une fois et expirent dans 24 heures.", "Tu n'as rien demandé ? Ignore ce message, rien ne change."],
  });

export const reinitialisationConsole = (lien: string) =>
  composer({
    sujet: "Changer le mot de passe de ta console Forge",
    titre: "Nouveau mot de passe",
    intro: "Touche le bouton, puis tape un code de ton app d'authentification (ou un code de secours) pour choisir un nouveau mot de passe.",
    bouton: { texte: "Changer le mot de passe", lien },
    notes: ["Le lien sert une fois et expire dans une heure.", "Tu n'as rien demandé ? Ignore ce message : rien ne change."],
  });

export const alerteConnexion = (quand: string, appareil: string) =>
  composer({
    sujet: "Nouvelle connexion à ta console Forge",
    titre: "Connexion depuis un nouvel appareil",
    intro: `Quelqu'un vient d'entrer dans ta console Forge le ${quand}, depuis : ${appareil.slice(0, 120)}.`,
    notes: ["C'est toi ? Rien à faire.", "Ce n'est pas toi ? Change ton mot de passe tout de suite depuis la console, avec « Mot de passe perdu »."],
  });

export const alerteBudget = (mois: string, depense: string, budget: string) =>
  composer({
    sujet: "Forge : budget de l'IA en ligne atteint",
    titre: "L'IA en ligne est coupée",
    intro: `La dépense de ${mois} atteint ${depense} pour un budget de ${budget}. Les demandes d'IA en ligne sont refusées jusqu'au mois prochain.`,
    notes: ["Pour la rouvrir, augmente le budget dans la console."],
  });

export const alerteAdresse = (nouvelle: string) =>
  composer({
    sujet: "L'adresse de ta console Forge a changé",
    titre: "Nouvelle adresse",
    intro: `Les e-mails de la console Forge partent désormais vers ${nouvelle}.`,
    notes: ["C'est toi ? Rien à faire.", "Ce n'est pas toi ? Reconnecte-toi tout de suite à la console et remets ton adresse."],
  });

export async function envoyer(base: string, cle: string, a: string, c: Courriel, appeler: typeof fetch = fetch): Promise<string | null> {
  let rep: Response;
  try {
    rep = await appeler(`${base}/api/send-mail`, {
      method: "POST",
      headers: { "x-api-key": cle, "content-type": "application/json" },
      body: JSON.stringify({ to: a, subject: c.sujet, html: c.html, text: c.texte, from_name: "Forge" }),
      signal: AbortSignal.timeout(20_000),
    });
  } catch {
    return "MailHub ne répond pas";
  }
  const corps = await rep.json().catch(() => null);
  if (rep.status === 401 || rep.status === 403) return "MailHub refuse la clé";
  if (rep.ok && corps?.sent === 1) return null;
  return `Refus de MailHub (${rep.status})`;
}
