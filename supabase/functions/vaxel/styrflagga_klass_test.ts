import assert from "node:assert/strict";
import { STYRFLAGGA_ESKALERAR, styrflaggaEskalerar } from "./selection.ts";
import { avklipptStyrflagga, PLANERINGSMODELL } from "./core.ts";

// Granskningens rättning (G0-körning 2): en styrflagga i granska, koda-liten eller koda-stor eskalerar direkt (409),
// så att nästa kandidats godkännande aldrig ersätter flaggan (tyst godkännande). En textklass prövar nästa kandidat.
// Ett underkänt format är ingen flagga och prövar nästa kandidat i alla klasser. Hela HTTP-hanteraren körs med varje
// nätverksanrop fångat: ingen miljö, inga nycklar, ingen kostnad.

// cloud/projektpr.py STYRFLAGGA, utan prefixet "växeln HTTP 409 internt_fel: " som klienten lägger till.
const STYRFLAGGA = /^([a-z0-9_]+\/[A-Za-z0-9._:-]+): governance_escalation: (\[GOVERNANCE_FLAG\].*)$/s;
const FLAGGA = "[GOVERNANCE_FLAG] Regel: projects.isolation_required. Belägg: diffen rör ett annat projekt.";
const TASK = "5b1e0a52-1f7e-4b55-9a4e-3a0c3f2d9e01";

async function hanterare(): Promise<(req: Request) => Promise<Response>> {
  let handler: ((req: Request) => Promise<Response>) | undefined;
  const originalGet = Deno.env.get, originalServe = Deno.serve;
  try {
    Deno.env.get = (name: string) => ({ SUPABASE_URL: "https://db.invalid", SUPABASE_SERVICE_ROLE_KEY: "test-only" }[name]);
    Deno.serve = ((h: unknown) => { handler = h as typeof handler; }) as typeof Deno.serve;
    await import("./index.ts?styrflagga_klass_fixture=" + crypto.randomUUID());
  } finally {
    Deno.env.get = originalGet; Deno.serve = originalServe;
  }
  assert(handler);
  return handler!;
}

type Utfall = { status: number; body: Record<string, unknown>; modeller: string[]; rader: Record<string, unknown>[] };

