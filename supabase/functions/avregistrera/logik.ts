// Avregistreringens rena logik (079): pröva länken och skriv sidorna.
// Supabase visar text/html som ren text på standarddomänen, så sidorna är
// ren text (UTF-8).

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export function lasLank(url: URL): { m: string; s: string; integritet: boolean } | null {
  const m = url.searchParams.get("m") ?? "";
  const s = url.searchParams.get("s") ?? "";
  if (!UUID.test(m) || !/^[0-9a-f]{64}$/.test(s)) return null;
  return { m, s, integritet: url.searchParams.get("visa") === "integritet" };
}

export const OGILTIG = "Länken gäller inte. Svara på mejlet med ordet STOPP, så tar vi bort adressen.";

export function avregistrerad(avsandare: string | null): string {
  return `Klart. Adressen är avregistrerad och får inga fler mejl${avsandare ? ` från ${avsandare}` : ""}.\n\n` +
    "Avregistreringen gäller direkt och sparas på en spärrlista som aldrig töms.";
}

export type Integritet = {
  foretag: string; epost: string; kalla: string; laglig_grund: string;
  avsandare: { namn?: string; foretag?: string; adress?: string } | null;
};

export function integritet(i: Integritet, avregistreraUrl: string): string {
  const a = i.avsandare ?? {};
  const kalla = i.kalla === "scb+webbplats"
    ? "SCB:s företagsregister (organisationsnummer och bransch) och den allmänna adress som står på företagets webbplats"
    : i.kalla;
  return [
    "Så hanterar vi uppgifterna",
    "",
    `Avsändare: ${[a.namn, a.foretag, a.adress].filter(Boolean).join(", ") || "–"}`,
    `Mottagare: ${i.foretag} (${i.epost})`,
    `Varifrån uppgifterna kommer: ${kalla}`,
    `Laglig grund: ${i.laglig_grund}`,
    "Vad vi sparar: företagets namn, organisationsnummer och adressen ovan, samt vilka mejl som skickats och om de besvarats.",
    "Hur länge: uppgifter om mottagare som inte svarar avidentifieras efter 6 månader. Spärrlistan sparas som en kod (hash) för att du aldrig ska få fler mejl.",
    "Mejlen skickas bara till juridiska personer och allmänna jobbadresser, aldrig till privatpersoner eller enskilda firmor.",
    "",
    `Avregistrera: ${avregistreraUrl}`,
    "Frågor eller begäran om utdrag eller radering: svara på mejlet.",
  ].join("\n");
}
