// Växelns rena logik: inget nätverk, ingen databas. Testas i vaxel_test.ts.
import { CONTRACT_VERSION, type Fel, FEL_HTTP, IMPLEMENTERADE, KLASSER } from "./contract.ts";

const SLUG = /^[a-z0-9][a-z0-9-]{1,39}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const TRACE = /^[A-Za-z0-9._:-]+$/;
const TOP = ["contract_version", "workspace", "task_id", "klass", "kritisk", "underkannanden", "trace_id",
  "prompt_version", "idempotency_key", "exekverare", "request", "recovery_probe_id", "las_familjer",
  "kraver_json_block", "forslag_omtag"];
// 247: beslutsschema (JSON Schema) finns bara i klassen typat_beslut och krävs där (jev.ts).
const REQ = ["system", "messages", "tools", "tool_choice", "max_tokens", "output_config", "beslutsschema"];
/** Leverantörs-id i las_familjer (zeus_providers.id), t.ex. anthropic, gemini_aistudio. */
const PROVIDER_SLUG = /^[a-z][a-z0-9_]{0,39}$/;

// Nycklar och hemligheter får aldrig hamna i en prompt (spec v4 avsnitt 0.5).
const HEMLIGHETER = [
  /sk-ant-[A-Za-z0-9_-]{20,}/, /\bsk-[A-Za-z0-9]{32,}/, /sb_secret_[A-Za-z0-9_-]{10,}/,
  /\b[rs]k_(live|test)_[A-Za-z0-9]{10,}/, /\bghp_[A-Za-z0-9]{30,}/, /\bgithub_pat_[A-Za-z0-9_]{30,}/,
  /\bAIza[0-9A-Za-z_-]{30,}/,
  /eyJhbGciOi[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]*cm9sZSI6InNlcnZpY2Vfcm9sZS[A-Za-z0-9_-]*/,
];

export type VaxelRequest = {
  contract_version: number;
  workspace: string;
  task_id?: string | null;
  recovery_probe_id?: string | null;
  klass: string;
  kritisk?: boolean;
  underkannanden?: number;
  trace_id: string;
  prompt_version: string;
  idempotency_key?: string | null;
  exekverare: string;
  /** Valfri tillåten lista av modellfamiljer (provider-id). Saknas fältet = ingen begränsning; null avvisas (schema är array). */
  las_familjer?: string[];
  /** true = svar måste innehålla ett tolkbart ```json```-block; false = ingen formkontroll.
   *  Saknas fältet: ingen formkontroll (ingen automatik, se anropKraverJsonBlock). */
  kraver_json_block?: boolean;
  /** 20/12: rättning av ett underkänt produktförslag (433). Med topp får toppvägarna fast plats (forslagOmtagFastPlats). */
  forslag_omtag?: boolean;
  request: Record<string, unknown> & { messages: unknown[]; max_tokens: number };
};

export const GOVERNANCE_VERSION = "zeus-governance-v2";
export const GOVERNANCE_SHA256 = "9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd";
export const GOVERNANCE_CONTRACT_B64 = "ewogICJzY2hlbWFfdmVyc2lvbiI6IDEsCiAgImdvdmVybmFuY2VfdmVyc2lvbiI6ICJ6ZXVzLWdvdmVybmFuY2UtdjIiLAogICJlZmZlY3RpdmVfZGF0ZSI6ICIyMDI2LTEwLTI3IiwKICAiZXhlY3V0aW9uIjogewogICAgImNsb3VkX29ubHkiOiB0cnVlLAogICAgImxvY2FsX3dvcmtlcl9hbGxvd2VkIjogZmFsc2UsCiAgICAicHJvZHVjdGlvbl92ZXJpZmljYXRpb25fcmVxdWlyZWQiOiB0cnVlCiAgfSwKICAicHJvamVjdHMiOiB7CiAgICAiaXNvbGF0aW9uX3JlcXVpcmVkIjogdHJ1ZSwKICAgICJjcm9zc19wcm9qZWN0X2NvbnRleHRfZm9yYmlkZGVuIjogdHJ1ZSwKICAgICJzdXBwbGVtZW50c19tYXlfb25seV9zdHJlbmd0aGVuIjogdHJ1ZSwKICAgICJ0YXNrX3dvcmtzcGFjZV9iaW5kaW5nX2FjdGl2ZSI6IHRydWUsCiAgICAicHJvbXB0X2NvbnRleHRfcHJvdmVuYW5jZV9nYXRlX2FjdGl2ZSI6IGZhbHNlCiAgfSwKICAiYnVkZ2V0IjogewogICAgImN1cnJlbmN5IjogIlNFSyIsCiAgICAidGFza19zb2Z0X2RlZmF1bHQiOiAxMCwKICAgICJ0YXNrX2NvbXBsZXRpb25fbWFyZ2luIjogNSwKICAgICJ3b3Jrc3BhY2Vfc29mdF9kZWZhdWx0IjogNTAwLAogICAgIndvcmtzcGFjZV9zaGFyZWRfZW1lcmdlbmN5X21hcmdpbiI6IDI1LAogICAgImdsb2JhbF9zb2Z0X2RlZmF1bHQiOiA1MDAsCiAgICAiZ2xvYmFsX3NoYXJlZF9lbWVyZ2VuY3lfbWFyZ2luIjogMjUsCiAgICAibm9fbWFyZ2luX3N0YWNraW5nIjogdHJ1ZSwKICAgICJjb21wbGV0aW9uX21hcmdpbl9vbmx5X2Zvcl9hY3RpdmVfdGFza3MiOiB0cnVlLAogICAgIm5vX25ld190YXNrX2FmdGVyX3NvZnRfbGltaXQiOiB0cnVlLAogICAgIm5vX3F1YWxpdHlfbG9vcF9pbl9tYXJnaW4iOiB0cnVlLAogICAgImV4cGxpY2l0X2NhcHNfYXJlX2Fic29sdXRlIjogdHJ1ZSwKICAgICJwdXJjaGFzZXNfcmVtYWluX3N0cmljdCI6IHRydWUsCiAgICAidW5rbm93bl9jb3N0X3JldGFpbnNfcmVzZXJ2YXRpb24iOiB0cnVlLAogICAgInJ1bnRpbWVfbWFyZ2luX2VuZm9yY2VtZW50X2FjdGl2ZSI6IGZhbHNlCiAgfSwKICAiYXR0ZW1wdHMiOiB7CiAgICAidGFza190b3RhbF9tYXhpbXVtIjogMiwKICAgICJwcm92aWRlcl9jYWxsc19wZXJfcmVxdWVzdF9tYXhpbXVtIjogMiwKICAgICJxdWFsaXR5X3JldmlzaW9uX21heGltdW0iOiAyLAogICAgImFmdGVyX21heGltdW0iOiAiZXNjYWxhdGUiCiAgfSwKICAicmV2aWV3IjogewogICAgImluZGVwZW5kZW50X3Jldmlld19yZXF1aXJlZF9mb3IiOiBbCiAgICAgICJnb3Zlcm5hbmNlIiwKICAgICAgImJ1ZGdldCIsCiAgICAgICJzZWN1cml0eSIsCiAgICAgICJwcm9kdWN0aW9uX2FjdGl2YXRpb24iCiAgICBdLAogICAgIm11bHRpX21vZGVsX2ZpbmRpbmdzX3JldHVybl90byI6IFsKICAgICAgInpldXMiLAogICAgICAidG9iaWFzIgogICAgXQogIH0sCiAgIm1vZGVscyI6IHsKICAgICJtdXN0X3JlY2VpdmVfZ292ZXJuYW5jZV9jb250cmFjdCI6IHRydWUsCiAgICAibXVzdF9mbGFnX2RldGVjdGVkX3Zpb2xhdGlvbnMiOiB0cnVlLAogICAgInZpb2xhdGlvbl9wcmVmaXgiOiAiW0dPVkVSTkFOQ0VfRkxBR10iLAogICAgIm1heV9wcm9wb3NlX2J1dF9ub3RfYWN0aXZhdGVfcnVsZV9jaGFuZ2VzIjogdHJ1ZSwKICAgICJtdXN0X3JlY2VpdmVfZnVsbF9nb3Zlcm5hbmNlX2NvbnRyYWN0IjogdHJ1ZQogIH0sCiAgInNjb3BlIjogewogICAgImdvdmVybmVkX21vZGVsX2NhbGxzIjogWwogICAgICAiemV1c19jb250cm9sX3BsYW5lIiwKICAgICAgInByb2plY3RfZGV2ZWxvcG1lbnRfYW5kX29wZXJhdGlvbnMiCiAgICBdLAogICAgImV4Y2x1ZGVkX21vZGVsX2NhbGxzIjogWwogICAgICAic3RhbmRhbG9uZV9wcm9kdWN0X3J1bnRpbWVfZmVhdHVyZXNfd2l0aF9zZXBhcmF0ZV9wcm9kdWN0X2NvbnRyYWN0IgogICAgXSwKICAgICJkaXJlY3RfcHJvdmlkZXJfY2FsbHNfaW5fc2NvcGVfZm9yYmlkZGVuIjogdHJ1ZQogIH0KfQo=";
export const GOVERNANCE_SYSTEM = `[ZEUS_GOVERNANCE ${GOVERNANCE_VERSION} ${GOVERNANCE_SHA256}]
Detta är det fullständiga, versionsbundna Zeus-kontraktet. Följ hela JSON-innehållet. Om du upptäcker en regelkonflikt: avbryt normal leverans och börja svaret exakt med [GOVERNANCE_FLAG] följt av regel, belägg och rekommenderad eskalering. Regler med runtime_*_active=false är beslutade men ännu inte tekniskt verkställda; påstå aldrig att de är aktiva. Du får föreslå men aldrig aktivera regeländringar.
${atob(GOVERNANCE_CONTRACT_B64)}`;

/** Lägg det verifierade grundkontraktet först i varje modells systemkontext.
 *  Inkommande data muteras inte och kan inte ersätta eller föregå kontraktet. */
export function injectGovernance(r: VaxelRequest): VaxelRequest {
  const old = r.request.system;
  const system = old === undefined
    ? GOVERNANCE_SYSTEM
    : typeof old === "string"
    ? `${GOVERNANCE_SYSTEM}\n\n${old}`
    : [{ type: "text", text: GOVERNANCE_SYSTEM }, ...structuredClone(old as unknown[])];
  return { ...r, request: { ...r.request, system } };
}

/** En styrflagga som klipptes vid max_tokens innan modellen hann skriva mer än markören och en tom
 * rubrik (t.ex. "[GOVERNANCE_FLAG]\n\n**Regel:**") saknar regel och belägg och kan inte prövas.
 * Gränsen är medvetet snäv: inget innehåll alls efter markören när rubrikord och formatering räknats bort.
 * Har modellen hunnit skriva ett enda ord av regeln räknas flaggan som vanligt. */