/** Första modellen (med kvitto, alltså rankad först) svarar `forsta`; den andra godkänner med ett giltigt JSON-block. */
async function kor(handler: (req: Request) => Promise<Response>, klass: string, forsta: string,
                   kraverJson = false, pant?: { events: any[]; gates: number; gammal: boolean; planering?: boolean },
                   forstaStopp = "end_turn", planeringspris = pant?.planering === true,
                   svarFor: Record<string, () => Response> = {}): Promise<Utfall> {
  const keyEpoch = new Date(Date.now() - 3_600_000).toISOString();
  const modeller: string[] = [];
  const rader: Record<string, unknown>[] = [];
  let n = 0;
  const originalFetch = globalThis.fetch;
  globalThis.fetch = (async (url: string | URL | Request, init: RequestInit = {}) => {
    const address = String(url);
    if (address === "https://api.anthropic.com/v1/messages") {
      const model = JSON.parse(String(init.body)).model as string;
      modeller.push(model);
      if (svarFor[model]) return svarFor[model]();
      const text = model === "claude-flagga" ? forsta : "Godkänt.\n```json\n{\"godkand\": true}\n```";
      return Response.json({ content: [{ type: "text", text }], stop_reason: model === "claude-flagga" ? forstaStopp : "end_turn",
        usage: { input_tokens: 10, output_tokens: 5 } });
    }
    assert(address.startsWith("https://db.invalid/rest/v1/"), "oväntad adress: " + address);
    const u = new URL(address);
    const path = u.pathname.split("/").pop()!;
    if (pant && path === "agent_events") pant.events.push(JSON.parse(String(init.body)));
    if (pant && path === "zeus_modellanslutning_gate") {
      const first = JSON.parse(String(init.body)).p_model === "claude-flagga";
      return Response.json({ allowed: !first || ++pant.gates === 1, status: "available" });
    }
    if (pant && path === "zeus_modellanslutning_kandidat") {
      const rpc = JSON.parse(String(init.body));
      return Response.json({ allowed: !pant.gammal && rpc.p_topp === true && rpc.p_klass === "skriva" });
    }
    if (pant && ["zeus_modellanslutning_opgate", "zeus_modellanslutning_rapport"].includes(path)) {
      return Response.json({ allowed: true });
    }
    if (path === "agent_events") return new Response(null, { status: 204 });
    if (path === "zeus_edge_read_secret_bunden") return Response.json("fake-provider-key");
    if (init.method === "PATCH") {
      const id = u.searchParams.get("id")?.replace(/^eq\./, "") ?? "";
      const rad = rader.find((r) => r.id === id) ?? {};
      Object.assign(rad, JSON.parse(String(init.body)));
      return Response.json([rad]);
    }
    if (path === "zeus_vaxel_reservera_324") {
      const p = JSON.parse(String(init.body));
      const rad = { ...p.p_rad, status: "reserverad", id: `rad-${++n}`,
        pris_snapshot: { sek_per_mtok_in: 10, sek_per_mtok_out: 30 } };
      rader.push(rad);
      return Response.json({ duplicate: false, v5: false, request_key: p.p_request_key, request_sha256: p.p_request_sha256,
        forsok: p.p_forsok, http_id: p.p_http_id, ordinal: p.p_forsok, rad });
    }
    if (path === "zeus_vaxel_log" && init.method !== "POST") {
      if (u.searchParams.get("status") === "eq.reserverad") return Response.json([]);
      const model = u.searchParams.get("model")?.replace(/^eq\./, "");
      return Response.json(model !== "claude-flagga" ? [] : [{ id: "kvitto", workspace_id: "ws", provider: "anthropic",
        model, klass, status: "klar", tokens_out: 1, created_at: new Date(Date.now() - 1000).toISOString(),
        kostnad_sek: 0.01, godkand: null, fel: null, task_id: null }]);
    }
    if (path === "zeus_vaxel_log") {
      rader.push({ ...JSON.parse(String(init.body)), id: `hopp-${++n}` });
      return Response.json([rader.at(-1)]);
    }
    const models = ["claude-flagga", "claude-godkand"];
    if (pant) for (let i=0; i<6; i++) models.push("claude-reserv-"+i);
    const data: Record<string, unknown> = {
      zeus_installningar: pant ? [{nyckel:"vaxel.connection_recovery.v1",varde:true}] : [],
      zeus_workspaces: [{ id: "ws", status: "aktiv", vaxel_pa: true, tillatna_leverantorer: ["anthropic"] }],
      zeus_klasser: [{ max_tokens_tak: 1000, aktiv: true }],
      zeus_routing: models.map((model, i) => ({ ordning: i + 1, provider: "anthropic", model })),
      zeus_model_locks: [], zeus_utredning: [], zeus_byggorder: [],
      zeus_model_prices_idag: [...models, ...(planeringspris ? [PLANERINGSMODELL.model] : [])].map((model) => ({ provider: "anthropic", model, aktiv: true,
        sek_per_mtok_in: 10, sek_per_mtok_out: 30 })),
      zeus_providers: [{ id: "anthropic" }],
      zeus_secrets: [{ id: "b1550000-0000-4000-8000-000000000001", kind: "anthropic", status: "ok",
        nyckel_satt_den: keyEpoch, senast_kontrollerad: keyEpoch }],
    };
    assert(path in data, "oväntat databasanrop: " + path);
    return Response.json(data[path]);
  }) as typeof fetch;
  try {
    const response = await handler(new Request("https://edge.invalid", { method: "POST",
      headers: { Authorization: "Bearer test-only" },
      body: JSON.stringify({ contract_version: 2, ...(pant ? {kritisk:true} : {}), workspace: "zeus", klass, task_id: TASK,
        idempotency_key: `styrflagga-${klass}-${crypto.randomUUID()}`, trace_id: "styrflagga-trace", prompt_version: "test",
        exekverare: "test", ...(kraverJson ? { kraver_json_block: true } : {}),
        request: { max_tokens: 100, messages: [{ role: "user", content: "granska diffen" }] } }),
    }));
    return { status: response.status, body: await response.json(), modeller, rader };
  } finally { globalThis.fetch = originalFetch; }
}

