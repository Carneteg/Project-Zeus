// 244 (Tobias 2026-11-06: "bygg så att open ai och ai studio också kan bygga"): OpenAI och Gemini via AI Studio
// i växeln. Inget nätverk: bara översättningen, adresserna, rubrikerna, avräkningen och reservvalet. Varje prov har
// ett mutationsprov som visar att det fäller en felaktig variant.
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import {
  actualCostSek, cacheFields, fromOpenAIChat, GEMINI_SIGNATUR_ERSATTNING, normalizeProviderUsage, openAIHeaders, openAIUrl,
  OPENAI_CHAT_VERKTYG, type Price, providerUnavailable, shouldFallBack, skipReason, toOpenAIChat, type Usage,
  avvisatOversattAnrop,
} from "./core.ts";
import { IMPLEMENTERADE, OPENAI_FORMAT } from "./contract.ts";
import { providerAvailability } from "./availability.ts";

const here = new URL("./", import.meta.url);
const NYA = ["openai", "gemini_aistudio"];

// Ett byggsamtal: system, uppgift, ett verktygsanrop med svar och ett andra steg med två parallella anrop.
const BYGG = {
  system: "Du bygger.",
  messages: [
    { role: "user", content: "Läs filen och rätta felet." },
    { role: "assistant", content: [
      { type: "text", text: "Jag läser filen." },
      { type: "tool_use", id: "toolu_01ABC", name: "las_fil", input: { sokvag: "src/a.ts" } },
    ] },
    { role: "user", content: [{ type: "tool_result", tool_use_id: "toolu_01ABC", content: "export const a = 1;" }] },
    { role: "assistant", content: [
      { type: "tool_use", id: "toolu_02DEF", name: "skriv_fil", input: { sokvag: "src/a.ts", text: "export const a = 2;" } },
      { type: "tool_use", id: "toolu_03GHI", name: "kor_test", input: {} },
    ] },
    { role: "user", content: [
      { type: "tool_result", tool_use_id: "toolu_02DEF", content: "ok" },
      { type: "tool_result", tool_use_id: "toolu_03GHI", content: [{ type: "text", text: "1 passed" }] },
    ] },
  ],
  tools: [
    { name: "las_fil", description: "Läs en fil", input_schema: { type: "object", properties: { sokvag: { type: "string" } } } },
    { name: "skriv_fil", input_schema: { type: "object" } },
    { name: "kor_test", input_schema: { type: "object" } },
  ],
  tool_choice: { type: "any" },
  max_tokens: 4000,
};

// ------------------------------------------------------------------ prov som funktioner (för mutationsproven)

type Hjalp = {
  url: typeof openAIUrl; headers: typeof openAIHeaders; till: typeof toOpenAIChat; fran: typeof fromOpenAIChat;
  reserv: typeof shouldFallBack;
};
const RIKTIG: Hjalp = { url: openAIUrl, headers: openAIHeaders, till: toOpenAIChat, fran: fromOpenAIChat, reserv: shouldFallBack };

/** Adresser och rubriker: fast officiell adress, nyckeln aldrig i adressen och som Bearer för båda (aldrig x-goog-api-key). */
function provaAdress(h: Hjalp): string[] {
  const fel: string[] = [];
  const NYCKEL = "test-nyckel-0123456789";
  const ond = { "leverantor.openai.bas_url": "https://evil.example/v1", "leverantor.gemini_aistudio.bas_url": "https://evil.example/v1" };
  if (h.url("openai", {}) !== "https://api.openai.com/v1/chat/completions") fel.push("openai: fel adress");
  if (h.url("openai", ond) !== "https://api.openai.com/v1/chat/completions") fel.push("openai: inställningen styr om nyckeln");
  const gem = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions";
  if (h.url("gemini_aistudio", {}) !== gem) fel.push("aistudio: fel adress");
  if (h.url("gemini_aistudio", ond) !== gem) fel.push("aistudio: inställningen styr om nyckeln");
  for (const p of NYA) if ((h.url(p, ond) ?? "").includes(NYCKEL) || /[?&]key=/.test(h.url(p, ond) ?? "")) fel.push(`${p}: nyckel i adressen`);
  const g = h.headers("gemini_aistudio", NYCKEL);
  if (g.Authorization !== `Bearer ${NYCKEL}`) fel.push("aistudio: nyckeln saknas som Bearer");
  if ("x-goog-api-key" in g) fel.push("aistudio: nyckeln skickas också i x-goog-api-key");
  const o = h.headers("openai", NYCKEL);
  if (o.Authorization !== `Bearer ${NYCKEL}`) fel.push("openai: nyckeln saknas som Bearer");
  if ("x-goog-api-key" in o) fel.push("openai: Googles rubrik skickas till OpenAI");
  for (const p of [...NYA, "mistral"]) if (h.headers(p, NYCKEL)["content-type"] !== "application/json") fel.push(`${p}: content-type saknas`);
  return fel;
}