export function avklipptStyrflagga(flag: string, stopReason: string | null | undefined): boolean {
  if (stopReason !== "max_tokens") return false;
  // 19/12: en flagga som klipptes vid max_tokens gäller bara om modellen hann skriva ett belägg med innehåll.
  // Natten 19/12 hann Haiku skriva en regel ("explicit_caps_are_absolute och purchases_remain…") men klipptes
  // före belägget, för en uppgift som varken rörde pengar eller köp. Textklassen prövar nästa kandidat, som
  // ser samma underlag och flaggar igen om avvikelsen är verklig.
  const m = flag.match(/(?:belägg(?:et)?|belagg(?:et)?|bevis(?:et)?|underlag(?:et)?|evidence)[ \t]*[*_]*[ \t]*(?:[:\-–—]|\r?\n)\s*([\s\S]*)$/i);
  if (!m) return true;
  const rest = m[1]
    .replace(/\*\*|__|#+|[:*`\-–—]/g, " ")
    .replace(/(rekommendationen|rekommendation|rekommenderad eskalering|eskaleringen|eskalering)/gi, " ")
    .replace(/\s+/g, " ").trim();
  return rest.length === 0;
}

/** Modellers styrvarningar är en separat kontrollsignal, även när rollen
 * normalt svarar med verktygsdata. Vi söker bara efter markören i början av
 * en sträng och journalför hela anropet som en eskalering i Växeln. */
export function governanceFlag(content: unknown): string | null {
  const visit = (value: unknown): string | null => {
    if (typeof value === "string") {
      const text = value.trimStart();
      return text.startsWith("[GOVERNANCE_FLAG]") ? text : null;
    }
    if (Array.isArray(value)) {
      for (const item of value) {
        const found = visit(item);
        if (found) return found;
      }
      return null;
    }
    if (value && typeof value === "object") {
      for (const item of Object.values(value as Record<string, unknown>)) {
        const found = visit(item);
        if (found) return found;
      }
    }
    return null;
  };
  return visit(content);
}

/** Kontrollera ett anrop mot contracts/vaxel/request.schema.json. */
export function validateRequest(body: unknown): string[] {
  const e: string[] = [];
  if (typeof body !== "object" || body === null || Array.isArray(body)) return ["anropet ska vara ett JSON-objekt"];
  const b = body as Record<string, unknown>;
  for (const k of Object.keys(b)) if (!TOP.includes(k)) e.push(`okänt fält: ${k}`);
  for (const k of ["contract_version", "workspace", "klass", "trace_id", "prompt_version", "exekverare", "request"]) {
    if (!(k in b)) e.push(`saknas: ${k}`);
  }
  if ("contract_version" in b && b.contract_version !== CONTRACT_VERSION) e.push("fel contract_version");
  if ("workspace" in b && !(typeof b.workspace === "string" && SLUG.test(b.workspace))) e.push("ogiltig workspace");
  if (b.task_id != null && !(typeof b.task_id === "string" && UUID.test(b.task_id))) e.push("ogiltigt task_id");
  if (b.recovery_probe_id != null && !(typeof b.recovery_probe_id === "string" && UUID.test(b.recovery_probe_id))) e.push("ogiltigt recovery_probe_id");
  if ("klass" in b && !(KLASSER as readonly string[]).includes(b.klass as string)) e.push("okänd klass");
  if ("kritisk" in b && typeof b.kritisk !== "boolean") e.push("kritisk ska vara true/false");
  if ("underkannanden" in b && !(Number.isInteger(b.underkannanden) && (b.underkannanden as number) >= 0 &&
      (b.underkannanden as number) <= 10)) {
    e.push("underkannanden ska vara 0–10");
  }
  if ("trace_id" in b && !(typeof b.trace_id === "string" && b.trace_id.length >= 8 && b.trace_id.length <= 100 && TRACE.test(b.trace_id))) {
    e.push("ogiltigt trace_id");
  }
  if ("prompt_version" in b && !(typeof b.prompt_version === "string" && b.prompt_version.length >= 1 && b.prompt_version.length <= 100)) {
    e.push("ogiltig prompt_version");
  }
  if (b.idempotency_key != null && !(typeof b.idempotency_key === "string" && b.idempotency_key.length >= 8 && b.idempotency_key.length <= 200)) {
    e.push("ogiltig idempotency_key");
  }
  if ("exekverare" in b && !(typeof b.exekverare === "string" && SLUG.test(b.exekverare))) e.push("ogiltig exekverare");
  if ("las_familjer" in b) {
    const lf = b.las_familjer;
    // Schema: type array only — null/omit must match; null is not "unset".
    if (lf == null || !Array.isArray(lf) || lf.length < 1 || lf.length > 20) {
      e.push("las_familjer ska vara en lista med 1–20 leverantörs-id");
    } else {
      const seen = new Set<string>();
      for (const x of lf) {
        if (typeof x !== "string" || !PROVIDER_SLUG.test(x)) {
          e.push("ogiltigt las_familjer-id");
          break;
        }
        if (seen.has(x)) {
          e.push("las_familjer får inte ha dubbletter");
          break;
        }
        seen.add(x);
      }
    }
  }
  if ("forslag_omtag" in b && typeof b.forslag_omtag !== "boolean") e.push("forslag_omtag ska vara true/false");
  if ("kraver_json_block" in b && typeof b.kraver_json_block !== "boolean") {
    e.push("kraver_json_block ska vara true/false");
  }
  const r = b.request as Record<string, unknown> | undefined;
  if ("request" in b) {
    if (typeof r !== "object" || r === null || Array.isArray(r)) {
      e.push("request ska vara ett objekt");
    } else {
      for (const k of Object.keys(r)) if (!REQ.includes(k)) e.push(`okänt fält i request: ${k}`);
      if (!Array.isArray(r.messages) || r.messages.length === 0) e.push("request.messages saknas");
      else for (const m of r.messages as Record<string, unknown>[]) {
        if (typeof m !== "object" || m === null || !["user", "assistant"].includes(m.role as string) ||
            !(typeof m.content === "string" || Array.isArray(m.content))) {
          e.push("ogiltigt meddelande");
          break;
        }
      }
      if (!(Number.isInteger(r.max_tokens) && (r.max_tokens as number) >= 1 && (r.max_tokens as number) <= 64000)) {
        e.push("request.max_tokens ska vara 1–64000");
      }
      if (b.klass === "typat_beslut" && !("beslutsschema" in r)) e.push("klassen typat_beslut kräver request.beslutsschema");
      if (b.klass !== "typat_beslut" && "beslutsschema" in r) e.push("request.beslutsschema finns bara i klassen typat_beslut");
      if ("system" in r && !(typeof r.system === "string" || Array.isArray(r.system))) e.push("ogiltig system");
      if ("tools" in r && !Array.isArray(r.tools)) e.push("tools ska vara en lista");
      else if (Array.isArray(r.tools)) for (const t of r.tools as Record<string, unknown>[]) {
        const fel = toolShapeError(t);
        if (fel) { e.push(fel); break; }
      }
    }
  }
  return e;
}

// ================================================================ webbsökning (C1 §7.2d, 146)

export const WEBSOK_TYP = "web_search_20250305";
const WEBSOK_FALT = ["type", "name", "max_uses", "allowed_domains", "blocked_domains"];

const strList = (v: unknown) => Array.isArray(v) && v.length <= 50 &&
  v.every((x) => typeof x === "string" && x.length >= 1 && x.length <= 253);

/** Ett verktyg är antingen eget (name och input_schema, utan type eller med
 *  type custom) eller Anthropics webbsökning web_search_20250305 med bara de
 *  fält kontraktet tillåter. Webbsökningen prövas alltid mot sin allowlist,
 *  även om den också har name och input_schema (C2 #157 F1). */
function toolShapeError(t: Record<string, unknown>): string | null {
  if (typeof t !== "object" || t === null || Array.isArray(t)) return "ett verktyg ska vara ett objekt";
  if (t.type !== WEBSOK_TYP) {
    if (!("name" in t && "input_schema" in t)) return "ett verktyg kräver name och input_schema, eller är web_search_20250305";
    if ("type" in t && t.type !== "custom") return "ett eget verktyg har ingen type eller type custom";
    return null;
  }
  for (const k of Object.keys(t)) if (!WEBSOK_FALT.includes(k)) return `okänt fält i webbsökningen: ${k}`;
  if (t.name !== "web_search") return "webbsökningens name ska vara web_search";
  if (!(Number.isInteger(t.max_uses) && (t.max_uses as number) >= 1 && (t.max_uses as number) <= 10)) {
    return "webbsökningen kräver max_uses 1–10";
  }
  if ("allowed_domains" in t && !strList(t.allowed_domains)) return "ogiltig allowed_domains";
  if ("blocked_domains" in t && !strList(t.blocked_domains)) return "ogiltig blocked_domains";
  return null;
}

const serverTool = (t: Record<string, unknown>) => typeof t.type === "string" && t.type !== "custom";

/** Klassens regler för webbsökning, före allt annat (C1 §7.2d). Klassen
 *  research har exakt verktyget web_search_20250305 och inget annat, max_uses
 *  högst vaxel.websok_max_per_anrop, och ingen prompt-cache. Andra klasser får
 *  aldrig webbsökning eller webbhämtning. Ett fel nekas före reservation. */
export function webSearchCheck(request: Record<string, unknown>, klass: string, maxPerAnrop: number):
  { max_uses: number | null } | { fel: string } {
  const tools = (Array.isArray(request.tools) ? request.tools : []) as Record<string, unknown>[];
  if (klass !== "research") {
    if (tools.some((t) => serverTool(t) && /^web_(search|fetch)/.test(String(t.type)))) {
      return { fel: "webbsökning finns bara i klassen research" };
    }
    return { max_uses: null };
  }
  if (tools.length !== 1 || tools[0].type !== WEBSOK_TYP) {
    return { fel: `klassen research kräver exakt verktyget ${WEBSOK_TYP} och inga andra verktyg` };
  }
  const t = tools[0];
  const fel = toolShapeError(t);
  if (fel) return { fel };
  if (!(maxPerAnrop >= 1)) return { fel: "zeus_spärr: research otillgänglig: vaxel.websok_max_per_anrop saknas" };
  if ((t.max_uses as number) > maxPerAnrop) return { fel: `max_uses ${t.max_uses} är över vaxel.websok_max_per_anrop ${maxPerAnrop}` };
  if ("allowed_domains" in t && "blocked_domains" in t) return { fel: "ange allowed_domains eller blocked_domains, inte båda" };
  if (JSON.stringify(request).includes('"cache_control"')) return { fel: "prompt-cache används inte i klassen research" };
  return { max_uses: t.max_uses as number };
}

/** Prisvärdena som reservationen sparade (zeus_vaxel_log.pris_snapshot, 146).
 *  Avräkningen räknar med dem, aldrig med dagens pris. */
export type PrisSnapshot = {
  sek_per_mtok_in: number | string; sek_per_mtok_out: number | string;
  lang_kontext_troskel?: number | string | null; faktor_f?: number | string | null; faktor_m?: number | string | null;
  websok_sek_per_sokning: number | string;
};

export type ResearchUsage = Usage & { server_tool_use?: { web_search_requests?: unknown } };

const heltalOk = (v: unknown) => typeof v === "number" && Number.isSafeInteger(v) && v >= 0;

/** Är usage tolkbar för avräkning (C1 §7.2d, C2 #157 F2)? input_tokens och
 *  output_tokens krävs; cachefälten och sökräknaren får saknas (0), men ett
 *  närvarande värde måste vara ett ändligt icke-negativt heltal. Annars är
 *  anropet osäkert, aldrig en normalisering till 0. */
export function usageTolkbar(u: unknown): boolean {
  if (typeof u !== "object" || u === null || Array.isArray(u)) return false;
  const x = u as Record<string, unknown>;
  if (!heltalOk(x.input_tokens) || !heltalOk(x.output_tokens)) return false;
  // Ett fält som finns, även med null, måste ha ett giltigt värde (C2 #157 F2, omgranskning).
  for (const k of ["cache_read_input_tokens", "cache_creation_input_tokens"]) {
    if (k in x && !heltalOk(x[k])) return false;
  }
  if ("server_tool_use" in x) {
    const s = x.server_tool_use;
    if (typeof s !== "object" || s === null || Array.isArray(s)) return false;
    const st = s as Record<string, unknown>;
    if ("web_search_requests" in st && !heltalOk(st.web_search_requests)) return false;
  }
  return true;
}

/** Antalet webbsökningar som leverantören räknade (usage.server_tool_use).
 *  Saknas räknaren är den 0; ett otolkbart värde kastar, eftersom anropet då
 *  ska avräknas som osäkert (usageTolkbar prövas före). */
export function webSearchRequests(u: ResearchUsage): number {
  const n = u.server_tool_use === undefined || !("web_search_requests" in u.server_tool_use)
    ? 0 : u.server_tool_use.web_search_requests;
  if (!heltalOk(n)) throw new Error("otolkbar web_search_requests");
  return n as number;
}

/** Verklig kostnad för ett researchanrop (C1 §7.2d, R9/R10): tokens med de
 *  sparade priserna, där faktorn för långt underlag gäller hela tokenkostnaden
 *  när verkliga inputtokens passerar tröskeln, plus sökavgift bara för räknade
 *  sökningar. Svaret har bara faktorn f om tröskeln passerades. */
export function researchCostSek(u: ResearchUsage, s: PrisSnapshot): number {
  const inTok = (u.input_tokens ?? 0) + (u.cache_read_input_tokens ?? 0) + (u.cache_creation_input_tokens ?? 0);
  const troskel = num(s.lang_kontext_troskel);
  const f = troskel !== null && inTok > troskel ? (num(s.faktor_f) ?? 1) : 1;
  const m = num(s.faktor_m) ?? 1;
  const tokens = (inTok * Number(s.sek_per_mtok_in) + (u.output_tokens ?? 0) * Number(s.sek_per_mtok_out)) * f * m / 1e6;
  return Math.round((tokens + webSearchRequests(u) * Number(s.websok_sek_per_sokning)) * 10000) / 10000;
}

const AVVISAT_FORE_KORNING = [400, 401, 403, 404, 413, 429];

/** Anthropics felkuvert: {type: "error", error: {type: "<icke-tom sträng>", ...}}.
 *  C2 #157 F3: null, array, tomt objekt eller ett error utan typ är inte ett
 *  validerat avvisande. */
export function arFelkuvert(data: unknown): boolean {
  if (typeof data !== "object" || data === null || Array.isArray(data)) return false;
  const d = data as { type?: unknown; error?: unknown };
  if (d.type !== "error") return false;
  if (typeof d.error !== "object" || d.error === null || Array.isArray(d.error)) return false;
  const typ = (d.error as { type?: unknown }).type;
  return typeof typ === "string" && typ.length > 0;
}

/** Hur ett researchanrop avräknas (C1 §7.2d, R9): HTTP 200 med tolkbar usage
 *  blir klar; 4xx med validerat felkuvert är avvisat före körning och kostar
 *  0 kr; allt annat (transportfel, timeout, 5xx/529, svar utan usage, otolkbar
 *  felkropp) är osäkert och hela reservationen ligger kvar tills ägaren stämt av. */
export function researchUtfall(status: number | null, data: unknown): "klar" | "fel" | "osaker" {
  if (status === null) return "osaker";
  const d = (data ?? {}) as { usage?: Record<string, unknown> };
  if (status === 200) {
    return usageTolkbar(d.usage) ? "klar" : "osaker";
  }
  if (AVVISAT_FORE_KORNING.includes(status) && arFelkuvert(data)) return "fel";
  return "osaker";
}

/** Det som skrivs till loggraden vid avräkningen. Bara klar och fel har en
 *  kostnad; osaker saknar kostnad_sek så att reservationen ligger kvar. */
export type ResearchAvrakning =
  | { status: "klar"; kostnad_sek: number; web_search_requests: number; tokens_in: number; tokens_out: number }
  | { status: "fel"; kostnad_sek: 0 }
  | { status: "osaker" };

export function researchAvrakning(status: number | null, data: unknown, snapshot: PrisSnapshot): ResearchAvrakning {
  const utfall = researchUtfall(status, data);
  if (utfall === "fel") return { status: "fel", kostnad_sek: 0 };
  if (utfall === "osaker") return { status: "osaker" };
  const usage = (data as { usage: ResearchUsage }).usage;
  return {
    status: "klar", kostnad_sek: researchCostSek(usage, snapshot), web_search_requests: webSearchRequests(usage),
    tokens_in: (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0),
    tokens_out: usage.output_tokens ?? 0,
  };
}

export function containsSecret(value: unknown): boolean {
  const text = JSON.stringify(value);
  return HEMLIGHETER.some((re) => re.test(text));
}

/** Priset som gäller i dag (vyn zeus_model_prices_idag). Allt utom provider,
 *  model och tier kan saknas. */
export type Price = {
  provider: string; model: string; tier?: string; aktiv?: boolean;
  sek_per_mtok_in: number | string | null; sek_per_mtok_out: number | string | null;
  sek_per_mtok_cache_las?: number | string | null; sek_per_mtok_cache_skriv?: number | string | null;
  lang_kontext_troskel?: number | null; lang_kontext_faktor?: number | string | null;
  giltig_fran?: string | null;
};

const num = (v: unknown): number | null => (v === null || v === undefined || v === "" ? null : Number(v));

/** Faktor för långt underlag (t.ex. Haiku 5.5: 5x över 100 000 tokens, 0.8). */
function longContextFactor(inTokens: number, p: Price): number {
  const t = num(p.lang_kontext_troskel), f = num(p.lang_kontext_faktor);
  return t !== null && f !== null && inTokens > t ? f : 1;
}

/** Övre gräns för vad anropet kan kosta: varje tecken räknas som en
 *  tredjedels token (fler än i verkligheten) och hela max_tokens som svar. */
export function estimateCostSek(request: Record<string, unknown>, maxTokens: number, p: Price): number {
  const inTokens = Math.ceil(JSON.stringify(request).length / 3);
  const cost = (inTokens * Number(p.sek_per_mtok_in) + maxTokens * Number(p.sek_per_mtok_out)) / 1e6 *
    longContextFactor(inTokens, p);
  return Math.max(Math.round(cost * 10000) / 10000, 0.0001);
}

export type Usage = {
  input_tokens: number; output_tokens: number;
  cache_read_input_tokens?: number; cache_creation_input_tokens?: number;
};

export type ProviderCounterMode = "per_call" | "cumulative";
export type ProviderUsageCheckpoint = { session_id: string | null; counters: Usage };
export type ProviderUsageError = "usage_missing" | "session_missing" | "session_mismatch" | "usage_regressed";
export type ProviderUsageResult =
  | { ok: true; usage: Usage; checkpoint: ProviderUsageCheckpoint }
  | { ok: false; error: ProviderUsageError };

const PROVIDER_SESSION = /^[A-Za-z0-9._:-]{1,256}$/;
const USAGE_FIELDS = ["input_tokens", "output_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"] as const;

function strictUsage(value: unknown): Usage | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  const raw = value as Record<string, unknown>;
  if (!(Number.isSafeInteger(raw.input_tokens) && (raw.input_tokens as number) >= 0 &&
        Number.isSafeInteger(raw.output_tokens) && (raw.output_tokens as number) >= 0)) return null;
  for (const key of ["cache_read_input_tokens", "cache_creation_input_tokens"] as const) {
    if (raw[key] !== undefined && !(Number.isSafeInteger(raw[key]) && (raw[key] as number) >= 0)) return null;
  }
  return {
    input_tokens: raw.input_tokens as number,
    output_tokens: raw.output_tokens as number,
    ...(raw.cache_read_input_tokens !== undefined
      ? { cache_read_input_tokens: raw.cache_read_input_tokens as number } : {}),
    ...(raw.cache_creation_input_tokens !== undefined
      ? { cache_creation_input_tokens: raw.cache_creation_input_tokens as number } : {}),
  };
}