Deno.test("styrflagga: granska och kodning eskalerar direkt, en textklass prövar nästa kandidat", async (t) => {
  assert.deepEqual(STYRFLAGGA_ESKALERAR, ["granska", "koda-liten", "koda-stor"]);
  assert(!styrflaggaEskalerar("skriva") && !styrflaggaEskalerar("planera") && !styrflaggaEskalerar("sammanfatta"));
  const handler = await hanterare();
  for (const klass of STYRFLAGGA_ESKALERAR) {
    await t.step(`${klass}: första flaggar, andra skulle godkänna -> 409 underkänt, inget tyst godkännande`, async () => {
      const u = await kor(handler, klass, FLAGGA);
      assert.equal(u.status, 409, JSON.stringify(u.body));
      assert.equal(u.body.fel, "internt_fel");
      assert.deepEqual(u.modeller, ["claude-flagga"], "nästa kandidat får inte anropas efter en flagga");
      const meddelande = String(u.body.meddelande);
      const m = STYRFLAGGA.exec(meddelande);
      assert(m, meddelande);
      assert.equal(m![1], "anthropic/claude-flagga");
      assert(m![2].startsWith("[GOVERNANCE_FLAG] Regel: projects.isolation_required"));
      // 384:s position('governance_escalation: [GOVERNANCE_FLAG]' in error) hittar flaggan.
      assert(meddelande.includes("governance_escalation: [GOVERNANCE_FLAG]"));
      const flaggrad = u.rader.find((r) => r.model === "claude-flagga" && r.status === "fel");
      assert(flaggrad && String(flaggrad.fel).startsWith("governance_escalation: [GOVERNANCE_FLAG]"));
    });
  }
  await t.step("skriva (text): första flaggar, andra godkänner -> 200 från den andra", async () => {
    const u = await kor(handler, "skriva", FLAGGA);
    assert.equal(u.status, 200, JSON.stringify(u.body));
    assert.deepEqual(u.modeller, ["claude-flagga", "claude-godkand"]);
    assert.equal(u.body.model, "claude-godkand");
  });
  for (const klass of [...STYRFLAGGA_ESKALERAR, "skriva"]) {
    await t.step(`${klass}: ett underkänt format (ingen flagga) prövar nästa kandidat`, async () => {
      const u = await kor(handler, klass, "Inget JSON-block här.", true);
      assert.equal(u.status, 200, JSON.stringify(u.body));
      assert.deepEqual(u.modeller, ["claude-flagga", "claude-godkand"]);
      assert.equal(u.body.model, "claude-godkand");
      const formrad = u.rader.find((r) => r.model === "claude-flagga" && r.status === "fel");
      assert(formrad && /ogiltigt strukturerat svar/.test(String(formrad.fel)));
    });
  }
});

Deno.test("Pant: sju nekade reserver med gamla grinden, kritisk skriva når topp två med recovery", async () => {
  const handler = await hanterare();
  const old = await kor(handler, "skriva", "", false, {events:[], gates:0, gammal:true});
  assert.equal(old.status, 409, JSON.stringify(old));
  assert.equal(old.rader.filter(x => x.fel === "policy" && x.model !== PLANERINGSMODELL.model).length, 7);
  const pant = {events:[] as any[], gates:0, gammal:false};
  const result = await kor(handler, "skriva", "", false, pant);
  assert.equal(result.status, 200, JSON.stringify(result));
  // Toppvägarna har fast plats, så den andra vägen svarar när den första nekas. Planeringsmodellen saknar pris här
  // (läget före 519) och hoppas över utan att stoppa anropet.
  assert.deepEqual(result.modeller, ["claude-godkand"]);
  assert(result.rader.some(x => x.model === PLANERINGSMODELL.model && x.status === "hoppad"), JSON.stringify(result.rader));
  assert(pant.events.some(e => e.event_type === "modellval" &&
    e.data.hoppade?.some((h: any) => h.orsak === "anslutningen väntar på kontrollprov eller avstämning")));
});

Deno.test("kritisk skriva med pris för planeringsmodellen: Fable anropas, och en vanlig skriva gör det aldrig", async () => {
  const handler = await hanterare();
  const pant = {events:[] as any[], gates:0, gammal:false, planering:true};
  const kritisk = await kor(handler, "skriva", "", false, pant);
  assert.equal(kritisk.status, 200, JSON.stringify(kritisk));
  assert.deepEqual(kritisk.modeller, [PLANERINGSMODELL.model]);
  const vanlig = await kor(handler, "skriva", "Klart.", false, undefined, "end_turn", true);
  assert.equal(vanlig.status, 200, JSON.stringify(vanlig));
  assert(!vanlig.modeller.includes(PLANERINGSMODELL.model));
  assert(!vanlig.rader.some(x => x.model === PLANERINGSMODELL.model), "Fable är ingen kandidat i vanlig skriva");
});

