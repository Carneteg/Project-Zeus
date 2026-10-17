// Utskickets rena logik (079): fyll i mejlet, gör HTML och länkarna. Inget nätverk.

export type Mejl = {
  mejl_id: string;
  steg: number;
  amne: string;
  text: string;
  mottagare_id: string;
  epost: string;
  foretag: string;
  namn: string | null;
  webbplats: string | null;
  kampanj_id: string;
  provider_kampanj: string | null;
  projekt: string;
  sig: string;
  foregaende_provider_id: string | null;
  foregaende_konto: string | null;
};

export function lank(supabaseUrl: string, m: Pick<Mejl, "mottagare_id" | "sig">, integritet = false): string {
  const u = new URL(`${supabaseUrl.replace(/\/+$/, "")}/functions/v1/avregistrera`);
  u.searchParams.set("m", m.mottagare_id);
  u.searchParams.set("s", m.sig);
  if (integritet) u.searchParams.set("visa", "integritet");
  return u.toString();
}

/** Platshållarna ersätts; avregistreringslänken krävs (databasen har redan
 *  prövat att den finns). Integritetslänken läggs alltid sist. */
export function fyll(m: Mejl, supabaseUrl: string): { amne: string; text: string } | { fel: string } {
  if (!m.text.includes("{{avregistrera}}")) return { fel: "mejlet saknar {{avregistrera}}" };
  const ersatt = (s: string) =>
    s.replaceAll("{{foretag}}", m.foretag)
      .replaceAll("{{namn}}", m.namn ?? m.foretag)
      .replaceAll("{{avregistrera}}", lank(supabaseUrl, m));
  const text = `${ersatt(m.text).trimEnd()}\n\nSå hanterar vi uppgifterna: ${lank(supabaseUrl, m, true)}`;
  const amne = ersatt(m.amne);
  const kvar = /\{\{[^}]*\}\}/.exec(text + amne);
  if (kvar) return { fel: `okänd platshållare ${kvar[0]}` };
  return { amne, text };
}

const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

/** Ren text till HTML: allt escapas, länkar blir klickbara, radbrytningar <br/>. */
export function html(text: string): string {
  return esc(text).replace(/https:\/\/[^\s<]+/g, (u) => `<a href="${u}">${u}</a>`).replace(/\n/g, "<br/>");
}

/** Leverantörens svar: id ur JSON, annars null. */
export function idUr(svar: unknown): string | null {
  const id = (svar as { id?: unknown } | null)?.id;
  return typeof id === "string" && id.length > 0 && id.length <= 200 ? id : null;
}