/** Normalize a provider turn without trusting its counter semantics.
 *
 * Stateless/current adapters use `per_call`. A future stateful adapter may use
 * `cumulative`, but then the provider must return a stable session id and the
 * previous verified checkpoint. Missing/wrong sessions and decreasing
 * counters fail closed, so a malformed resume can never understate cost. */
export function normalizeProviderUsage(
  value: unknown,
  mode: ProviderCounterMode,
  sessionId: unknown = null,
  previous: ProviderUsageCheckpoint | null = null,
): ProviderUsageResult {
  const current = strictUsage(value);
  if (!current) return { ok: false, error: "usage_missing" };

  const session = sessionId === null || sessionId === undefined ? null
    : typeof sessionId === "string" && PROVIDER_SESSION.test(sessionId) ? sessionId : "";
  if (session === "") return { ok: false, error: "session_mismatch" };

  let prior: Usage | null = null;
  if (previous) {
    prior = strictUsage(previous.counters);
    if (!prior) return { ok: false, error: "usage_missing" };
    if (!previous.session_id || !session) return { ok: false, error: "session_missing" };
    if (previous.session_id !== session) return { ok: false, error: "session_mismatch" };
  } else if (mode === "cumulative" && !session) {
    return { ok: false, error: "session_missing" };
  }

  if (mode === "per_call" || !prior) {
    return { ok: true, usage: current, checkpoint: { session_id: session, counters: current } };
  }

  const delta: Record<string, number> = {};
  for (const field of USAGE_FIELDS) {
    const before = prior[field] ?? 0;
    const after = current[field] ?? 0;
    if (after < before) return { ok: false, error: "usage_regressed" };
    if (field === "input_tokens" || field === "output_tokens" || current[field] !== undefined || prior[field] !== undefined) {
      delta[field] = after - before;
    }
  }
  return {
    ok: true,
    usage: delta as Usage,
    checkpoint: { session_id: session, counters: current },
  };
}

/** Verklig kostnad med priskatalogens cachepriser. Saknas ett cachepris
 *  räknas de tokens till fullt inpris (övre gräns). */