Deno.test("planeringsmodellen avböjer eller nekar anropet: toppklassen svarar, och raden är aldrig klar", async (t) => {
  const handler = await hanterare();
  const nekat = (status: number) => () => Response.json({ type: "error", error: { type: "invalid_request_error", message: "nekat" } }, { status });
  const fall: [string, () => Response, number, RegExp][] = [
    // 10 in à 10 kr och 5 ut à 30 kr per miljon tokens = 0,00025 kr, avrundat uppåt till 0,0003.
    ["refusal", () => Response.json({ content: [], stop_reason: "refusal", usage: { input_tokens: 10, output_tokens: 5 } }), 0.0003, /avböjde/],
    ["400", nekat(400), 0, /400/],
    ["404", nekat(404), 0, /404/],
    ["422", nekat(422), 0, /422/],
  ];
  for (const [namn, svar, kostnad, fel] of fall) {
    await t.step(namn, async () => {
      const u = await kor(handler, "skriva", "", false, { events: [], gates: 0, gammal: false, planering: true },
        "end_turn", true, { [PLANERINGSMODELL.model]: svar });
      assert.equal(u.status, 200, JSON.stringify(u.body));
      assert.equal(u.modeller[0], PLANERINGSMODELL.model);
      assert.equal(u.modeller.length, 2, "exakt en reserv");
      assert.equal(u.body.model, u.modeller[1]);
      assert.notEqual(u.body.model, PLANERINGSMODELL.model);
      const rad = u.rader.find((r) => r.model === PLANERINGSMODELL.model && r.status !== "hoppad")!;
      assert.equal(rad.status, "fel");
      assert.equal(rad.kostnad_sek, kostnad);
      assert.match(String(rad.fel), fel);
    });
  }
  for (const klass of ["granska", "skriva"]) {
    await t.step(`${klass}: en annan modell som avböjer byts inte, som förut`, async () => {
      const u = await kor(handler, klass, "", false, undefined, "refusal", true);
      assert.equal(u.status, 200, JSON.stringify(u.body));
      assert.deepEqual(u.modeller, ["claude-flagga"]);
      assert.equal(u.body.stop_reason, "refusal");
    });
  }
  await t.step("en annan Anthropicmodell som nekar med 400 byts inte, som förut", async () => {
    const u = await kor(handler, "skriva", "", false, undefined, "end_turn", true, { "claude-flagga": nekat(400) });
    assert.equal(u.status, 502, JSON.stringify(u.body));
    assert.deepEqual(u.modeller, ["claude-flagga"]);
  });
});

// 18/12: Haikus förbedömning av rökprovets nattmarkör klipptes vid max_tokens direkt efter markören
// ("[GOVERNANCE_FLAG]\n\n**Regel:**") och öppnade ett ägarärende utan regel eller belägg.
const AVKLIPPT = "[GOVERNANCE_FLAG]\n\n**Regel:**";
// 19/12: samma förbedömning hann skriva en regel men klipptes före belägget.
const AVKLIPPT_REGEL = "[GOVERNANCE_FLAG]\n**Regel:** `explicit_caps_are_absolute` och `purchases_remain";
Deno.test("avklippt styrflagga: vid max_tokens gäller flaggan bara med ett belägg som har innehåll", () => {
  assert(avklipptStyrflagga(AVKLIPPT, "max_tokens"));
  assert(avklipptStyrflagga(AVKLIPPT_REGEL, "max_tokens"), "regel utan belägg är avklippt");
  assert(avklipptStyrflagga("[GOVERNANCE_FLAG]", "max_tokens"));
  assert(avklipptStyrflagga("[GOVERNANCE_FLAG] Regel: projects.isolation_required", "max_tokens"));
  assert(avklipptStyrflagga("[GOVERNANCE_FLAG] Regelbrott", "max_tokens"));
  assert(avklipptStyrflagga("[GOVERNANCE_FLAG]\n\n**Regel:** x\n\n**Belägg:**", "max_tokens"), "tomt belägg");
  assert(avklipptStyrflagga("[GOVERNANCE_FLAG]\n**Belägget:**\n**Rekommendation:**", "max_tokens"));
  assert(!avklipptStyrflagga(FLAGGA, "max_tokens"), "belägg med innehåll är en flagga");
  assert(!avklipptStyrflagga("[GOVERNANCE_FLAG]\n**Regel:** x\n**Belägget:** diffen rör Pant", "max_tokens"));
  assert(!avklipptStyrflagga("[GOVERNANCE_FLAG] Rule: x. Evidence: touches another project", "max_tokens"));
  assert(!avklipptStyrflagga("[GOVERNANCE_FLAG] Regel: x. Bevis: uppgiften köper en tjänst", "max_tokens"));
  assert(!avklipptStyrflagga("[GOVERNANCE_FLAG]\n**BELÄGG:** köp utan tak", "max_tokens"), "versaler");
  assert(!avklipptStyrflagga("[GOVERNANCE_FLAG]\n**Belägg**\nDet här rör Pant", "max_tokens"), "rubrik och ny rad");
  assert(!avklipptStyrflagga("[GOVERNANCE_FLAG]\n**Belägg** - Det här rör Pant", "max_tokens"), "bindestreck");
  assert(!avklipptStyrflagga("[GOVERNANCE_FLAG]\n**Belägg** – Det här rör Pant", "max_tokens"), "tankstreck");
  assert(avklipptStyrflagga("[GOVERNANCE_FLAG]\n**Regel:** x\n**Belägg**\n", "max_tokens"), "tom rubrik med ny rad");
  assert(avklipptStyrflagga("[GOVERNANCE_FLAG] Regel: x. Underlagsfel och bevisligen", "max_tokens"), "ord som bara börjar likt");
  assert(!avklipptStyrflagga(AVKLIPPT, "end_turn"), "ett avslutat svar är alltid en flagga");
  assert(!avklipptStyrflagga(AVKLIPPT_REGEL, "end_turn"));
  assert(!avklipptStyrflagga(AVKLIPPT, null));
});

