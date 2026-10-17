// Vercel REST API (kontrollerat 2026-10-17): bara ren logik, inget nätverk.
// Ett projekt per mapp i zeus-produkter (081). Nyckeln (slaget vercel)
// skickas bara som Bearer-huvud.

export const VERCEL_BAS = "https://api.vercel.com";

export function vercelUrl(path: string, team: string | null): string {
  const u = new URL(VERCEL_BAS + path);
  if (team) u.searchParams.set("teamId", team);
  return u.toString();
}

export function projektnamn(slug: string): string {
  return `zeus-${slug}`.slice(0, 100);
}

/** Vercel-projektet för mappen: statisk sajt, bygger bara när mappen ändrats. */
export function projektBody(slug: string, repo: string) {
  return {
    name: projektnamn(slug),
    framework: null,
    gitRepository: { type: "github", repo },
    rootDirectory: slug,
    commandForIgnoringBuildStep: "git diff --quiet HEAD^ HEAD .",
  };
}

export const domanBody = (slug: string, doman: string) => ({ name: `${slug}.${doman}` });

/** Adressen: underdomänen när den finns, annars Vercels egen. */
export function adress(slug: string, doman: string | null, domanTillagd: boolean): string {
  return doman && domanTillagd ? `https://${slug}.${doman}` : `https://${projektnamn(slug)}.vercel.app`;
}