export function actualCostSek(u: Usage, p: Price): number {
  const pin = Number(p.sek_per_mtok_in), pout = Number(p.sek_per_mtok_out);
  const read = num(p.sek_per_mtok_cache_las) ?? pin, write = num(p.sek_per_mtok_cache_skriv) ?? pin;
  const cr = u.cache_read_input_tokens ?? 0, cw = u.cache_creation_input_tokens ?? 0;
  const factor = longContextFactor(u.input_tokens + cr + cw, p);
  const cost = (u.input_tokens * pin + cr * read + cw * write + u.output_tokens * pout) / 1e6 * factor;
  return Math.round(cost * 10000) / 10000;
}

/** 129: cachetokens till loggraden. Bara de som leverantören rapporterade; inget gissas. */
export function cacheFields(u: Usage): { cache_las_tokens?: number; cache_skriv_tokens?: number } {
  const tal = (v: unknown) => (typeof v === "number" && Number.isFinite(v) && v >= 0 ? Math.round(v) : undefined);
  const las = tal(u.cache_read_input_tokens), skriv = tal(u.cache_creation_input_tokens);
  return { ...(las !== undefined ? { cache_las_tokens: las } : {}), ...(skriv !== undefined ? { cache_skriv_tokens: skriv } : {}) };
}

export type Route = { ordning: number; provider: string; model: string; verktyg?: string[]; topp?: boolean; kritiskPlats?: number };
export type Lock = { provider: string; model: string };

/** Steg 3 (187/188): en byggorder bär Zeus modellval och växeln följer det. Under bygget
 *  (status byggs) gäller byggarens val för kodklasserna, under granskningen (granskas)
 *  granskarens för granska. Ordern hittas på uppdraget; utan order eller val gäller
 *  arbetsytans lås och routningen som förut. */
export type Byggorder = {
  status: string; bygg_leverantor: string | null; bygg_modell: string | null;
  granskare_leverantor: string | null; granskare_modell: string | null;
};
export function orderLock(orders: Byggorder[] | null, klass: string): Lock | null {
  for (const o of orders ?? []) {
    if ((klass === "koda-liten" || klass === "koda-stor") && o.status === "byggs" && o.bygg_leverantor && o.bygg_modell) {
      return { provider: o.bygg_leverantor, model: o.bygg_modell };
    }
    if (klass === "granska" && o.status === "granskas" && o.granskare_leverantor && o.granskare_modell) {
      return { provider: o.granskare_leverantor, model: o.granskare_modell };
    }
  }
  return null;
}

/** 261: en utredning av ett tekniskt ärende är låst till den modell som databasen valde (zeus_utredning, en annan
 *  leverantör än de inblandade). Låset gäller före orderns och arbetsytans; databasens grind
 *  (zeus_vaxel_zz_utredning_guard) nekar en annan modell och en reservation över utredningens tak. */
export type Utredning = { leverantor: string | null; modell: string | null };
export function utredningLock(rows: Utredning[] | null): Lock | null {
  const u = (rows ?? []).find((x) => x.leverantor && x.modell);
  return u ? { provider: u.leverantor!, model: u.modell! } : null;
}

/** Gäller toppmodellerna? Vid kritisk uppgift eller efter tröskeln för
 *  underkännanden (inställningen kaskad.underkannanden_fore_topp). */
export function useTopp(req: Pick<VaxelRequest, "kritisk" | "underkannanden">, threshold: number): boolean {
  return req.kritisk === true || (req.underkannanden ?? 0) >= threshold;
}

/** Tobias 2026-12-27 ("Nej, Zeus skall använda Fable!"): kritisk planering (klass skriva, kritisk: byggplan, omplanering
 *  och projektledare) går till den här modellen först, även vid omförsök. Toppklassen är reserv i fast ordning.
 *  Modellen står inte i zeus_routing, så att inget annat arbete kan välja den. Utan aktivt pris i databasen (före
 *  migration 519, eller när priset stängs av) hoppas den över och toppklassen svarar. Utredningar är låsta av databasen. */
export const PLANERINGSMODELL = { provider: "anthropic", model: "claude-fable-5-2" } as const;

export function kritiskSkriva(a: { klass: string; kritisk?: boolean }): boolean {
  return a.klass === "skriva" && a.kritisk === true;
}

/** Är vägen planeringsmodellen i skriva? Då ska toppklassen ta över även när modellen avböjer (stop_reason refusal i ett
 *  HTTP 200) eller nekar anropet (HTTP 400, 404 eller 422, till exempel om kontot saknar modellens krav på datalagring).
 *  Annars stannar planen varje gång, eftersom omförsöket går till samma modell. Andra Anthropicvägar är oförändrade. */
export function planeringsvag(klass: string, r: Pick<Route, "provider" | "model">): boolean {
  return klass === "skriva" && r.provider === PLANERINGSMODELL.provider && r.model === PLANERINGSMODELL.model;
}

/** Kontrollprovet efter ett fel får gälla en väg i klassens routning eller planeringsmodellen i skriva (samma regel som
 *  zeus_modellanslutning_prov_tillaten, 519). Annars kunde ett enda fel stänga planeringsmodellen för gott. */
export function kontrollprovTillaten(klass: string, r: Pick<Route, "provider" | "model">, routes: Route[]): boolean {
  return routes.some((x) => x.provider === r.provider && x.model === r.model) ||
    planeringsvag(klass, r);
}

/** 20/12 (Tobias beslutskort "Ja, bygg rättningen"): rättningen av ett underkänt produktförslag (433) går till
 *  toppklassen med fast plats, som kritisk skriva. Utan fast plats gick en verifierad billig skriva-modell före
 *  toppmodellerna, som saknade färskt kvitto (724fca61: tre försök på samma billiga modell trots underkannanden).
 *  Gäller bara klass skriva och bara när upptrappningen redan gäller (topp); andra anrop påverkas inte. */
export function forslagOmtagFastPlats(a: { klass: string; forslag_omtag?: boolean; topp: boolean }): boolean {
  return a.topp && a.klass === "skriva" && a.forslag_omtag === true;
}

/** Toppvägarna med fast plats (kritiskPlats), som rangordningen följer före verifierad-först (selection.ts rank).
 *  Annars kunde en verifierad billig skriva-modell gå före en toppmodell som saknar färskt kvitto. planering lägger
 *  planeringsmodellen först; fastPlats (förslagsrättningen) ger bara toppklassen. Andra anrop får toppvägarna
 *  oförändrade. */
export function kritiskSkrivaToppar(toppar: Route[], a: { planering: boolean; fastPlats: boolean }): Route[] {
  if (!a.planering && !a.fastPlats) return toppar;
  const sorterade = [...toppar].sort((x, y) => x.ordning - y.ordning);
  const lista: Route[] = a.planering
    ? [{ ordning: 0, ...PLANERINGSMODELL },
      ...sorterade.filter((t) => !(t.provider === PLANERINGSMODELL.provider && t.model === PLANERINGSMODELL.model))]
    : sorterade;
  return lista.map((r, i) => ({ ...r, kritiskPlats: i }));
}

/** Ordningen modellerna prövas i (0.8, 0.9). Ett lås för arbetsytan gäller
 *  ensamt. Annars tabellens ordning, billigast först; efter ett underkännande
 *  börjar växeln ett steg längre ned (kaskad). */
export function planRoutes(routes: Route[], lock: Lock | null, underkannanden: number, topp: boolean): Route[] {
  if (lock) return [{ ordning: 1, provider: lock.provider, model: lock.model }];
  const sorted = [...routes].sort((a, b) => a.ordning - b.ordning);
  if (topp || sorted.length === 0) return sorted;
  return sorted.slice(Math.min(Math.max(underkannanden, 0), sorted.length - 1));
}

/** 101: upptrappningen. Toppmodellerna först; går ingen av dem att använda
 *  (inte tillåten, saknar nyckel eller pris, svarar inte, eller budgeten räcker
 *  inte) fortsätter anropet med klassens egna modeller, ett steg längre ned per
 *  underkännande, som utan upptrappning. Ett lås gäller ensamt som förut. */
export function planEscalation(topRoutes: Route[], classRoutes: Route[], lock: Lock | null,
                               underkannanden: number, topp: boolean): Route[] {
  if (lock || !topp) return planRoutes(classRoutes, lock, underkannanden, false);
  const toppar = planRoutes(topRoutes, null, underkannanden, true).map((r) => ({ ...r, topp: true }));
  const egna = planRoutes(classRoutes, null, underkannanden, false)
    .filter((r) => !toppar.some((t) => t.provider === r.provider && t.model === r.model));
  return [...toppar, ...egna];
}

// ------------------------------------------------------------------ stor kontext (223, lucka 3)

/** Den enda leverantören i klassen las-stor (Tobias 2026-11-05): ingen reserv, källkoden lämnar aldrig EU. */
export const LAS_STOR_LEVERANTOR = "gemini_vertex_eu";
/** Kodens standardvärde om vaxel.stor_kontext_tokens saknas i databasen. */
export const STOR_KONTEXT_STANDARD = 100000;

/** Antal tecken text i ett systemfält eller ett meddelande: strängar, fälten text och content i block (även
 *  inuti tool_result), textdokument (source.type text, fältet data) och verktygsanropens input. Bilder och
 *  andra binära källor räknas inte. */
function textTecken(v: unknown): number {
  if (typeof v === "string") return v.length;
  if (Array.isArray(v)) return v.reduce((s: number, x) => s + textTecken(x), 0);
  if (v && typeof v === "object") {
    const o = v as Record<string, unknown>;
    const kalla = o.source as Record<string, unknown> | undefined;
    const dokument = kalla && typeof kalla === "object" && kalla.type === "text" ? textTecken(kalla.data) : 0;
    const input = o.input !== undefined ? JSON.stringify(o.input).length : 0;
    return textTecken(o.text) + textTecken(o.content) + dokument + input;
  }
  return 0;
}

/** Uppskattad inmatning i tokens: all text i system, messages och verktygsdefinitionerna (tools), fyra tecken
 *  per token, avrundat uppåt. Samma regel som uppskattaTokens() i _shared/uppdrag.ts. */
export function estimateInputTokens(request: Record<string, unknown>): number {
  const verktyg = request.tools !== undefined ? JSON.stringify(request.tools).length : 0;
  return Math.ceil((textTecken(request.system) + textTecken(request.messages) + verktyg) / 4);
}

/** Klassen anropet körs i. Ett sammanfatta-anrop (läsuppdraget) med minst tröskelns uppskattade tokens går
 *  till las-stor. Alla andra klasser är oförändrade: ett bygguppdrag byter aldrig klass på grund av storlek,
 *  och las-stor förblir las-stor. */
export function stortKontextKlass(klass: string, tokens: number, troskel: number): string {
  return klass === "sammanfatta" && tokens >= troskel ? "las-stor" : klass;
}

/** Bara Vertex AI i EU för las-stor, vad routningen eller ett lås än säger. */
export function lasStorRoutes(routes: Route[]): Route[] {
  return routes.filter((r) => r.provider === LAS_STOR_LEVERANTOR);
}