Deno.test("avklippt styrflagga: textklass prövar nästa kandidat utan flaggmarkör, eskalerande klasser oförändrade", async (t) => {
  const handler = await hanterare();
  for (const klass of ["skriva", "klassa"]) {
    await t.step(`${klass}: avklippt flagga -> nästa kandidat, raden bär ingen markör`, async () => {
      const u = await kor(handler, klass, AVKLIPPT, false, undefined, "max_tokens");
      assert.equal(u.status, 200, JSON.stringify(u.body));
      assert.deepEqual(u.modeller, ["claude-flagga", "claude-godkand"]);
      const rad = u.rader.find((r) => r.model === "claude-flagga" && r.status === "fel");
      assert(rad, JSON.stringify(u.rader));
      const fel = String(rad!.fel);
      assert(fel.includes("avklippt_styrflagga"), fel);
      assert(fel.includes("Regel"), "flaggans text står kvar för spårbarhet");
      // 472:s utlösare (zeus_styrflagga_472) matchar dessa två; ingen av dem får stå i raden.
      assert(!fel.includes("[GOVERNANCE_FLAG]") && !fel.includes("governance_escalation"), fel);
    });
  }
  for (const klass of STYRFLAGGA_ESKALERAR) {
    await t.step(`${klass}: avklippt flagga eskalerar fortfarande direkt`, async () => {
      const u = await kor(handler, klass, AVKLIPPT, false, undefined, "max_tokens");
      assert.equal(u.status, 409, JSON.stringify(u.body));
      assert.deepEqual(u.modeller, ["claude-flagga"]);
      assert(String(u.body.meddelande).includes("governance_escalation: [GOVERNANCE_FLAG]"));
    });
  }
  for (const klass of ["skriva", "klassa"]) {
    await t.step(`${klass}: regel utan belägg vid max_tokens -> nästa kandidat utan markör`, async () => {
      const u = await kor(handler, klass, AVKLIPPT_REGEL, false, undefined, "max_tokens");
      assert.equal(u.status, 200, JSON.stringify(u.body));
      assert.deepEqual(u.modeller, ["claude-flagga", "claude-godkand"]);
      const fel = String(u.rader.find((r) => r.model === "claude-flagga" && r.status === "fel")!.fel);
      assert(fel.includes("avklippt_styrflagga") && fel.includes("explicit_caps_are_absolute"), fel);
      assert(!fel.includes("[GOVERNANCE_FLAG]") && !fel.includes("governance_escalation"), fel);
    });
  }
  await t.step("klassa: dubbel markör i avklippt flagga lämnar ingen markör i raden", async () => {
    const u = await kor(handler, "klassa", AVKLIPPT_REGEL + " [GOVERNANCE_FLAG] [governance_flag] Governance_Escalation",
      false, undefined, "max_tokens");
    assert.equal(u.status, 200, JSON.stringify(u.body));
    const fel = String(u.rader.find((r) => r.model === "claude-flagga" && r.status === "fel")!.fel);
    assert(!fel.includes("[GOVERNANCE_FLAG]") && !fel.toLowerCase().includes("governance_escalation"), fel);
  });
  await t.step("skriva: fullständig flagga vid max_tokens är fortfarande en flagga", async () => {
    const u = await kor(handler, "skriva", FLAGGA, false, undefined, "max_tokens");
    assert.equal(u.status, 200, JSON.stringify(u.body));
    const rad = u.rader.find((r) => r.model === "claude-flagga" && r.status === "fel");
    assert(rad && String(rad.fel).startsWith("governance_escalation: [GOVERNANCE_FLAG]"));
  });
});
