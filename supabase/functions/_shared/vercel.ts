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

/** 101: ett projekt som redan finns med vårt namn (en omstart efter att Vercel
 *  skapat det men innan databasen fick veta) tas bara över om det är samma
 *  mapp i samma repo; annars null. */
export function egetProjekt(p: unknown, slug: string, repo: string): string | null {
  const x = (p ?? {}) as { id?: unknown; name?: unknown; rootDirectory?: unknown;
                           link?: { type?: unknown; org?: unknown; repo?: unknown } };
  const lankat = typeof x.link?.org === "string" && typeof x.link?.repo === "string"
    ? `${x.link.org}/${x.link.repo}`.toLowerCase() : null;
  return typeof x.id === "string" && x.name === projektnamn(slug) && x.rootDirectory === slug &&
      x.link?.type === "github" && lankat === repo.toLowerCase()
    ? x.id
    : null;
}

export const domanBody = (slug: string, doman: string) => ({ name: `${slug}.${doman}` });

/** Adressen: underdomänen när den finns, annars Vercels egen. */
export function adress(slug: string, doman: string | null, domanTillagd: boolean): string {
  return doman && domanTillagd ? `https://${slug}.${doman}` : `https://${projektnamn(slug)}.vercel.app`;
}