/** Planlås (#1054): begränsa kandidaterna till angivna modellfamiljer (provider-id).
 *  Saknas listan eller är den null: ingen begränsning (andra klasser opåverkade).
 *  Finns listan: bara matchande rader behålls; övriga returneras som hoppade.
 *  Tom behållen lista betyder ingen kandidat — anroparen får ett tydligt fel, aldrig tyst fallback. */
export function filterLasFamiljer(
  routes: Route[],
  lasFamiljer: string[] | null | undefined,
): { kept: Route[]; hoppade: Route[] } {
  if (lasFamiljer == null) return { kept: routes, hoppade: [] };
  const allow = new Set(lasFamiljer);
  const kept: Route[] = [];
  const hoppade: Route[] = [];
  for (const r of routes) (allow.has(r.provider) ? kept : hoppade).push(r);
  return { kept, hoppade };
}

/** Text ur content-block eller sträng (Anthropic/OpenAI-form). */
export function contentText(content: unknown): string {
  if (typeof content === "string") return content;
  if (!Array.isArray(content)) return "";
  const parts: string[] = [];
  for (const b of content) {
    if (!b || typeof b !== "object") continue;
    const o = b as Record<string, unknown>;
    if (typeof o.text === "string") parts.push(o.text);
  }
  return parts.join("\n");
}

/** Tolka första fenced ```json```-blocket. Omärkt ``` … ``` eller ```python räknas som saknat
 *  JSON-block (striktare medvetet: strukturerade klasser kräver språk-taggen `json`).
 *  Objekt eller array krävs. Felsträngarna är fasta och får inte innehålla svarstext. */
export function extractJsonBlock(text: string): { ok: true; value: unknown } | { ok: false; fel: string } {
  const m = text.match(/```json\b\s*([\s\S]*?)```/i);
  if (!m) return { ok: false, fel: "saknar JSON-block" };
  try {
    const v = JSON.parse(m[1].trim());
    if (v === null || typeof v !== "object") return { ok: false, fel: "JSON-blocket är inte ett objekt" };
    return { ok: true, value: v };
  } catch {
    return { ok: false, fel: "JSON-blocket går inte att tolka" };
  }
}

/** Smal auto: prompten ber om ett ```json-svar.
 *  Inbäddade exempel (```json följt av { eller [ … ```) räknas bort först, så en
 *  instruktion som bara visar ett exempel direkt efter/kring ett json-block inte tänder auto.
 *  Ordgräns efter `json` så ```jsonc inte träffar. Kvarvarande ```json\b är instruktion
 *  (t.ex. «mellan ```json och ```»). */