/** Verktygsanropen i ett bygge går fram och tillbaka utan att något tappas. */
function provaVerktyg(h: Hjalp): string[] {
  const fel: string[] = [];
  for (const p of NYA) {
    // OpenAI: bara gpt-6-luna tar verktyg i Chat Completions (med reasoning_effort none); se provaOpenAIVerktyg.
    const t = h.till(BYGG, p === "openai" ? "gpt-6-luna" : "gemini-3.8-flash", p);
    if (!("body" in t)) { fel.push(`${p}: översättningen nekade bygget: ${t.orsak}`); continue; }
    const b = t.body as Record<string, unknown>;
    const msgs = b.messages as Record<string, unknown>[];
    const roller = msgs.map((m) => m.role).join(",");
    if (roller !== "system,user,assistant,tool,assistant,tool,tool") fel.push(`${p}: rollerna blev ${roller}`);
    const steg1 = (msgs[2]?.tool_calls ?? []) as Record<string, unknown>[];
    const steg2 = (msgs[4]?.tool_calls ?? []) as Record<string, unknown>[];
    if (steg1.length !== 1 || steg2.length !== 2) fel.push(`${p}: verktygsanropen tappades`);
    const fn = (c: Record<string, unknown>) => c.function as Record<string, unknown>;
    if (steg1[0] && (fn(steg1[0]).name !== "las_fil" || fn(steg1[0]).arguments !== JSON.stringify({ sokvag: "src/a.ts" }))) {
      fel.push(`${p}: fel namn eller argument`);
    }
    if (steg1[0] && msgs[3]?.tool_call_id !== steg1[0].id) fel.push(`${p}: verktygssvaret pekar inte på anropet`);
    if (steg2[1] && msgs[6]?.tool_call_id !== steg2[1].id) fel.push(`${p}: det andra parallella svaret pekar fel`);
    if (msgs[6]?.content !== "1 passed") fel.push(`${p}: verktygssvarets text tappades`);
    const tools = (b.tools ?? []) as Record<string, unknown>[];
    if (tools.length !== 3 || tools.some((x) => x.type !== "function")) fel.push(`${p}: verktygen översattes inte`);
    if (b.tool_choice !== "required") fel.push(`${p}: tool_choice any blev ${JSON.stringify(b.tool_choice)}`);
    // Taket på svaret: OpenAI max_completion_tokens (max_tokens är avvecklat), AI Studio max_tokens.
    if (p === "openai" && (b.max_completion_tokens !== 4000 || "max_tokens" in b)) fel.push("openai: taket är inte max_completion_tokens");
    if (p === "gemini_aistudio" && (b.max_tokens !== 4000 || "max_completion_tokens" in b)) fel.push("aistudio: taket är inte max_tokens");
    if (p === "openai" && b.reasoning_effort !== "none") fel.push("openai: verktyg utan reasoning_effort none");
    if (p === "gemini_aistudio" && "reasoning_effort" in b) fel.push("aistudio: OpenAI:s reasoning_effort skickas till Gemini");
    // Gemini 3: tankesignaturen på det första anropet i varje steg, inte på resten; OpenAI får ingen.
    const sig = (c: Record<string, unknown> | undefined) =>
      ((c?.extra_content as Record<string, Record<string, unknown>> | undefined)?.google?.thought_signature);
    if (p === "gemini_aistudio") {
      if (sig(steg1[0]) !== GEMINI_SIGNATUR_ERSATTNING || sig(steg2[0]) !== GEMINI_SIGNATUR_ERSATTNING) fel.push("aistudio: tankesignaturen saknas");
      if (sig(steg2[1]) !== undefined) fel.push("aistudio: tankesignatur på ett parallellt anrop");
    } else if (steg1.concat(steg2).some((c) => "extra_content" in c)) fel.push("openai: Googles fält skickas till OpenAI");
  }
  // Svaret: ett verktygsanrop från leverantören blir kontraktets tool_use med tolkad input.
  const svar = h.fran({
    choices: [{ finish_reason: "tool_calls", message: { content: null, tool_calls: [
      { id: "call_abc123", type: "function", function: { name: "skriv_fil", arguments: "{\"sokvag\":\"src/a.ts\"}" },
        extra_content: { google: { thought_signature: "c2lnbmF0dXI=" } } },
    ] } }],
    usage: { prompt_tokens: 100, completion_tokens: 20, total_tokens: 120 },
  });
  if (svar.stop_reason !== "tool_use") fel.push(`stop_reason blev ${svar.stop_reason}`);
  if (JSON.stringify(svar.content) !== JSON.stringify([{ type: "tool_use", id: "call_abc123", name: "skriv_fil", input: { sokvag: "src/a.ts" } }])) {
    fel.push(`svaret blev ${JSON.stringify(svar.content)}`);
  }
  return fel;
}

