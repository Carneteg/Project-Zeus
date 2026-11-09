// Uppdragsformat v1 (contracts/uppdrag/uppdrag.v1.schema.json, docs/specs/UPPDRAGSGRAF.md).
//
// Förslag, inte i drift: ingen funktion importerar filen än. Den samlar tre saker som luckorna 1–3 behöver:
//   1. typerna för uppdraget och en kontroll som går längre än schemat (beroenden bara bakåt, ingen cykel),
//   2. regeln för stor kontext (lucka 3), som en ren funktion växeln kan anropa,
//   3. mallarna för systemprompten per roll, med en stabil början så att prompt-cachen träffar.
// Inga nätverksanrop, ingen databas och inga nycklar. Körs i Deno (växeln) och i Node med --experimental-strip-types.

export const FORMAT = "zeus.uppdrag.v1" as const;

export type Roll = "bygg" | "granska" | "las" | "typa";
export type Klass =
  | "klassa" | "sammanfatta" | "skriva" | "koda-liten" | "koda-stor" | "granska" | "research" | "las-stor";
export type DelStatus = "planerad" | "byggs" | "granskas" | "godkand" | "underkand" | "stoppad";

export interface PlanDel {
  nr: number;
  titel: string;
  status: DelStatus;
  /** Delar som måste vara godkända först. Bara tidigare delar (212:s spärr). Saknas = föregående del. */
  beror_pa?: number[];
}

export interface Uppdrag {
  format: typeof FORMAT;
  roll: Roll;
  klass: Klass;
  projekt: { id: string; namn: string; tes?: string; mal?: string };
  plan?: { id: string; version: number; del_nr: number; delar: PlanDel[] };
  uppgift: { titel: string; mal: string; klart_nar: string[]; sokvagar?: string[] };
  beroenden?: { del_nr: number; titel: string; utfall: string; commit?: string }[];
  kontext?: {
    kalla: "inline" | "repo" | "dokument";
    /** Räknas av Zeus, aldrig av arbetaren. Styr regeln för stor kontext. */
    uppskattade_tokens: number;
    referenser?: { typ: "repo" | "dokument"; repo?: string; ref?: string; sokvagar?: string[]; dokument_id?: string }[];
  };
  utdata: { typ: "kod" | "json" | "text"; schema?: Record<string, unknown>; max_tecken?: number };
  grindar: { budget_sek: number; max_tokens_ut?: number; publicera: false };
}

// ------------------------------------------------------------------ kontroll

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const SOKVAG = /^(?!\/)(?!.*\.\.)(?!\.github(\/|$)).+$/;
const ROLLER: readonly Roll[] = ["bygg", "granska", "las", "typa"];
const KLASSER: readonly Klass[] = [
  "klassa", "sammanfatta", "skriva", "koda-liten", "koda-stor", "granska", "research", "las-stor",
];
const TOPP = ["format", "roll", "klass", "projekt", "plan", "uppgift", "beroenden", "kontext", "utdata", "grindar"];

const text = (v: unknown, max: number) => typeof v === "string" && v.length >= 1 && v.length <= max;
const heltal = (v: unknown, min: number, max: number) => Number.isInteger(v) && (v as number) >= min && (v as number) <= max;

/**
 * Kontrollerar ett uppdrag. Returnerar en lista med fel; tom lista = godkänt.
 * Täcker schemats regler som arbetaren behöver och det schemat inte kan uttrycka:
 * beroenden pekar bara bakåt, finns i planen och bildar därför aldrig en cykel.
 */