export function promptBerOmJsonBlock(text: string): boolean {
  const utanExempel = text.replace(/```json\b\s*[{\[][\s\S]*?```/gi, "");
  return /```json\b/i.test(utanExempel);
}

/** Prompttext (system + messages) utan att mutera anropet. */
export function promptBlob(request: Record<string, unknown>): string {
  let blob = "";
  if (typeof request.system === "string") blob += request.system;
  else if (Array.isArray(request.system)) blob += contentText(request.system);
  if (Array.isArray(request.messages)) {
    for (const msg of request.messages) {
      if (msg && typeof msg === "object" && "content" in (msg as object)) {
        blob += "\n" + contentText((msg as { content: unknown }).content);
      }
    }
  }
  return blob;
}

/** true om anropet kräver ett tolkbart ```json```-block i svaret.
 *  Bara när anroparen uttryckligen sätter kraver_json_block=true. Ingen automatik: den läste
 *  promptens text och tändes 2026-11-27 både för agentloopen (svar som tool_use) och för
 *  verifieringen (prompten citerar planens formatinstruktion), och fällde alla modeller.
 *  Planens form prövas av databasens mottagare. typat_beslut har egen väg. */
export function anropKraverJsonBlock(b: Pick<VaxelRequest, "kraver_json_block" | "klass" | "request">): boolean {
  if (b.klass === "typat_beslut") return false;
  return b.kraver_json_block === true;
}

/** Felväg för strukturerat svar. status är alltid "fel" (aldrig "klar") och nasta är
 *  "fortsatt" (nästa kandidat) utom las-stor och kontrollprov, som avbryter. */
export type StruktureratSvarBeslut =
  | { krav: false }
  | { krav: true; ok: true }
  | {
    krav: true;
    ok: false;
    status: "fel";
    fel: string;
    orsak: "ogiltigt_strukturerat_svar";
    nasta: "fortsatt" | "avbryt";
  };

export function struktureratSvarBeslut(args: {
  kraver: boolean;
  text: string;
  lasStor: boolean;
  kontrollprov: boolean;
}): StruktureratSvarBeslut {
  if (!args.kraver) return { krav: false };
  const form = extractJsonBlock(args.text);
  if (form.ok) return { krav: true, ok: true };
  return {
    krav: true,
    ok: false,
    status: "fel",
    fel: `ogiltigt strukturerat svar: ${form.fel}`,
    orsak: "ogiltigt_strukturerat_svar",
    nasta: args.lasStor || args.kontrollprov ? "avbryt" : "fortsatt",
  };
}

/** 101: en reservation som budgeten stoppar för en toppmodell prövar nästa,
 *  billigare modell; för klassens egna modeller är budgetspärren svaret. */
export function budgetSkip(fel: Fel, route: Route): string | null {
  return fel === "budget_sparr" && route.topp ? "budgeten räcker inte för toppmodellen" : null;
}

/** Varför en modell hoppas över (0.8), eller null om den kan anropas.
 *  Arbetsytans lista över tillåtna leverantörer prövas först: valregeln går
 *  aldrig före den (0.9). */
export function skipReason(route: Route, allowed: string[], activeProviders: string[], price: Price | undefined): string | null {
  if (!allowed.includes(route.provider)) return "leverantören är inte tillåten i arbetsytan";
  if (!activeProviders.includes(route.provider)) return "leverantören är avstängd";
  if (price?.tier === "abonnemang") return "abonnemangsagent; körs av exekveraren, inte av växeln";
  if (!IMPLEMENTERADE.includes(route.provider)) return "växeln saknar kod för leverantören än";
  if (!price || price.aktiv === false || num(price.sek_per_mtok_in) === null || num(price.sek_per_mtok_out) === null) {
    return "modellen saknar aktivt pris";
  }
  return null;
}

/** Ett steg i kaskaden: skipReason. Ingen personuppgiftsspärr (228, Tobias 2026-11-05) och ingen kunddataspärr
 *  (241, Tobias 2026-11-06: "jag säger att deepseek och xiao är okey att hantera det hela ändå, så inga
 *  begränsningar"): DeepSeek och MiMo prövas som alla andra leverantörer, mot anropets arbetsyta.
 *  null betyder att modellen kan anropas. Gäller varje steg: förstahand, reserv, toppmodeller och orderlås. */
export function kaskadSkip(route: Route, allowed: string[], aktiva: { id: string }[], price: Price | undefined): string | null {
  return skipReason(route, allowed, aktiva.map((p) => p.id), price);
}

/** Ett heltal ur zeus_installningar, eller kodens standardvärde om raden saknas. */
export function settingInt(settings: Record<string, unknown>, key: string, standard: number): number {
  const v = Number(settings[key]);
  return Number.isFinite(v) ? v : standard;
}

export type Skipped = { provider: string; model: string; orsak: string };

/** Fast lista över hopporsaker (M1). Loggens fel-fält för status=hoppad ska vara en av dessa. */
export const HOPP_ORSAKER = ["verktyg", "format", "policy", "anslutning", "kvot"] as const;
export type HoppOrsak = typeof HOPP_ORSAKER[number];

export function arKandHoppOrsak(s: string): s is HoppOrsak {
  return (HOPP_ORSAKER as readonly string[]).includes(s);
}

/** Mappar fri hopptext till en kod ur HOPP_ORSAKER. Okänd text blir policy (säker restklass). */
export function hoppOrsakKod(text: string): HoppOrsak {
  const t = String(text || "").toLowerCase();
  // kvot: saldo/krediter (sv+en), budgettak, takträns — "credit" ensamt missar "krediter"
  if (/\bkvot\b|quota|saldo|billing|kredit|credit|taktgrans|budgeten räcker|insufficient/.test(t)) return "kvot";
  // anslutning: connection_unavailable (assessment.reason) + nätverks-/transportfel
  if (/anslut|connection|timeout|nätverk|network|econn|fetch failed|överbelast|529|eai_again|tillgänglighetsbeslut|kunde inte anropas/.test(t)) {
    return "anslutning";
  }
  if (/verktyg|tool_choice|serververktyg|chat completions|responses-väg|responses api|openai_responses_item/.test(t)) {
    return "verktyg";
  }
  // format: bara anrops-/svarformat — inte "har fel format" i nyckeltext (→ policy)
  if (/output_config|innehållet |systemprompt|stöds inte i openai|annat än text|openai-format|formatet\b/.test(t)) {
    return "format";
  }
  return "policy";
}


/** Databasens spärrar (triggers) blir kontraktets felkoder. */
export function mapDbError(message: string): Fel {
  if (/^zeus_redan_kort:/.test(message)) return "redan_kort";
  if (/^zeus_v5_prisbevis_saknas:/.test(message)) return "ingen_modell";
  if (/budget_spärr/.test(message)) return "budget_sparr";
  // 146: researchens spärrar (C1 §7.2d).
  if (/research otillgänglig|research är spärrad/.test(message)) return "ingen_modell";
  if (/osäkert researchanrop/.test(message)) return "redan_kort";
  if (/research kräver|webbsökning finns bara/.test(message)) return "ogiltigt_anrop";
  if (/isolering/.test(message)) return "isolering";
  if (/låst/.test(message)) return "modell_last";
  if (/zeus_vaxel_log_idempotency|duplicate key/.test(message)) return "redan_kort";
  if (/okänd arbetsyta|är pausad|är arkiverad|inte tillåten|är avstängd/.test(message)) return "workspace_ej_tillaten";
  if (/ingen aktiv nyckel/.test(message)) return "ingen_nyckel";
  return "internt_fel";
}

/** Ska nästa modell i ordningen prövas? När leverantören inte svarar, är
 *  överbelastad eller inte kan ta emot anropet (slut på krediter, avvisad
 *  nyckel, se providerUnavailable). Ett felaktigt anrop blir inte bättre av en
 *  annan modell; ett översatt anrop som leverantören avvisar är ett annat fall
 *  (avvisatOversattAnrop). */
export function shouldFallBack(status: number | null, data?: unknown): boolean {
  return status === null || status === 429 || status === 529 || status >= 500 || providerUnavailable(status, data) !== null;
}

/** Avvisade leverantören ett översatt anrop (HTTP 400, 404 eller 422)? Då prövas nästa modell, som när översättningen
 *  själv hoppar över modellen med en orsak. Kontraktets anrop är redan prövat (validateRequest); det leverantören
 *  avvisade är kroppen växeln byggde åt den, och den passar modellen men inte nödvändigtvis anropet (OpenAI 2026-11-07:
 *  gpt-6.1-sol nekar verktyg i Chat Completions med HTTP 400). Ett anrop i Anthropics eget format översätts inte, och
 *  där gäller som förut att ett felaktigt anrop inte blir bättre av en annan modell. Nyckeln rörs inte: felet gäller
 *  modellen och anropet, inte leverantören, och loggraden (status fel med HTTP-koden) är markeringen. */
export function avvisatOversattAnrop(status: number | null, oversatt: boolean): boolean {
  return oversatt && (status === 400 || status === 404 || status === 422);
}

export type Otillganglig = "saldo_slut" | "fel_nyckel";

const SALDO = /credit balance|insufficient[_ ]?(quota|credit|funds|balance)|billing|payment required|out of credits|quota exceeded for (billing|account)/i;

/** Säger svaret att leverantören inte kan ta emot anrop alls just nu (Tobias
 *  2026-10-18: växeln går bara på leverantörer som är tillgängliga)? Slut på
 *  krediter blir saldo_slut och en avvisad nyckel fel_nyckel, samma status som
 *  nyckelkontrollen sätter. Annars null. Svarstexten läses bara för att känna
 *  igen saldofel; den sparas inte. */
export function providerUnavailable(status: number | null, data?: unknown): Otillganglig | null {
  if (status === null) return null;
  if (status === 402) return "saldo_slut";
  if (status === 401 || status === 403) return "fel_nyckel";
  if (status === 400 || status === 429) {
    const e = (data as { error?: { type?: unknown; code?: unknown; message?: unknown; status?: unknown } } | undefined)?.error;
    const text = [e?.type, e?.code, e?.message, e?.status].filter((x) => typeof x === "string").join(" ");
    if (SALDO.test(text)) return "saldo_slut";
  }
  return null;
}

export type Nyckelstatus = { id: string; kind: string; status: string | null; senast_kontrollerad: string | null; nyckel_satt_den?: string | null };

/** Hoppa över en leverantör vars senaste nyckel saknar krediter eller
 *  avvisades, tills vilotiden (vaxel.otillganglig_minuter) har gått. Därefter
 *  prövas den igen, så att påfyllda krediter tas i bruk utan handpåläggning;
 *  nyckelkontrollens "Kontrollera igen" släpper den direkt. Okänd status
 *  räknas som tillgänglig: bara ett känt fel stänger. */
export function keySkipReason(key: Nyckelstatus | undefined, now: Date, viloMinuter: number): string | null {
  if (!key || (key.status !== "saldo_slut" && key.status !== "fel_nyckel")) return null;
  const sedan = key.senast_kontrollerad ? Date.parse(key.senast_kontrollerad) : NaN;
  if (Number.isFinite(sedan) && now.getTime() - sedan >= viloMinuter * 60_000) return null;
  return key.status === "saldo_slut"
    ? `${key.kind} saknar krediter; prövas igen efter ${viloMinuter} min eller vid Kontrollera igen`
    : `${key.kind} avvisade nyckeln; prövas igen efter ${viloMinuter} min eller vid Kontrollera igen`;
}

export function errorBody(fel: Fel, meddelande: string, trace_id: string | null = null, anrop_id: string | null = null,
                          hoppade?: Skipped[]) {
  return {
    contract_version: CONTRACT_VERSION, fel, meddelande: meddelande.slice(0, 500), trace_id, anrop_id,
    ...(hoppade && hoppade.length ? { hoppade } : {}),
  };
}

export function errorStatus(fel: Fel): number {
  return FEL_HTTP[fel];
}

export function responseBody(args: {
  anrop_id: string; req: VaxelRequest; provider: string; model: string; steg: number; topp: boolean;
  content: unknown[]; stop_reason: string | null; usage: Usage; kostnad_sek: number; hoppade: Skipped[];
  beslut?: Record<string, string>;
}) {
  const u = args.usage;
  return {
    contract_version: CONTRACT_VERSION,
    anrop_id: args.anrop_id,
    trace_id: args.req.trace_id,
    workspace: args.req.workspace,
    klass: args.req.klass,
    provider: args.provider,
    model: args.model,
    steg: args.steg,
    topp: args.topp,
    content: args.content,
    stop_reason: args.stop_reason,
    usage: {
      input_tokens: u.input_tokens ?? 0,
      output_tokens: u.output_tokens ?? 0,
      ...(u.cache_read_input_tokens != null ? { cache_read_input_tokens: u.cache_read_input_tokens } : {}),
      ...(u.cache_creation_input_tokens != null ? { cache_creation_input_tokens: u.cache_creation_input_tokens } : {}),
    },
    kostnad_sek: args.kostnad_sek,
    hoppade: args.hoppade,
    // 247: klassen typat_beslut. Bara det validerade beslutet; inget annat ur Jevs svar skickas vidare.
    ...(args.beslut ? { beslut: args.beslut } : {}),
  };
}

/** Läser ett rollpåstående ur en JWT utan att verifiera signaturen.
 *  Endast för diagnostik och tester; får aldrig användas för behörighetsbeslut. */
export function callerRole(authHeader: string | null): string | null {
  const token = (authHeader ?? "").replace(/^Bearer\s+/i, "");
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  try {
    const json = atob(parts[1].replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(parts[1].length / 4) * 4, "="));
    return JSON.parse(json).role ?? null;
  } catch {
    return null;
  }
}

function constantTimeEqual(left: string, right: string): boolean {
  const length = Math.max(left.length, right.length);
  let difference = left.length ^ right.length;
  for (let i = 0; i < length; i++) {
    difference |= (left.charCodeAt(i) || 0) ^ (right.charCodeAt(i) || 0);
  }
  return difference === 0;
}

/** Server-till-server-anrop får använda antingen exakt registrerad service_role-nyckel eller
 * en av projektets registrerade sb_secret-nycklar. Funktionskoden verifierar
 * nyckeln exakt och hindrar publishable och okända nycklar. */
export function serviceRoleCaller(
  authHeader: string | null,
  apiKeyHeader: string | null,
  secretKeysJson: string | null,
  serviceRoleKey: string | null,
): boolean {
  const bearer = authHeader?.match(/^Bearer\s+(.+)$/i)?.[1] ?? null;
  if (bearer && serviceRoleKey && constantTimeEqual(bearer, serviceRoleKey)) return true;
  if (!(apiKeyHeader ?? "").startsWith("sb_secret_") || !secretKeysJson) return false;
  try {
    const keys = JSON.parse(secretKeysJson);
    if (typeof keys !== "object" || keys === null || Array.isArray(keys)) return false;
    return Object.values(keys).some((candidate) =>
      typeof candidate === "string" &&
      candidate.startsWith("sb_secret_") &&
      constantTimeEqual(apiKeyHeader!, candidate)
    );
  } catch {
    return false;
  }
}

// ================================================================ OpenAI-formatet (Mistral, Moonshot, DeepSeek, MiMo, OpenAI, Gemini)

// Kontraktets anrop och svar har Anthropics format (contracts/vaxel/). En
// leverantör med api openai_chat får anropet översatt hit och svaret
// tillbaka, så att exekveraren alltid ser samma format. Det som inte går att
// översätta (bilder, serververktyg, output_config) gör att modellen hoppas
// över med en orsak; det blir inte bättre av att skickas ändå.

/** Standardadressen för leverantörer i OpenAI-format. Mistral följer
 *  inställningen leverantor.mistral.bas_url (EU-endpointen, ADR-001). */
export const OPENAI_BAS: Record<string, string> = {
  mistral: "https://api.eu.mistral.ai/v1",
  moonshot: "https://api.moonshot.ai/v1",
  // 225: DeepSeeks OpenAI-format ligger på roten (api-docs.deepseek.com), MiMo på /v1 (mimo.mi.com).
  deepseek: "https://api.deepseek.com",
  xiaomi_mimo: "https://api.xiaomimimo.com/v1",
  // 244: OpenAI Chat Completions och Googles OpenAI-kompatibla Gemini-endpoint (AI Studio).
  openai: "https://api.openai.com/v1",
  gemini_aistudio: "https://generativelanguage.googleapis.com/v1beta/openai",
};

/** Leverantörer vars nyckel bara får gå till den fasta, officiella adressen i OPENAI_BAS. En inställning
 *  leverantor.<id>.bas_url läses inte för dem, så databasen kan aldrig styra om nyckeln till en annan värd. */
export const OPENAI_FAST_ADRESS = ["moonshot", "openai", "gemini_aistudio"];

/** 244: Gemini-modellerna (Vertex AI och AI Studio) i OpenAI-format. Gemini 3 kräver en tankesignatur på det första
 *  verktygsanropet i varje assistentsteg som skickas tillbaka; kontraktets format bär ingen, så Googles dokumenterade
 *  ersättningsvärde skickas (se toOpenAIChat). */
export const GEMINI_OPENAI = ["gemini_vertex_eu", "gemini_aistudio"];
export const GEMINI_SIGNATUR_ERSATTNING = "skip_thought_signature_validator";

/** 244: rubrikerna till leverantören i OpenAI-format. Alla, även AI Studio, tar nyckeln som Bearer: Googles
 *  OpenAI-kompatibla endpoint dokumenterar bara Authorization: Bearer (aistudio.google.com/docs/openai). Nyckeln
 *  skickas aldrig i adressen, så att den inte hamnar i loggar. Vertex AI får en åtkomsttoken som Bearer. */
export function openAIHeaders(_provider: string, key: string): Record<string, string> {
  return { Authorization: `Bearer ${key}`, "content-type": "application/json" };
}

/** 225: leverantörens egna adresser. Nyckeln får bara lämna funktionen dit, även om inställningen
 *  leverantor.<id>.bas_url ändras (databasen prövar samma mönster, men koden litar inte på den ensam). */
export const OPENAI_EGNA_ADRESSER: Record<string, RegExp> = {
  deepseek: /^https:\/\/api\.deepseek\.com(\/v1)?$/,
  xiaomi_mimo: /^https:\/\/api\.xiaomimimo\.com\/v1$/,
};

/** 225: MiMo tar taket på svaret som max_completion_tokens (mimo.mi.com, Chat Completions). 244: OpenAI likaså
 *  (max_tokens är avvecklat i Chat Completions och fungerar inte med resonerande modeller). */
const MAX_COMPLETION_TOKENS = ["xiaomi_mimo", "openai"];

/** OpenAI-modeller som får verktyg (function calling) i Chat Completions, och den reasoning_effort som krävs då.
 *  OpenAI:s modellsidor (developers.openai.com/api/docs/models, 2026-11-07): gpt-6-luna tar verktyg i Chat Completions
 *  bara med reasoning_effort none; gpt-6.1-sol, gpt-6-astra och gpt-6.1-terra kräver Responses API för verktyg och
 *  nekar dem i Chat Completions med HTTP 400 invalid_request_error (växeln v19, 2026-11-07). För de modellerna
 *  används toOpenAIResponses /v1/responses (steg 3a / spår 2). Andra OpenAI-modeller med verktyg hoppas över för 0 kr.
 *  Databasens zeus_utredning_verktygskompatibel i migration 266 ska ha exakt samma modellista som OPENAI_CHAT_VERKTYG;
 *  tests/test_utredning_tool_parity_266.py stoppar avvikelser i CI. Responses-listan är separat (adapter i Växeln);
 *  att ranking/hälsa räknar sol som verktygskompatibel kräver en senare migration som Claude äger. */
export const OPENAI_CHAT_VERKTYG: Record<string, string> = { "gpt-6-luna": "none" };

/** OpenAI-modeller som tar verktyg via Responses API (/v1/responses), inte Chat Completions. Ordningen är stabil
 *  för tester; innehållet speglar OpenAI:s modellsidor (sol/astra/terra). */
export const OPENAI_RESPONSES_MODELS: readonly string[] = ["gpt-6.1-sol", "gpt-6-astra", "gpt-6.1-terra"];

type Block = Record<string, unknown>;
const blocks = (c: unknown): Block[] =>
  typeof c === "string" ? [{ type: "text", text: c }] : Array.isArray(c) ? c as Block[] : [];

/** Mistral kräver verktygsanrops-id på 9 tecken (a-z, A-Z, 0-9). Andra id:n
 *  (t.ex. toolu_… från Claude) byts mot ett fast avtryck av id:t. */
export function verktygsId(id: string): string {
  if (/^[A-Za-z0-9]{9}$/.test(id)) return id;
  let h = 2166136261;
  for (const ch of id) h = Math.imul(h ^ ch.charCodeAt(0), 16777619) >>> 0;
  let h2 = h ^ 0x9e3779b9;
  for (const ch of id) h2 = Math.imul(h2 ^ ch.charCodeAt(0), 2246822519) >>> 0;
  return (h.toString(36) + h2.toString(36) + "000000000").slice(0, 9);
}

const textOf = (c: unknown): string | null => {
  const parts: string[] = [];
  for (const b of blocks(c)) {
    if (b.type !== "text") return null;
    parts.push(String(b.text ?? ""));
  }
  return parts.join("\n");
};

/** G0-körning 2 (2026-12-02): baslinjen skickar output_config.format (ett JSON-schema) och kunde därför bara gå
 *  till Anthropic; när Anthropics anslutning stod i avstämning fanns ingen kandidat alls (409 ingen_modell).
 *  Leverantörerna här tar ett strikt json_schema i OpenAI-formatet (response_format, Responses: text.format).
 *  Övriga (deepseek, moonshot, xiaomi_mimo) hoppas över som förut: de tar inte ett strikt schema. */
export const JSON_SCHEMA_LEVERANTORER = ["openai", "mistral", "gemini_aistudio", "gemini_vertex_eu"];

/** output_config i OpenAI-formatet: effort släpps, ett JSON-schema (type json_schema och ett schemaobjekt, inget
 *  annat) blir schema för en leverantör i JSON_SCHEMA_LEVERANTORER, allt annat är en orsak att hoppa över. */
export function openAIFormat(request: Record<string, unknown>, provider?: string):
  { schema: Record<string, unknown> | null } | { orsak: string } {
  const NEJ = { orsak: "output_config stöds inte i OpenAI-formatet" };
  if (!("output_config" in request) || request.output_config == null) return { schema: null };
  const oc = request.output_config;
  if (typeof oc !== "object" || Array.isArray(oc)) return NEJ;
  const rec = oc as Record<string, unknown>;
  if (Object.keys(rec).some((k) => k !== "effort" && k !== "format")) return NEJ;
  if (rec.format == null) return { schema: null };
  const f = rec.format as Record<string, unknown>;
  if (typeof f !== "object" || Array.isArray(f) || f.type !== "json_schema" ||
      Object.keys(f).some((k) => k !== "type" && k !== "schema") ||
      typeof f.schema !== "object" || f.schema === null || Array.isArray(f.schema)) return NEJ;
  if (!provider || !JSON_SCHEMA_LEVERANTORER.includes(provider)) return NEJ;
  return { schema: f.schema as Record<string, unknown> };
}

/** Kontraktets request till en kropp för POST {bas}/chat/completions, eller
 *  en orsak att hoppa över modellen. */
export function toOpenAIChat(request: Record<string, unknown>, model: string, provider?: string):
  { body: Record<string, unknown> } | { orsak: string } {
  // M2 (2026-11-20): bara effort släpps (det är en kostnadsinställning, inte ett krav på svaret). G0-körning 2
  // (2026-12-02): ett JSON-schema i output_config.format översätts för leverantörer med strikt json_schema
  // (JSON_SCHEMA_LEVERANTORER); allt annat i output_config hoppar fortfarande över modellen.
  // Ett utelämnat värde (null eller undefined) räknas som att fältet saknas (Gemini #924).
  const format = openAIFormat(request, provider);
  if ("orsak" in format) return format;
  const messages: Record<string, unknown>[] = [];
  if (request.system !== undefined) {
    const s = textOf(request.system);
    if (s === null) return { orsak: "systemprompten innehåller annat än text" };
    if (s) messages.push({ role: "system", content: s });
  }
  for (const m of request.messages as { role: string; content: unknown }[]) {
    const texts: string[] = [];
    const calls: Record<string, unknown>[] = [];
    const results: Record<string, unknown>[] = [];
    for (const b of blocks(m.content)) {
      if (b.type === "text") texts.push(String(b.text ?? ""));
      else if (b.type === "tool_use" && m.role === "assistant") {
        // 244: Gemini 3 nekar ett återskickat verktygsanrop utan tankesignatur (HTTP 400). Bara det första anropet i
        // steget bär den; ersättningsvärdet är Googles eget för historik som saknar signaturen.
        const signatur = provider && GEMINI_OPENAI.includes(provider) && calls.length === 0
          ? { extra_content: { google: { thought_signature: GEMINI_SIGNATUR_ERSATTNING } } } : {};
        calls.push({ id: verktygsId(String(b.id)), type: "function",
                     function: { name: b.name, arguments: JSON.stringify(b.input ?? {}) }, ...signatur });
      } else if (b.type === "tool_result" && m.role === "user") {
        const out = textOf(b.content ?? "");
        if (out === null) return { orsak: "ett verktygssvar innehåller annat än text" };
        results.push({ role: "tool", tool_call_id: verktygsId(String(b.tool_use_id)), content: out });
      } else {
        return { orsak: `innehållet ${String(b.type)} stöds inte i OpenAI-formatet` };
      }
    }
    messages.push(...results);
    if (texts.length || calls.length) {
      messages.push({ role: m.role, content: texts.join("\n"), ...(calls.length ? { tool_calls: calls } : {}) });
    }
  }
  // Verktyg används när anropet har verktyg, verktygshistorik eller ett tool_choice som kräver ett verktyg
  // (any eller tool). tool_choice none eller auto utan verktyg och utan historik är inte verktygsanvändning.
  const tcTyp = (request.tool_choice as { type?: unknown } | undefined)?.type;
  const verktyg = (Array.isArray(request.tools) && request.tools.length > 0) || tcTyp === "any" || tcTyp === "tool" ||
    messages.some((m) => m.role === "tool" || m.tool_calls !== undefined);
  if (provider === "openai" && verktyg && !Object.hasOwn(OPENAI_CHAT_VERKTYG, model)) {
    // Chat Completions-vägen: Responses-modeller ska gå via toOpenAIResponses (index.ts), övriga hoppas över.
    return { orsak: `${model} tar inte verktyg i Chat Completions (kräver OpenAI:s Responses API)` };
  }
  const body: Record<string, unknown> = provider && MAX_COMPLETION_TOKENS.includes(provider)
    ? { model, messages, max_completion_tokens: request.max_tokens }
    : { model, messages, max_tokens: request.max_tokens };
  if (Array.isArray(request.tools) && request.tools.length) {
    const tools: Record<string, unknown>[] = [];
    for (const t of request.tools as Block[]) {
      if (t.type !== undefined && t.type !== "custom") return { orsak: `serververktyget ${String(t.type)} stöds inte i OpenAI-formatet` };
      tools.push({ type: "function", function: { name: t.name, description: t.description ?? "", parameters: t.input_schema ?? { type: "object" } } });
    }
    body.tools = tools;
  }
  const tc = request.tool_choice as Block | undefined;
  if (tc) {
    if (tc.type === "auto") body.tool_choice = "auto";
    else if (tc.type === "any") body.tool_choice = "required";
    else if (tc.type === "none") body.tool_choice = "none";
    else if (tc.type === "tool") body.tool_choice = { type: "function", function: { name: tc.name } };
    else return { orsak: `tool_choice ${String(tc.type)} stöds inte i OpenAI-formatet` };
  }
  // OpenAI nekar tool_choice utan verktyg; none eller auto utan verktyg betyder detsamma som inget tool_choice.
  if (provider === "openai" && !verktyg) delete body.tool_choice;
  if (provider === "openai" && verktyg) body.reasoning_effort = OPENAI_CHAT_VERKTYG[model];
  if (format.schema) {
    body.response_format = { type: "json_schema", json_schema: { name: "svar", schema: format.schema, strict: true } };
  }
  return { body };
}

const STOP: Record<string, string> = { stop: "end_turn", length: "max_tokens", model_length: "max_tokens", tool_calls: "tool_use" };

/** Leverantörens svar till kontraktets content, stop_reason och usage.
 *  Cachade tokens räknas som cacheläsning (priskatalogens cachepris). 244: OpenAI rapporterar cacheskrivning
 *  (prompt_tokens_details.cache_write_tokens, en del av prompt_tokens) som räknas till cachens skrivpris. Är
 *  total_tokens större än prompt_tokens + completion_tokens (Gemini kan lämna tankens tokens utanför
 *  completion_tokens) räknas skillnaden som utdata: hellre för högt än för lågt. */
export function fromOpenAIChat(data: Record<string, unknown>): { content: Block[]; stop_reason: string | null; usage: Usage } {
  const choice = ((data.choices ?? []) as Record<string, unknown>[])[0] ?? {};
  const msg = (choice.message ?? {}) as Record<string, unknown>;
  const content: Block[] = [];
  const text = typeof msg.content === "string" ? msg.content
    : Array.isArray(msg.content) ? (msg.content as Block[]).filter((b) => b.type === "text").map((b) => String(b.text ?? "")).join("") : "";
  if (text) content.push({ type: "text", text });
  for (const c of (msg.tool_calls ?? []) as Record<string, unknown>[]) {
    const f = (c.function ?? {}) as Record<string, unknown>;
    let input: unknown = {};
    try { input = typeof f.arguments === "string" ? JSON.parse(f.arguments || "{}") : f.arguments ?? {}; } catch { input = { _ra: f.arguments }; }
    content.push({ type: "tool_use", id: String(c.id ?? ""), name: String(f.name ?? ""), input });
  }
  const u = (data.usage ?? {}) as Record<string, unknown>;
  const details = (u.prompt_tokens_details ?? {}) as Record<string, unknown>;
  const cached = Number(details.cached_tokens ?? 0) || 0;
  const write = Number(details.cache_write_tokens ?? 0) || 0;
  const prompt = Number(u.prompt_tokens ?? 0) || 0;
  const completion = Number(u.completion_tokens ?? 0) || 0;
  const total = Number(u.total_tokens ?? 0) || 0;
  const fr = choice.finish_reason as string | undefined;
  return {
    content,
    stop_reason: fr ? (STOP[fr] ?? fr) : null,
    usage: {
      input_tokens: Math.max(prompt - cached - write, 0), output_tokens: Math.max(completion, total - prompt),
      ...(cached ? { cache_read_input_tokens: cached } : {}),
      ...(write ? { cache_creation_input_tokens: write } : {}),
    },
  };
}

/** Adressen till leverantörens chat completions, ur inställningen
 *  leverantor.<id>.bas_url eller standardadressen. Bara https. */
export function openAIUrl(provider: string, settings: Record<string, unknown>): string | null {
  // Moonshots, OpenAI:s och AI Studios nycklar får bara lämna funktionen till den officiella,
  // fasta origin. Databasinställningar får inte styra om nyckeln till annan host.
  if (OPENAI_FAST_ADRESS.includes(provider)) return `${OPENAI_BAS[provider]}/chat/completions`;
  const v = settings[`leverantor.${provider}.bas_url`];
  const bas = typeof v === "string" && v ? v : OPENAI_BAS[provider];
  if (!bas || !bas.startsWith("https://")) return null;
  const ren = bas.replace(/\/+$/, "");
  const egna = OPENAI_EGNA_ADRESSER[provider];
  if (egna && !egna.test(ren)) return null;
  return `${ren}/chat/completions`;
}

/** Responses-adaptern (steg 3a): bara openai, fast officiell adress. Databasinställningar styr aldrig om nyckeln. */
export function openAIResponsesUrl(provider: string): string | null {
  if (provider !== "openai") return null;
  return `${OPENAI_BAS.openai}/responses`;
}

/** Om anropet använder verktyg (lista, historik eller tool_choice any/tool). Samma regel som i toOpenAIChat. */
export function openaiRequestUsesTools(request: Record<string, unknown>): boolean {
  const tcTyp = (request.tool_choice as { type?: unknown } | undefined)?.type;
  if ((Array.isArray(request.tools) && request.tools.length > 0) || tcTyp === "any" || tcTyp === "tool") return true;
  for (const m of (request.messages ?? []) as { role?: string; content?: unknown }[]) {
    for (const b of blocks(m.content)) {
      if (b.type === "tool_use" || b.type === "tool_result") return true;
    }
  }
  return false;
}

/** true när historiken redan har opaka Responses-items (reasoning) som måste rundturas via /v1/responses. */
export function openaiRequestHasResponsesItems(request: Record<string, unknown>): boolean {
  const messages = request.messages;
  if (!Array.isArray(messages)) return false;
  for (const m of messages as { content?: unknown }[]) {
    if (!m) continue;
    for (const b of blocks(m.content)) {
      if (b?.type === "openai_responses_item") return true;
    }
  }
  return false;
}

/** true när openai-modellen ska gå via /v1/responses (verktyg eller opaka items + modell i OPENAI_RESPONSES_MODELS).
 *  L2: blandade samtal med openai_responses_item får inte falla tillbaka till Chat Completions. */
export function needsOpenAIResponses(provider: string | undefined, model: string, request: Record<string, unknown>): boolean {
  if (provider !== "openai" || !OPENAI_RESPONSES_MODELS.includes(model)) return false;
  return openaiRequestUsesTools(request) || openaiRequestHasResponsesItems(request);
}

/** call_id för Responses: behåll OpenAI:s call_…, annars ett stabilt avtryck (inte Mistrals 9-teckenskrav). */
function responsesCallId(id: string): string {
  const s = String(id ?? "");
  if (/^call_[A-Za-z0-9_-]+$/.test(s)) return s;
  if (/^[A-Za-z0-9_-]{8,64}$/.test(s)) return s.startsWith("call_") ? s : `call_${s}`;
  return `call_${verktygsId(s || "x")}`;
}

/** Kontraktets request till en kropp för POST /v1/responses, eller en orsak att hoppa över.
 *  Bara för OpenAI-modeller i OPENAI_RESPONSES_MODELS. store=false: inget samtal sparas hos OpenAI. */
export function toOpenAIResponses(request: Record<string, unknown>, model: string):
  { body: Record<string, unknown> } | { orsak: string } {
  if (!OPENAI_RESPONSES_MODELS.includes(model)) {
    return { orsak: `${model} har ingen Responses-väg i växeln` };
  }
  // Responses-vägen är bara OpenAI; formatet översätts som i toOpenAIChat.
  const format = openAIFormat(request, "openai");
  if ("orsak" in format) return format;
  // Opakt block för Responses-items som måste rundturas med store:false
  // (t.ex. reasoning med encrypted_content). Behålls oförändrat i content.
  const OPAQUE = "openai_responses_item";
  const input: Record<string, unknown>[] = [];
  if (request.system !== undefined) {
    const s = textOf(request.system);
    if (s === null) return { orsak: "systemprompten innehåller annat än text" };
    if (s) input.push({ type: "message", role: "system", content: s });
  }
  for (const m of request.messages as { role: string; content: unknown }[]) {
    // Ordning spelar roll för Responses (reasoning före text/function_call).
    const pendingTexts: string[] = [];
    const flushTexts = () => {
      if (!pendingTexts.length) return;
      input.push({ type: "message", role: m.role, content: pendingTexts.join("\n") });
      pendingTexts.length = 0;
    };
    for (const b of blocks(m.content)) {
      if (b.type === "text") {
        pendingTexts.push(String(b.text ?? ""));
      } else if (b.type === OPAQUE) {
        flushTexts();
        const item = b.item;
        if (!item || typeof item !== "object" || Array.isArray(item)) {
          return { orsak: "openai_responses_item saknar giltigt item" };
        }
        const rec = item as Record<string, unknown>;
        // Bara assistant + reasoning får rundturas (M2 efterhandsgranskning #991).
        if (m.role !== "assistant" || rec.type !== "reasoning") {
          return { orsak: "openai_responses_item kräver role assistant och type reasoning" };
        }
        input.push(rec);
      } else if (b.type === "tool_use" && m.role === "assistant") {
        flushTexts();
        input.push({
          type: "function_call",
          call_id: responsesCallId(String(b.id)),
          name: String(b.name ?? ""),
          arguments: JSON.stringify(b.input ?? {}),
        });
      } else if (b.type === "tool_result" && m.role === "user") {
        flushTexts();
        const out = textOf(b.content ?? "");
        if (out === null) return { orsak: "ett verktygssvar innehåller annat än text" };
        input.push({
          type: "function_call_output",
          call_id: responsesCallId(String(b.tool_use_id)),
          output: out,
        });
      } else {
        return { orsak: `innehållet ${String(b.type)} stöds inte i OpenAI Responses` };
      }
    }
    flushTexts();
  }
  const body: Record<string, unknown> = {
    model,
    input,
    max_output_tokens: request.max_tokens,
    store: false,
    // Krävs när store:false så att reasoning kan skickas tillbaka nästa tur.
    include: ["reasoning.encrypted_content"],
  };
  if (Array.isArray(request.tools) && request.tools.length) {
    const tools: Record<string, unknown>[] = [];
    for (const t of request.tools as Block[]) {
      if (t.type !== undefined && t.type !== "custom") {
        return { orsak: `serververktyget ${String(t.type)} stöds inte i OpenAI Responses` };
      }
      tools.push({
        type: "function",
        name: t.name,
        description: t.description ?? "",
        parameters: t.input_schema ?? { type: "object" },
        strict: false,
      });
    }
    body.tools = tools;
  }
  const tc = request.tool_choice as Block | undefined;
  if (tc) {
    if (tc.type === "auto") body.tool_choice = "auto";
    else if (tc.type === "any") body.tool_choice = "required";
    else if (tc.type === "none") body.tool_choice = "none";
    else if (tc.type === "tool") body.tool_choice = { type: "function", name: tc.name };
    else return { orsak: `tool_choice ${String(tc.type)} stöds inte i OpenAI Responses` };
  }
  if (format.schema) body.text = { format: { type: "json_schema", name: "svar", schema: format.schema, strict: true } };
  return { body };
}

const RESPONSES_STOP: Record<string, string> = {
  completed: "end_turn",
  // L1: incomplete av annat skäl än max_output_tokens mappas till error nedan (inte HTTP 200).
  incomplete: "error",
  failed: "error",
  cancelled: "error",
};

/** Responses-svar till kontraktets content, stop_reason och usage (input_tokens/output_tokens). */
export function fromOpenAIResponses(data: Record<string, unknown>): { content: Block[]; stop_reason: string | null; usage: Usage } {
  const content: Block[] = [];
  let sawTool = false;
  for (const item of (data.output ?? []) as Record<string, unknown>[]) {
    const typ = String(item.type ?? "");
    if (typ === "reasoning") {
      // Opakt: klienten skickar tillbaka hela itemet nästa tur (store:false).
      content.push({ type: "openai_responses_item", item });
    } else if (typ === "message") {
      // Officiellt är content en array av delar; vissa svar/mockar kan ge en sträng.
      if (typeof item.content === "string") {
        if (item.content) content.push({ type: "text", text: item.content });
      } else {
        const parts = Array.isArray(item.content) ? item.content as Block[] : [];
        const texts: string[] = [];
        for (const p of parts) {
          if (p.type === "output_text" || p.type === "text") texts.push(String(p.text ?? ""));
        }
        const text = texts.join("");
        if (text) content.push({ type: "text", text });
      }
    } else if (typ === "function_call") {
      sawTool = true;
      let input: unknown = {};
      try {
        input = typeof item.arguments === "string" ? JSON.parse(String(item.arguments || "{}")) : item.arguments ?? {};
      } catch {
        input = { _ra: item.arguments };
      }
      content.push({
        type: "tool_use",
        id: String(item.call_id ?? item.id ?? ""),
        name: String(item.name ?? ""),
        input,
      });
    }
  }
  const u = (data.usage ?? {}) as Record<string, unknown>;
  const details = (u.input_tokens_details ?? {}) as Record<string, unknown>;
  const cached = Number(details.cached_tokens ?? 0) || 0;
  const inputTok = Number(u.input_tokens ?? 0) || 0;
  const outputTok = Number(u.output_tokens ?? 0) || 0;
  const status = typeof data.status === "string" ? data.status : "";
  const incomplete = ((data.incomplete_details ?? {}) as Record<string, unknown>).reason;
  // Prioritet: felstatus → max_tokens → övrig incomplete (L1) → tool_use → övrigt.
  // projektbygge hoppar verktyg vid max_tokens; failed/cancelled/övrig incomplete
  // får aldrig se ut som lyckat tool_use eller HTTP 200.
  let stop: string | null = null;
  if (status === "failed" || status === "cancelled") stop = "error";
  else if (incomplete === "max_output_tokens") stop = "max_tokens";
  else if (status === "incomplete") stop = "error";
  else if (sawTool) stop = "tool_use";
  else if (status) stop = RESPONSES_STOP[status] ?? status;
  return {
    content,
    stop_reason: stop,
    usage: {
      input_tokens: Math.max(inputTok - cached, 0),
      output_tokens: outputTok,
      ...(cached ? { cache_read_input_tokens: cached } : {}),
    },
  };
}