const PRIS_SOL: Price = {
  provider: "openai", model: "gpt-6.1-sol", tier: "mellan", aktiv: true,
  sek_per_mtok_in: 22, sek_per_mtok_out: 110, sek_per_mtok_cache_las: 1.1, sek_per_mtok_cache_skriv: 27.5,
  lang_kontext_troskel: 272000, lang_kontext_faktor: 2,
};
const PRIS_FLASH: Price = {
  provider: "gemini_aistudio", model: "gemini-3.8-flash", tier: "mellan", aktiv: true,
  sek_per_mtok_in: 8.25, sek_per_mtok_out: 41.25, sek_per_mtok_cache_las: 0.83,
};

/** Avräkningen: cacheläsning och cacheskrivning till sina priser, tanketokens aldrig bort, och loggens cachefält. */
function provaKostnad(h: Hjalp): string[] {
  const fel: string[] = [];
  // OpenAI: 10 000 tokens in, varav 6 000 cacheträff och 3 000 skrivna till cachen; 500 ut (resonemanget ingår).
  const o = h.fran({ choices: [{ finish_reason: "stop", message: { content: "Klart." } }],
    usage: { prompt_tokens: 10000, completion_tokens: 500, total_tokens: 10500,
             prompt_tokens_details: { cached_tokens: 6000, cache_write_tokens: 3000 },
             completion_tokens_details: { reasoning_tokens: 300 } } });
  const vantad: Usage = { input_tokens: 1000, output_tokens: 500, cache_read_input_tokens: 6000, cache_creation_input_tokens: 3000 };
  if (JSON.stringify(o.usage) !== JSON.stringify(vantad)) fel.push(`openai: usage blev ${JSON.stringify(o.usage)}`);
  // (1000×22 + 6000×1,1 + 3000×27,5 + 500×110) / 1e6 = 0,1661 kr
  if (actualCostSek(o.usage, PRIS_SOL) !== 0.1661) fel.push(`openai: kostnaden blev ${actualCostSek(o.usage, PRIS_SOL)}`);
  if (JSON.stringify(cacheFields(o.usage)) !== JSON.stringify({ cache_las_tokens: 6000, cache_skriv_tokens: 3000 })) fel.push("openai: cachefälten i loggen");
  const norm = normalizeProviderUsage(o.usage, "per_call");
  if (!norm.ok) fel.push("openai: usage normaliseras inte");
  // Långt underlag (över 272 000 tokens in): faktorn gäller hela anropet.
  const lang = h.fran({ choices: [{ finish_reason: "stop", message: { content: "x" } }],
    usage: { prompt_tokens: 300000, completion_tokens: 1000 } });
  if (actualCostSek(lang.usage, PRIS_SOL) !== Math.round((300000 * 22 + 1000 * 110) / 1e6 * 2 * 10000) / 10000) fel.push("openai: långt underlag");
  // AI Studio: cacheträff i prompt_tokens_details; tankens tokens som bara syns i total_tokens räknas som utdata.
  const g = h.fran({ choices: [{ finish_reason: "stop", message: { content: "Klart." } }],
    usage: { prompt_tokens: 2000, completion_tokens: 100, total_tokens: 2600, prompt_tokens_details: { cached_tokens: 1000 } } });
  if (JSON.stringify(g.usage) !== JSON.stringify({ input_tokens: 1000, output_tokens: 600, cache_read_input_tokens: 1000 })) {
    fel.push(`aistudio: usage blev ${JSON.stringify(g.usage)}`);
  }
  // (1000×8,25 + 1000×0,83 + 600×41,25) / 1e6 = 0,0338 kr
  if (actualCostSek(g.usage, PRIS_FLASH) !== 0.0338) fel.push(`aistudio: kostnaden blev ${actualCostSek(g.usage, PRIS_FLASH)}`);
  // Vanligt svar utan total_tokens eller cache: oförändrat som för Mistral och DeepSeek.
  const v = h.fran({ choices: [{ finish_reason: "length", message: { content: "x" } }], usage: { prompt_tokens: 7, completion_tokens: 3 } });
  if (JSON.stringify(v.usage) !== JSON.stringify({ input_tokens: 7, output_tokens: 3 }) || v.stop_reason !== "max_tokens") fel.push("vanligt svar ändrades");
  return fel;
}