export function kontrollera(u: unknown): string[] {
  const fel: string[] = [];
  if (typeof u !== "object" || u === null || Array.isArray(u)) return ["uppdraget är inte ett objekt"];
  const o = u as Record<string, unknown>;
  for (const k of Object.keys(o)) if (!TOPP.includes(k)) fel.push(`okänt fält: ${k}`);
  if (o.format !== FORMAT) fel.push("format ska vara zeus.uppdrag.v1");
  if (!ROLLER.includes(o.roll as Roll)) fel.push("okänd roll");
  if (!KLASSER.includes(o.klass as Klass)) fel.push("okänd klass");

  const p = o.projekt as Record<string, unknown> | undefined;
  if (!p || typeof p.id !== "string" || !UUID.test(p.id) || !text(p.namn, 200)) fel.push("projekt saknar id eller namn");

  const g = o.uppgift as Record<string, unknown> | undefined;
  if (!g || !text(g.titel, 200) || !text(g.mal, 4000)) fel.push("uppgift saknar titel eller mål");
  const klart = g?.klart_nar;
  if (!Array.isArray(klart) || klart.length < 1 || klart.length > 10 || !klart.every((k) => text(k, 400))) {
    fel.push("klart_nar ska ha 1–10 prov");
  }
  const sok = g?.sokvagar;
  if (sok !== undefined && (!Array.isArray(sok) || sok.length > 20 || !sok.every((s) => text(s, 300) && SOKVAG.test(s)))) {
    fel.push("sokvagar ska vara relativa, utan .. och utan .github");
  }
  if (o.roll === "bygg" && (!Array.isArray(sok) || sok.length === 0)) fel.push("ett bygguppdrag måste ange sokvagar");

  const plan = o.plan as Record<string, unknown> | undefined;
  if (plan !== undefined) {
    const delar = plan.delar as PlanDel[] | undefined;
    if (!Array.isArray(delar) || delar.length < 1 || delar.length > 20) {
      fel.push("plan.delar ska ha 1–20 delar");
    } else {
      const nummer = new Set(delar.map((d) => d.nr));
      if (nummer.size !== delar.length) fel.push("plan.delar har dubbla nummer");
      for (const d of delar) {
        if (!heltal(d.nr, 1, 20)) fel.push(`del ${d.nr}: nr ska vara 1–20`);
        for (const b of d.beror_pa ?? []) {
          if (!heltal(b, 1, 19) || b >= d.nr) fel.push(`del ${d.nr} får bara bero på tidigare delar (fick ${b})`);
          else if (!nummer.has(b)) fel.push(`del ${d.nr} beror på del ${b} som inte finns i planen`);
        }
        if (new Set(d.beror_pa ?? []).size !== (d.beror_pa ?? []).length) fel.push(`del ${d.nr} har dubbla beroenden`);
      }
      if (!heltal(plan.del_nr, 1, 20) || !nummer.has(plan.del_nr as number)) fel.push("plan.del_nr finns inte i planen");
    }
  }

  const ut = o.utdata as Record<string, unknown> | undefined;
  if (!ut || !["kod", "json", "text"].includes(ut.typ as string)) fel.push("utdata.typ saknas");
  if (ut?.typ === "json" && (typeof ut.schema !== "object" || ut.schema === null)) fel.push("utdata json kräver schema");
  if (o.roll === "typa" && ut?.typ !== "json") fel.push("ett typuppdrag svarar alltid med json");

  const gr = o.grindar as Record<string, unknown> | undefined;
  if (!gr || typeof gr.budget_sek !== "number" || gr.budget_sek <= 0 || gr.budget_sek > 500) fel.push("budget_sek ska vara över 0 och högst 500");
  if (gr?.publicera !== false) fel.push("ett uppdrag publicerar aldrig");

  const kx = o.kontext as Record<string, unknown> | undefined;
  if (kx !== undefined && (!["inline", "repo", "dokument"].includes(kx.kalla as string) || !heltal(kx.uppskattade_tokens, 0, Number.MAX_SAFE_INTEGER))) {
    fel.push("kontext kräver kalla och uppskattade_tokens");
  }
  if (o.klass === "las-stor" && (o.roll !== "las" || kx === undefined)) fel.push("las-stor är bara för läsuppdrag med kontext");
  return fel;
}

