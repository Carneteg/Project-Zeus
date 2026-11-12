// Provbänkens anrop (steg 1 av 3): varje uppgift går genom den riktiga Växeln, en modell i taget.
//
// Det här steget har exekverarens nyckel och kör därför ALDRIG modellens kod: svaren sparas som text
// och rättas i ett eget jobb utan nycklar (ratta.py). Matrisen körs av paperclips provkärna (kernel.ts).
//
// Regler:
//   * Kandidaterna och vilka leverantörer Växeln har kod för kommer från databasen, inte härifrån.
//   * Före varje anrop sätts testarbetsytans modellås (zeus_provbank_las). Svarar Växeln med en annan
//     modell än den låsta räknas anropet som fel, aldrig som den modellens svar.
//   * Inga omförsök. Ett osäkert anrop (tidsgräns, nätfel, 5xx, svar utan kostnad) kan ha kostat pengar: då
//     prövas den leverantören inte mer i körningen, och dess resterande par bokförs som ej prövade. Andra
//     leverantörer prövas vidare. Ger tre leverantörer osäkra anrop är felet troligen gemensamt (Växeln eller
//     nätet), och då stoppas hela körningen. Ett osäkert anrops reservation räknas mot databasens budget.
//   * Taket räknas på Växelns egen kostnad per anrop. Det hårda taket är testarbetsytans budget i databasen.
import { runPaperclipEvalMatrix } from "./kernel.ts";

export const ORIGIN = "https://zxxxmxrhvhxpvgqebqhb.supabase.co";
export const WORKSPACE = "provbank";
export const KLASSER = ["koda-liten", "koda-stor"] as const;
export const MAX_TOKENS: Record<string, number> = { "koda-liten": 2000, "koda-stor": 4000 };
export const MAX_SVAR_TECKEN = 200_000;
const ANROP_TIMEOUT_MS = 180_000;
/** Så många leverantörer med osäkra anrop stoppar hela körningen (felet är då troligen gemensamt). */
export const MAX_OSAKRA_LEVERANTORER = 3;
const NAMN = /^[A-Za-z0-9][A-Za-z0-9._:\/-]{0,119}$/;

export type Uppgift = { id: string; klass: string; prompt: string };
export type Kandidat = { provider: string; model: string };
export type Rad = { uppgift: string; klass: string; provider: string; model: string; status: "svar" | "fel";
  text: string | null; kostnad_sek: number; anrop_id: string | null; fel: string | null;
  /** Ett anrop skickades till Växeln, också om svaret aldrig kom (tidsgräns). Skiljer ett försök från "ej prövad". */
  provad: boolean };
export type Svarsfil = { schema: "zeus-provbank-svar-v1"; korning: string; tak_sek: number; forbrukat_sek: number;
  stoppad: string | null; rader: Rad[] };
type Hamta = (url: string, init: RequestInit) => Promise<Response>;

export class Stoppad extends Error {}

function rubrik(key: string): Record<string, string> {
  return { "Authorization": `Bearer ${key}`, "apikey": key, "Content-Type": "application/json" };
}

async function rpc(hamta: Hamta, key: string, namn: string, args: unknown): Promise<unknown> {
  const res = await hamta(`${ORIGIN}/rest/v1/rpc/${namn}`, { method: "POST", headers: rubrik(key),
    body: JSON.stringify(args), redirect: "error", signal: AbortSignal.timeout(30_000) });
  if (res.status !== 200) throw new Error(`${namn} svarade ${res.status}`);
  return await res.json();
}

/** Klassens kandidater ur databasen, delade i dem Växeln har kod för och dem den saknar kod för. */
export async function kandidater(hamta: Hamta, key: string, klass: string): Promise<{ korbara: Kandidat[]; utanKod: Kandidat[] }> {
  const rader = await rpc(hamta, key, "zeus_provbank_kandidater", { p_klass: klass });
  const kod = await rpc(hamta, key, "zeus_vaxel_implementerade", {});
  if (!Array.isArray(rader) || !Array.isArray(kod) || !kod.every((x) => typeof x === "string")) {
    throw new Error("kandidaterna har oväntad form");
  }
  const alla: Kandidat[] = rader.map((r) => {
    const k = r as Kandidat;
    if (!k || typeof k.provider !== "string" || typeof k.model !== "string" || !NAMN.test(k.provider) || !NAMN.test(k.model)) {
      throw new Error("en kandidat har oväntad form");
    }
    return { provider: k.provider, model: k.model };
  });
  return { korbara: alla.filter((k) => kod.includes(k.provider)), utanKod: alla.filter((k) => !kod.includes(k.provider)) };
}

const kid = (k: Kandidat) => `${k.provider}/${k.model}`;

function textUr(content: unknown): string {
  if (!Array.isArray(content)) return "";
  return content.filter((b) => b && typeof b === "object" && b.type === "text" && typeof b.text === "string")
    .map((b) => b.text as string).join("\n").slice(0, MAX_SVAR_TECKEN);
}