/** Fel: 429 och 5xx prövar nästa modell; slut på krediter stänger leverantören; ett felaktigt anrop ger inget nytt försök. */
function provaReserv(h: Hjalp): string[] {
  const fel: string[] = [];
  const oaKvot = { error: { message: "You exceeded your current quota", type: "insufficient_quota", code: "insufficient_quota" } };
  const oaTakt = { error: { message: "Rate limit reached", type: "requests", code: "rate_limit_exceeded" } };
  const gTakt = [{ error: { code: 429, message: "Resource has been exhausted (e.g. check quota).", status: "RESOURCE_EXHAUSTED" } }];
  const gNere = { error: { code: 503, message: "The model is overloaded.", status: "UNAVAILABLE" } };
  const fel400 = { error: { message: "Invalid schema for function", type: "invalid_request_error", code: null } };
  for (const [s, d, namn] of [[429, oaTakt, "openai 429"], [429, oaKvot, "openai kvot"], [429, gTakt, "aistudio 429 (lista)"],
                              [503, gNere, "aistudio 503"], [500, {}, "500"], [529, {}, "529"], [null, undefined, "transport"]] as const) {
    if (!h.reserv(s, d)) fel.push(`${namn} prövar inte nästa modell`);
  }
  if (h.reserv(400, fel400)) fel.push("ett felaktigt anrop prövas hos nästa modell");
  if (providerUnavailable(429, oaKvot) !== "saldo_slut") fel.push("openai: slut på kvot blir inte saldo_slut");
  if (providerUnavailable(429, oaTakt) !== null) fel.push("openai: takt blir saldo_slut");
  if (providerUnavailable(403, gNere) !== "fel_nyckel") fel.push("403 blir inte fel_nyckel");
  return fel;
}

const ALLA = (h: Hjalp) => [...provaAdress(h), ...provaVerktyg(h), ...provaKostnad(h), ...provaReserv(h)];

// ------------------------------------------------------------------ proven

Deno.test("244: OpenAI och AI Studio är implementerade, i OpenAI-format och hoppas inte längre över som kodlösa", () => {
  for (const p of NYA) {
    assert(IMPLEMENTERADE.includes(p), p);
    assert(OPENAI_FORMAT.includes(p), p);
    assertEquals(providerAvailability(p).implemented, true, p);
    assertEquals(providerAvailability(p).callable, false, `${p}: implementerad är inte livebevis`);
    const pris = p === "openai" ? PRIS_SOL : PRIS_FLASH;
    assertEquals(skipReason({ ordning: 1, provider: p, model: pris.model }, NYA, NYA, pris), null, p);
    // Utan aktivt pris hoppas modellen fortfarande över (alla GPT-priser är inaktiva tills 244 körs).
    assertEquals(skipReason({ ordning: 1, provider: p, model: pris.model }, NYA, NYA,
      { ...pris, aktiv: false, sek_per_mtok_in: null, sek_per_mtok_out: null }), "modellen saknar aktivt pris");
  }
  // Abonnemangsagenterna (codex, jules) körs fortfarande inte av växeln.
  assertEquals(skipReason({ ordning: 2, provider: "openai", model: "codex" }, NYA, NYA,
    { provider: "openai", model: "codex", tier: "abonnemang", aktiv: true, sek_per_mtok_in: null, sek_per_mtok_out: null }),
    "abonnemangsagent; körs av exekveraren, inte av växeln");
});