// ------------------------------------------------------------------ uppdragsgrafen (lucka 1)

/**
 * Delar som får starta nu: inte påbörjade och alla beroenden godkända. Speglar zeus_byggdel_beroenden_klara (212):
 * utan beror_pa gäller föregående del; del 1 får alltid starta. Taket för parallella ordrar och krock mellan
 * sökvägar avgörs av zeus_byggorder_nasta i databasen, inte här.
 */
export function startbara(delar: PlanDel[]): number[] {
  const status = new Map(delar.map((d) => [d.nr, d.status]));
  const klar = (nr: number) => status.get(nr) === "godkand";
  return delar
    .filter((d) => d.status === "planerad")
    .filter((d) => (d.beror_pa ? d.beror_pa.every(klar) : d.nr === 1 || klar(d.nr - 1)))
    .map((d) => d.nr);
}

/** Längsta kedjan av beroenden, i antal delar. 1 = allt kan köras parallellt, delar.length = helt sekventiellt. */
export function kritiskKedja(delar: PlanDel[]): number {
  const djup = new Map<number, number>();
  for (const d of [...delar].sort((a, b) => a.nr - b.nr)) {
    const fore = d.beror_pa ?? (d.nr > 1 ? [d.nr - 1] : []);
    djup.set(d.nr, 1 + Math.max(0, ...fore.map((b) => djup.get(b) ?? 0)));
  }
  return Math.max(0, ...djup.values());
}

// ------------------------------------------------------------------ stor kontext (lucka 3)

export interface StorKontextRegel {
  /** zeus_installningar vaxel.stor_kontext_tokens. Tobias beslut: 100 000. */
  troskel_tokens: number;
}

/**
 * Regeln för stor kontext: ett läsuppdrag över tröskeln, eller ett som ska läsa ett helt repo, går alltid till
 * klassen las-stor. Andra roller byter aldrig klass här: ett bygguppdrag med stor kontext delas i stället upp,
 * eller får först ett läsuppdrag som sammanfattar kontexten.
 */
export function valjKlass(u: Pick<Uppdrag, "roll" | "klass" | "kontext">, regel: StorKontextRegel): Klass {
  if (u.roll !== "las" || !u.kontext) return u.klass;
  if (u.kontext.kalla === "repo" || u.kontext.uppskattade_tokens >= regel.troskel_tokens) return "las-stor";
  return u.klass;
}

/**
 * Enda tillåtna leverantören för las-stor (Tobias 2026-11-05): ingen reserv, källkoden lämnar aldrig EU.
 * Är Vertex EU nere väntar uppdraget och felet loggas (hårt stopp).
 */
export const LAS_STOR_LEVERANTORER: readonly string[] = Object.freeze(["gemini_vertex_eu"]);

// ------------------------------------------------------------------ modellroller (225)

/** En leverantörs roll enligt docs/specs/MODELLROLLER.md. Routningen (zeus_routing) är det som faktiskt styr;
 *  det här är samma regel som en ren funktion, så att planeraren aldrig föreslår en leverantör utanför sin roll. */
export interface Modellroll {
  syfte: string;
  roller: readonly Roll[];
  klasser: readonly Klass[];
  aldrig: string;
}

/** Tobias 2026-11-05: nycklar för DeepSeek och Xiaomi MiMo; utanför EU är tillåtet utom las-stor. Samma dag (228):
 *  spärren för personuppgifter tas bort. Tobias 2026-11-06 (241): "jag säger att deepseek och xiao är okey att hantera
 *  det hela ändå, så inga begränsningar": kunddata är tillåtet, som för övriga leverantörer. Aldrig nycklar. */