/** Kör alla uppgifter mot alla kandidater inom taket. `max` begränsar antalet anrop (rökprovet kör ett). */
export async function kor(opts: { key: string; korning: string; takSek: number; uppgifter: Uppgift[]; hamta?: Hamta;
  max?: number }): Promise<Svarsfil> {
  const hamta: Hamta = opts.hamta ?? ((url, init) => fetch(url, init));
  if (!/^[0-9]{1,19}-[0-9]{1,4}$/.test(opts.korning)) throw new Error("ogiltig körning");
  if (!(opts.takSek > 0 && opts.takSek <= 50)) throw new Error("taket ska vara över 0 och högst 50 kr");
  const ut: Svarsfil = { schema: "zeus-provbank-svar-v1", korning: opts.korning, tak_sek: opts.takSek, forbrukat_sek: 0,
    stoppad: null, rader: [] };
  let anrop = 0;
  // Leverantörer som gav ett osäkert anrop, med orsaken. De prövas inte mer i körningen.
  const osakra = new Map<string, string>();
  const osaker = (k: Kandidat, orsak: string) => {
    if (!osakra.has(k.provider)) osakra.set(k.provider, `${k.provider} gav ett osäkert anrop (${orsak})`);
    if (osakra.size >= MAX_OSAKRA_LEVERANTORER) {
      ut.stoppad ??= `${osakra.size} leverantörer gav osäkra anrop (${[...osakra.keys()].join(", ")})`;
    }
  };
  const fel = (u: Uppgift, k: Kandidat, orsak: string, anropId: string | null = null, provad = false): Rad => ({
    uppgift: u.id, klass: u.klass, provider: k.provider, model: k.model, status: "fel", text: null, kostnad_sek: 0,
    anrop_id: anropId, fel: orsak.slice(0, 200), provad });

  // Varje rad sparas i svarsfilen så fort den finns. Ett fel mitt i körningen (låset, kandidatlistan, en
  // förkontroll) stoppar körningen men tar aldrig bort rader som redan är gjorda och betalda.
  const har = (u: Uppgift, k: Kandidat) => ut.rader.some((x) => x.uppgift === u.id && x.provider === k.provider && x.model === k.model);
  const spara = (rad: Rad): Rad => { if (!ut.rader.some((x) => x.uppgift === rad.uppgift && x.provider === rad.provider
    && x.model === rad.model)) ut.rader.push(rad); return rad; };
  try {
    for (const klass of KLASSER) {
      const uppgifter = opts.uppgifter.filter((u) => u.klass === klass);
      if (!uppgifter.length) continue;
      let korbara: Kandidat[] = [];
      try {
        const kand = await kandidater(hamta, opts.key, klass);
        korbara = kand.korbara;
        for (const u of uppgifter) for (const k of kand.utanKod) spara(fel(u, k, "Växeln har ingen kod för leverantören"));
      } catch (e) {
        ut.stoppad ??= `kandidaterna för ${klass} kunde inte läsas (${e instanceof Error ? e.message : "okänt fel"})`;
        continue;
      }
      if (!korbara.length) continue;
      try {
      await runPaperclipEvalMatrix<Uppgift, Kandidat, Rad, null>({
        scenarios: uppgifter.map((u) => ({ id: u.id, input: u })),
        candidates: korbara.map((k) => ({ id: kid(k), config: k,
          // Fail-closed: kandidaten ska fortfarande stå i databasens lista när matrisen startar.
          preflight: async () => {
            const nu = await kandidater(hamta, opts.key, klass);
            if (!nu.korbara.some((x) => kid(x) === kid(k))) throw new Error(`${kid(k)} är inte längre en körbar kandidat`);
          } })),
        execute: async ({ scenario, candidate }) => spara(await (async (): Promise<Rad> => {
          const u = scenario.input, k = candidate.config;
          if (ut.stoppad) return fel(u, k, "ej prövad: " + ut.stoppad);
          const levStopp = osakra.get(k.provider);
          if (levStopp) return fel(u, k, "ej prövad: " + levStopp);
          if (ut.forbrukat_sek >= opts.takSek) return fel(u, k, "ej prövad: taket nåddes");
          if (opts.max !== undefined && anrop >= opts.max) return fel(u, k, "ej prövad: körningen var begränsad");
          try {
            await rpc(hamta, opts.key, "zeus_provbank_las", { p_klass: klass, p_provider: k.provider, p_model: k.model });
          } catch (e) {
            // Inget anrop har gjorts: låset sattes inte, så ingenting kan ha gått till en annan modell.
            ut.stoppad ??= `låset kunde inte sättas (${e instanceof Error ? e.message : "okänt fel"})`;
            return fel(u, k, "ej prövad: " + ut.stoppad);
          }
          anrop++;
          let res: Response;
          try {
            res = await hamta(`${ORIGIN}/functions/v1/vaxel`, { method: "POST", headers: rubrik(opts.key), redirect: "error",
              signal: AbortSignal.timeout(ANROP_TIMEOUT_MS), body: JSON.stringify({ contract_version: 2, workspace: WORKSPACE,
                klass, trace_id: `provbank:${opts.korning}:${u.id}`, prompt_version: "provbank-v1", exekverare: "provbank",
                idempotency_key: `provbank:${opts.korning}:${u.id}:${kid(k)}`,
                request: { max_tokens: MAX_TOKENS[klass], messages: [{ role: "user", content: u.prompt }] } }) });
          } catch {
            osaker(k, "tidsgräns eller nätfel");
            return fel(u, k, "osäkert anrop: inget svar inom tidsgränsen", null, true);
          }
          let body: Record<string, unknown> | null = null;
          try { body = await res.json(); } catch { body = null; }
          const anropId = body && typeof body.anrop_id === "string" ? body.anrop_id : null;
          if (res.status !== 200 || !body) {
            if (res.status >= 500 || !body) osaker(k, `HTTP ${res.status}`);
            return fel(u, k, `Växeln svarade ${res.status}: ${body && typeof body.fel === "string" ? body.fel : "okänt fel"}`, anropId, true);
          }
          const kostnad = typeof body.kostnad_sek === "number" && Number.isFinite(body.kostnad_sek) && body.kostnad_sek >= 0
            ? body.kostnad_sek : null;
          if (kostnad === null) { osaker(k, "svaret saknade kostnad"); return fel(u, k, "svaret saknade kostnad", anropId, true); }
          ut.forbrukat_sek = Math.round((ut.forbrukat_sek + kostnad) * 10000) / 10000;
          if (body.provider !== k.provider || body.model !== k.model) {
            return { ...fel(u, k, `Växeln svarade med ${String(body.provider)}/${String(body.model)}, inte den låsta modellen`, anropId, true),
              kostnad_sek: kostnad };
          }
          return { uppgift: u.id, klass, provider: k.provider, model: k.model, status: "svar", text: textUr(body.content),
            kostnad_sek: kostnad, anrop_id: anropId, fel: null, provad: true };
        })()),
        score: () => null,
      });
      } catch (e) {
        ut.stoppad ??= `körningen av ${klass} avbröts (${e instanceof Error ? e.message : "okänt fel"})`;
      }
      // Varje uppgift och kandidat får en rad, också de som aldrig hann prövas.
      for (const u of uppgifter) for (const k of korbara) if (!har(u, k)) spara(fel(u, k, "ej prövad: " + (ut.stoppad ?? "körningen avbröts")));
    }
  } finally {
    // Låset går ut av sig självt efter fem minuter; släpp det ändå, och låt ett fel här inte dölja körningens utfall.
    try { await rpc(hamta, opts.key, "zeus_provbank_las_slapp", {}); } catch { /* utgår av sig självt */ }
  }
  return ut;
}