Deno.test("244: adressen är fast och nyckeln går bara i rätt rubrik", () => {
  assertEquals(provaAdress(RIKTIG), []);
  // Mutation: inställningen får styra adressen (som för Mistral) -> nyckeln kan skickas till en annan värd.
  const styrbar: typeof openAIUrl = (p, s) => {
    const v = s[`leverantor.${p}.bas_url`];
    return typeof v === "string" ? `${v}/chat/completions` : openAIUrl(p, s);
  };
  assert(provaAdress({ ...RIKTIG, url: styrbar }).some((f) => f.includes("styr om nyckeln")));
  // Mutation: AI Studio-nyckeln i adressen (?key=), som Googles äldre exempel.
  const iAdressen: typeof openAIUrl = (p, s) => p === "gemini_aistudio" ? `${openAIUrl(p, s)}?key=test-nyckel-0123456789` : openAIUrl(p, s);
  assert(provaAdress({ ...RIKTIG, url: iAdressen }).some((f) => f.includes("nyckel i adressen")));
  // Mutation: AI Studio med x-goog-api-key i stället för Bearer (granskningen av #571, P2).
  const goog: typeof openAIHeaders = (p, k): Record<string, string> => p === "gemini_aistudio"
    ? { "x-goog-api-key": k, "content-type": "application/json" }
    : { Authorization: `Bearer ${k}`, "content-type": "application/json" };
  assert(provaAdress({ ...RIKTIG, headers: goog }).some((f) => f.includes("aistudio: nyckeln saknas som Bearer")));
  // Mutation: båda rubrikerna till alla.
  const bada: typeof openAIHeaders = (_p, k) => ({ Authorization: `Bearer ${k}`, "x-goog-api-key": k, "content-type": "application/json" });
  const f = provaAdress({ ...RIKTIG, headers: bada });
  assert(f.some((x) => x.includes("också i x-goog-api-key")) && f.some((x) => x.includes("Googles rubrik")));
});

Deno.test("244: verktygsanrop i ett bygge översätts fram och tillbaka för båda", () => {
  assertEquals(provaVerktyg(RIKTIG), []);
  // Mutation: ingen tankesignatur (som Vertex före 244) -> Gemini 3 nekar historiken.
  const utanSig: typeof toOpenAIChat = (r, m, p) => toOpenAIChat(r, m, p === "gemini_aistudio" ? "mistral" : p);
  assert(provaVerktyg({ ...RIKTIG, till: utanSig }).some((x) => x.includes("tankesignaturen saknas")));
  // Mutation: max_tokens till OpenAI.
  const maxTokens: typeof toOpenAIChat = (r, m, p) => toOpenAIChat(r, m, p === "openai" ? "deepseek" : p);
  assert(provaVerktyg({ ...RIKTIG, till: maxTokens }).some((x) => x.includes("max_completion_tokens")));
  // Mutation: verktygssvaren tappas.
  const utanSvar: typeof toOpenAIChat = (r, m, p) => {
    const t = toOpenAIChat(r, m, p);
    if (!("body" in t)) return t;
    return { body: { ...t.body, messages: (t.body.messages as Record<string, unknown>[]).filter((x) => x.role !== "tool") } };
  };
  assert(provaVerktyg({ ...RIKTIG, till: utanSvar }).length > 0);
  // Mutation: svarets verktygsanrop blir text.
  const somText: typeof fromOpenAIChat = (d) => ({ ...fromOpenAIChat(d), content: [{ type: "text", text: "x" }] });
  assert(provaVerktyg({ ...RIKTIG, fran: somText }).some((x) => x.includes("svaret blev")));
});

Deno.test("244: kostnaden räknar cacheläsning, cacheskrivning och tanketokens, aldrig för lågt", () => {
  assertEquals(provaKostnad(RIKTIG), []);
  // Mutation: cacheskrivningen ignoreras (före 244) -> skrivna tokens räknas som vanlig inmatning, för lågt.
  const utanSkriv: typeof fromOpenAIChat = (d) => {
    const u = d.usage as Record<string, Record<string, unknown>> | undefined;
    const det = { ...(u?.prompt_tokens_details ?? {}) };
    delete det.cache_write_tokens;
    return fromOpenAIChat({ ...d, usage: { ...u, prompt_tokens_details: det } });
  };
  assert(provaKostnad({ ...RIKTIG, fran: utanSkriv }).some((x) => x.startsWith("openai: usage")));
  // Mutation: total_tokens ignoreras -> Geminis tanketokens försvinner ur kostnaden.
  const utanTotal: typeof fromOpenAIChat = (d) => {
    const { total_tokens: _t, ...u } = (d.usage ?? {}) as Record<string, unknown>;
    return fromOpenAIChat({ ...d, usage: u });
  };
  assert(provaKostnad({ ...RIKTIG, fran: utanTotal }).some((x) => x.startsWith("aistudio: usage")));
  // Mutation: cachade tokens räknas dubbelt (både som inmatning och cacheläsning).
  const dubbel: typeof fromOpenAIChat = (d) => {
    const s = fromOpenAIChat(d);
    return { ...s, usage: { ...s.usage, input_tokens: s.usage.input_tokens + (s.usage.cache_read_input_tokens ?? 0) } };
  };
  assert(provaKostnad({ ...RIKTIG, fran: dubbel }).length > 0);
});