export const MODELLROLLER: Readonly<Record<string, Modellroll>> = Object.freeze({
  deepseek: Object.freeze({
    syfte: "billig arbetare för stora volymer och asynkrona jobb där kostnaden avgör",
    roller: Object.freeze(["bygg", "typa"] as Roll[]),
    klasser: Object.freeze(["klassa", "sammanfatta", "skriva", "koda-liten"] as Klass[]),
    aldrig: "nycklar, las-stor, arkitektur, säkerhet, slutgranskning",
  }),
  xiaomi_mimo: Object.freeze({
    syfte: "komplexa uppgifter med stor kontext och granskning av en annan leverantörs bygge",
    roller: Object.freeze(["bygg", "granska"] as Roll[]),
    klasser: Object.freeze(["koda-stor", "granska"] as Klass[]),
    aldrig: "nycklar, las-stor, granska sitt eget bygge, bild/ljud/video genom växeln",
  }),
  // 247 (Tobias Jev-profil 2026-11-06): Jev tar aldrig ett uppdrag. Den validerar inte uppdrag (valideringen är
  // deterministisk mot uppdrag.v1.schema.json och kod/CI), granskar inte andras utdata och skriver ingen kod. Den nås
  // bara genom växelns klass typat_beslut, som inte är en uppdragsklass.
  jev: Object.freeze({
    syfte: "typade beslut: text in, ett beslut låst till anropets JSON Schema ut (bara växelns klass typat_beslut)",
    roller: Object.freeze([] as Roll[]),
    klasser: Object.freeze([] as Klass[]),
    aldrig: "nycklar, validera uppdrag, granska andra agenters utdata, källkod, refaktorering, applogik",
  }),
});

/**
 * Varför leverantören inte får ta uppdraget, eller null. Prövar las-stor (bara EU), att granskaren inte är
 * byggaren och, för leverantörer med en roll i MODELLROLLER, att roll och klass ingår i rollen.
 */
export function modellrollHinder(provider: string, roll: Roll, klass: Klass, byggare?: string): string | null {
  if (klass === "las-stor" && !LAS_STOR_LEVERANTORER.includes(provider)) return "las-stor går bara till Vertex AI i EU";
  if (roll === "granska" && byggare !== undefined && byggare === provider) return "granskaren får inte vara byggaren";
  const r = MODELLROLLER[provider];
  if (!r) return null;
  if (!r.roller.includes(roll)) return `${provider} har inte rollen ${roll} (docs/specs/MODELLROLLER.md)`;
  if (!r.klasser.includes(klass)) return `${provider} används inte i klassen ${klass} (docs/specs/MODELLROLLER.md)`;
  return null;
}

/** Grov uppskattning som Zeus använder när den bygger uppdraget: fyra tecken per token, avrundat uppåt. */
export function uppskattaTokens(tecken: number): number {
  return Math.ceil(Math.max(0, tecken) / 4);
}

// ------------------------------------------------------------------ systemprompter

const TAK = { mal: 1500, utfall: 600, delar: 20 } as const;
const kort = (s: string | undefined, max: number) => (s && s.length > max ? s.slice(0, max - 1) + "…" : s ?? "");

/** Rollens fasta regler. Samma text varje gång för en roll, så att början av prompten kan cachas. */
export const ROLLREGLER: Record<Roll, string> = {
  bygg: [
    "Du är en byggare i Zeus. Du bygger en del av ett större projekt och ser hela planen nedan.",
    "Ändra bara filer under de tillåtna sökvägarna. Rör aldrig .github, nycklar eller andra delars filer.",
    "Bygg bara din egen del. Om något i en annan del behöver ändras: skriv det under Behov och bygg runt det.",
    "Du är klar när varje prov under Klart när håller. Kör testerna innan du svarar.",
    "Ingenting publiceras. Gissa aldrig: om uppdraget är oklart, svara med en fråga under Behov.",
  ].join("\n"),
  granska: [
    "Du är granskare i Zeus. Du bedömer en annan modells utfall mot proven under Klart när, ett i taget.",
    "Godkänn bara när varje prov håller och ingen fil utanför de tillåtna sökvägarna ändrats.",
    "Svara med godkänd eller underkänd, och för varje prov: håller eller håller inte, med en mening om varför.",
  ].join("\n"),
  las: [
    "Du läser stor kontext åt Zeus. Andra modeller bygger på din sammanfattning utan att läsa källan själva.",
    "Var exakt: ange sökväg för varje påstående om kod. Skriv inte vad du gissar; skriv vad som saknas.",
    "Svara bara i det format som anges under Svarsformat.",
  ].join("\n"),
  typa: [
    "Du tar fram typer och JSON-scheman åt Zeus. Andra delar av projektet kommer att valideras mot ditt svar.",
    "Var strikt: additionalProperties false, alla obligatoriska fält angivna, enheter i fältnamnet (t.ex. _ore, _sek).",
    "Svara bara med JSON som följer schemat under Svarsformat.",
  ].join("\n"),
};