async function lasUppgifter(katalog: string): Promise<Uppgift[]> {
  const ut: Uppgift[] = [];
  for await (const f of Deno.readDir(katalog)) {
    if (!f.isFile || !f.name.endsWith(".json")) continue;
    const u = JSON.parse(await Deno.readTextFile(`${katalog}/${f.name}`));
    // Bara id, klass och prompt lämnar det här steget. Uppgiftens tester skickas aldrig till en modell.
    ut.push({ id: String(u.id), klass: String(u.klass), prompt: String(u.prompt) });
  }
  return ut.sort((a, b) => a.id.localeCompare(b.id));
}

if (import.meta.main) {
  const arg = (namn: string) => { const i = Deno.args.indexOf(namn); return i >= 0 ? Deno.args[i + 1] : undefined; };
  const key = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  if (Deno.env.get("SUPABASE_URL") !== ORIGIN || !key || Deno.env.get("GITHUB_REF") !== "refs/heads/main"
    || Deno.env.get("GITHUB_EVENT_NAME") !== "workflow_dispatch") {
    console.error("provbank: ogiltig konfiguration; inget anrop görs");
    Deno.exit(2);
  }
  const ut = arg("--ut"), korning = arg("--korning"), tak = Number(arg("--tak")), max = arg("--max");
  if (!ut || !korning || !Number.isFinite(tak)) { console.error("provbank: --ut, --korning och --tak krävs"); Deno.exit(2); }
  const uppgifter = await lasUppgifter(new URL("./uppgifter", import.meta.url).pathname);
  const svar = await kor({ key, korning, takSek: tak, uppgifter, max: max === undefined ? undefined : Number(max) });
  await Deno.writeTextFile(ut, JSON.stringify(svar));
  if (!svar.rader.length) {
    // Inget att rätta: jobbet ska bli rött här, med orsaken, inte i rättningen.
    console.error(`provbank: inga rader att rätta${svar.stoppad ? ` (${svar.stoppad})` : ""}`);
    Deno.exit(1);
  }
  console.log(`provbank: ${svar.rader.length} rader, ${svar.rader.filter((r) => r.status === "svar").length} svar, `
    + `${svar.forbrukat_sek} kr av ${svar.tak_sek} kr` + (svar.stoppad ? `, stoppad: ${svar.stoppad}` : ""));
}