Deno.test("244: 429 och 5xx prövar nästa modell, ett felaktigt anrop gör det inte", () => {
  assertEquals(provaReserv(RIKTIG), []);
  // Mutation: bara 5xx ger reserv.
  assert(provaReserv({ ...RIKTIG, reserv: (s) => s === null || s >= 500 }).some((x) => x.includes("429")));
  // Mutation: allt ger reserv.
  assert(provaReserv({ ...RIKTIG, reserv: () => true }).some((x) => x.includes("felaktigt anrop")));
});

Deno.test("244: hela uppsättningen fäller en växel som behandlar de nya som Mistral", () => {
  assertEquals(ALLA(RIKTIG), []);
  const somMistral: Hjalp = {
    ...RIKTIG,
    url: (p, s) => (NYA.includes(p) ? null : openAIUrl(p, s)),
    headers: (_p, k) => openAIHeaders("mistral", k),
    till: (r, m, p) => toOpenAIChat(r, m, NYA.includes(p ?? "") ? "mistral" : p),
  };
  assert(ALLA(somMistral).length >= 6, JSON.stringify(ALLA(somMistral)));
});

Deno.test("244: index.ts skickar rubrikerna ur openAIHeaders och prövar cacheskrivningen före avräkningen", async () => {
  const src = await Deno.readTextFile(new URL("index.ts", here));
  assert(src.includes("? openAIHeaders(route.provider, key)"), "rubrikerna kommer ur openAIHeaders");
  assert(!src.includes("Authorization: `Bearer ${key}`"), "ingen egen Bearer-rubrik i index.ts");
  assert(src.includes("(cached as number) + (write as number) > (raw.prompt_tokens as number)"), "cacheskrivningen prövas");
  assert(src.includes('if (raw.total_tokens !== undefined && !token(raw.total_tokens)) throw new Error("usage_missing");'));
  // Nyckeln skrivs aldrig i adressen: inget ?key= någonstans i växeln.
  for (const f of ["index.ts", "core.ts"]) assert(!/[?&]key=/.test(await Deno.readTextFile(new URL(f, here))), f);
});

Deno.test("244 (granskningen av #571, P3): AI Studio utan total_tokens behåller reservationen", async () => {
  const src = await Deno.readTextFile(new URL("./index.ts", import.meta.url));
  assert(src.includes('if (route.provider === "gemini_aistudio" && raw.total_tokens === undefined) throw new Error("usage_missing");'),
    "AI Studio kräver total_tokens, annars usage_missing");
});

Deno.test("244 (granskningen av #571, P3): skrivning till OpenAI:s 12-timmarscache behåller reservationen", async () => {
  const src = await Deno.readTextFile(new URL("./index.ts", import.meta.url));
  assert(src.includes(".ttl_12h_tokens"), "index.ts läser ttl_12h_tokens");
  assert(src.includes('if (ttl12 !== undefined && ttl12 !== 0) throw new Error("usage_missing");'),
    "en 12-timmarsskrivning ger usage_missing (reservationen behålls)");
});

// ------------------------------------------------------------------ växeln v19 (2026-11-07): OpenAI HTTP 400

/** gpt-6.1-sol, gpt-6-astra och gpt-6.1-terra tar inte verktyg i Chat Completions (OpenAI:s modellsidor: "Tool calling
 *  requires the Responses API"); gpt-6-luna gör det bara med reasoning_effort none. Växeln v19 skickade verktygen till
 *  gpt-6.1-sol och fick HTTP 400 invalid_request_error på varje skriva-anrop från desktop-agenten. */