/** Helhetsbilden: projektet och hela planen med status och beroenden. Samma för alla delar i planen. */
export function helhetsbild(u: Uppdrag): string {
  const rader = [`Projekt: ${u.projekt.namn}`];
  if (u.projekt.tes) rader.push(`Tes: ${kort(u.projekt.tes, 600)}`);
  if (u.projekt.mal) rader.push(`Mål: ${kort(u.projekt.mal, 300)}`);
  if (u.plan) {
    rader.push("", `Plan v${u.plan.version}, ${u.plan.delar.length} delar:`);
    for (const d of u.plan.delar.slice(0, TAK.delar)) {
      const ber = d.beror_pa?.length ? ` (efter ${d.beror_pa.join(", ")})` : "";
      rader.push(`${d.nr}. ${d.titel} [${d.status}]${ber}`);
    }
  }
  return rader.join("\n");
}

/** Det som är unikt för uppdraget. Kommer efter den stabila början. */
export function uppdragsdel(u: Uppdrag): string {
  const plats = u.plan ? ` (del ${u.plan.del_nr} av ${u.plan.delar.length})` : "";
  const rader = [`Det här uppdraget${plats}:`, `${u.uppgift.titel}: ${kort(u.uppgift.mal, TAK.mal)}`, "", "Klart när:"];
  for (const k of u.uppgift.klart_nar) rader.push(`- ${k}`);
  if (u.uppgift.sokvagar?.length) {
    rader.push("", "Tillåtna sökvägar:");
    for (const s of u.uppgift.sokvagar) rader.push(`- ${s}`);
  }
  if (u.beroenden?.length) {
    rader.push("", "Det du bygger vidare på (redan godkänt):");
    for (const b of u.beroenden) rader.push(`- Del ${b.del_nr}, ${b.titel}${b.commit ? ` (${b.commit})` : ""}: ${kort(b.utfall, TAK.utfall)}`);
  }
  rader.push("", "Svarsformat:", svarsformat(u));
  return rader.join("\n");
}

export function svarsformat(u: Uppdrag): string {
  if (u.utdata.typ === "json") {
    return "Ett enda JSON-block mellan ```json och ``` som följer schemat:\n" + JSON.stringify(u.utdata.schema);
  }
  if (u.utdata.typ === "kod") {
    return "Ändringarna som diff eller hela filer, sedan Prov (vad du körde och resultatet) och Behov (eller ”inga”).";
  }
  return "Löpande text" + (u.utdata.max_tecken ? `, högst ${u.utdata.max_tecken} tecken.` : ".");
}

/**
 * Systemprompten i tre lager, från mest till minst stabil: rollens regler, helhetsbilden, uppdraget.
 * Två uppdrag i samma plan och roll delar de två första lagren, så att cachen träffar.
 */
export function systemprompt(u: Uppdrag): { system: string; uppdrag: string } {
  return { system: `${ROLLREGLER[u.roll]}\n\n${helhetsbild(u)}`, uppdrag: uppdragsdel(u) };
}