function provaOpenAIVerktyg(till: typeof toOpenAIChat): string[] {
  const fel: string[] = [];
  const utanVerktyg = { system: "s", messages: [{ role: "user", content: "Skriv en rad." }], max_tokens: 100 };
  const medVerktyg = { ...utanVerktyg, tools: BYGG.tools, tool_choice: { type: "auto" } };
  // Verktygshistorik utan verktygslista räknas också (rollen tool och tool_calls i Chat Completions).
  const historik = { system: "s", messages: BYGG.messages, max_tokens: 100 };
  for (const m of ["gpt-6.1-sol", "gpt-6-astra", "gpt-6.1-terra", "okand-framtida-modell"]) {
    for (const [namn, req] of [["verktyg", medVerktyg], ["historik", historik]] as const) {
      const t = till(req, m, "openai");
      if (!("orsak" in t)) fel.push(`${m} (${namn}): verktygen skickas till Chat Completions`);
      else if (!/Responses API/.test(t.orsak)) fel.push(`${m} (${namn}): orsaken nämner inte Responses API: ${t.orsak}`);
    }
    const t = till(utanVerktyg, m, "openai");
    if (!("body" in t)) fel.push(`${m}: ett anrop utan verktyg nekas: ${t.orsak}`);
    else if ("reasoning_effort" in t.body) fel.push(`${m}: reasoning_effort utan verktyg`);
  }
  const luna = till(medVerktyg, "gpt-6-luna", "openai");
  if (!("body" in luna)) fel.push(`gpt-6-luna: verktygen nekas: ${luna.orsak}`);
  else if (luna.body.reasoning_effort !== "none") fel.push("gpt-6-luna: verktyg utan reasoning_effort none");
  const lunaUtan = till(utanVerktyg, "gpt-6-luna", "openai");
  if ("body" in lunaUtan && "reasoning_effort" in lunaUtan.body) fel.push("gpt-6-luna: reasoning_effort utan verktyg");
  // Andra leverantörer i OpenAI-format berörs inte, även om modellnamnet råkar vara OpenAI:s.
  for (const p of ["deepseek", "mistral", "gemini_aistudio", "xiaomi_mimo"]) {
    const t = till(medVerktyg, "gpt-6.1-sol", p);
    if (!("body" in t)) fel.push(`${p}: verktygen nekas: ${t.orsak}`);
    else if ("reasoning_effort" in t.body) fel.push(`${p}: reasoning_effort skickas`);
  }
  return fel;
}

Deno.test("v19: OpenAI-modeller som kräver Responses API för verktyg hoppas över för 0 kr, gpt-6-luna får reasoning_effort none", () => {
  assertEquals(provaOpenAIVerktyg(toOpenAIChat), []);
  assertEquals(OPENAI_CHAT_VERKTYG, { "gpt-6-luna": "none" });
  // Mutation: växeln före rättelsen (verktygen till alla OpenAI-modeller, inget reasoning_effort).
  const fore: typeof toOpenAIChat = (r, m, p) => toOpenAIChat(r, m, p === "openai" ? "xiaomi_mimo" : p);
  assert(provaOpenAIVerktyg(fore).some((x) => x.startsWith("gpt-6.1-sol (verktyg)")));
  // Mutation: bara verktygslistan prövas, inte historiken.
  const endastLista: typeof toOpenAIChat = (r, m, p) =>
    p === "openai" && !r.tools ? toOpenAIChat(r, m, "xiaomi_mimo") : toOpenAIChat(r, m, p);
  assert(provaOpenAIVerktyg(endastLista).some((x) => x.includes("(historik)")));
});

/** Avvisar leverantören ett översatt anrop prövas nästa modell; Anthropics eget format och andra koder som förut. */
function provaAvvisat(f: typeof avvisatOversattAnrop): string[] {
  const fel: string[] = [];
  for (const s of [400, 404, 422]) {
    if (!f(s, true)) fel.push(`${s} i OpenAI-format prövar inte nästa modell`);
    if (f(s, false)) fel.push(`${s} i Anthropics format prövar nästa modell`);
  }
  for (const s of [null, 200, 401, 402, 403, 409, 413, 429, 500]) if (f(s, true)) fel.push(`${s} räknas som avvisat anrop`);
  return fel;
}

Deno.test("v19: ett översatt anrop som avvisas med 400/404/422 prövar nästa modell, Anthropics eget format gör det inte", async () => {
  assertEquals(provaAvvisat(avvisatOversattAnrop), []);
  assert(provaAvvisat((s) => s === 400).some((x) => x.includes("Anthropics format")));
  assert(provaAvvisat((s, o) => o && s !== null && s >= 400 && s < 500).some((x) => x.includes("429")));
  // shouldFallBack är oförändrad: ett felaktigt anrop i sig ger ingen reserv.
  assert(!shouldFallBack(400, { error: { type: "invalid_request_error" } }));
  // index.ts: regeln gäller bara utanför las-stor, efter bokföringen av felet och före 502.
  const src = await Deno.readTextFile(new URL("index.ts", here));
  const rad = "if (!lasStor && avvisatOversattAnrop(status, openai)) continue;";
  assert(src.includes(rad), "index.ts prövar nästa modell vid ett avvisat översatt anrop");
  const i = src.indexOf(rad);
  assert(src.lastIndexOf('await finish(anropId, { status: "fel", kostnad_sek: 0', i) > src.lastIndexOf("if (!res.ok) {", i), "felet bokförs först");
  assert(src.indexOf('return json(502, errorBody("leverantor_fel", lastError, trace, anropId, hoppade));', i) > i);
});

// Qodo #638 (Medium 3): tool_choice utan verktyg och utan historik är inte verktygsanvändning, utom any och tool
// som kräver ett verktyg. gpt-6.1-sol tar då anropet, utan tool_choice (OpenAI nekar tool_choice utan verktyg).
function provaToolChoice(till: typeof toOpenAIChat): string[] {
  const fel: string[] = [];
  const bas = { system: "s", messages: [{ role: "user", content: "Skriv en rad." }], max_tokens: 100 };
  for (const tc of [{ type: "none" }, { type: "auto" }]) {
    for (const extra of [{}, { tools: [] }]) {
      const t = till({ ...bas, ...extra, tool_choice: tc }, "gpt-6.1-sol", "openai");
      if (!("body" in t)) fel.push(`tool_choice ${tc.type} ${JSON.stringify(extra)}: hoppas över: ${t.orsak}`);
      else {
        if ("tool_choice" in t.body) fel.push(`tool_choice ${tc.type}: skickas utan verktyg`);
        if ("reasoning_effort" in t.body) fel.push(`tool_choice ${tc.type}: reasoning_effort utan verktyg`);
      }
    }
  }
  for (const tc of [{ type: "any" }, { type: "tool", name: "x" }]) {
    const t = till({ ...bas, tool_choice: tc }, "gpt-6.1-sol", "openai");
    if (!("orsak" in t)) fel.push(`tool_choice ${tc.type}: kräver verktyg men skickas till gpt-6.1-sol`);
  }
  // Med verktyg hoppas gpt-6.1-sol fortfarande över, även med tool_choice none.
  const medNone = till({ ...bas, tools: BYGG.tools, tool_choice: { type: "none" } }, "gpt-6.1-sol", "openai");
  if (!("orsak" in medNone)) fel.push("verktyg med tool_choice none skickas till gpt-6.1-sol");
  // Andra leverantörer behåller sitt tool_choice som förut.
  const ds = till({ ...bas, tools: BYGG.tools, tool_choice: { type: "none" } }, "m", "deepseek");
  if (!("body" in ds) || ds.body.tool_choice !== "none") fel.push("deepseek: tool_choice none ändrat");
  return fel;
}

Deno.test("Qodo #638: tool_choice none eller auto utan verktyg räknas inte som verktyg", () => {
  assertEquals(provaToolChoice(toOpenAIChat), []);
  // Mutation: varje tool_choice räknas som verktyg (rättelsen i cce3601a).
  const allaTc: typeof toOpenAIChat = (r, m, p) =>
    p === "openai" && r.tool_choice !== undefined && !(Array.isArray(r.tools) && r.tools.length)
      ? { orsak: `${m} tar inte verktyg i Chat Completions (kräver OpenAI:s Responses API, som växeln saknar)` }
      : toOpenAIChat(r, m, p);
  assert(provaToolChoice(allaTc).some((x) => x.includes("tool_choice none")));
  // Mutation: tool_choice skickas även utan verktyg.
  const medTc: typeof toOpenAIChat = (r, m, p) => {
    const t = toOpenAIChat(r, m, p);
    return "body" in t && r.tool_choice ? { body: { ...t.body, tool_choice: "none" } } : t;
  };
  assert(provaToolChoice(medTc).some((x) => x.includes("skickas utan verktyg")));
});
