// Prov för provbänkens anrop med låtsad databas och låtsad Växel. Inga riktiga anrop görs.
import assert from "node:assert/strict";
import { kor, ORIGIN, type Uppgift } from "./anropa.ts";

const UPPGIFTER: Uppgift[] = [
  { id: "liten-a", klass: "koda-liten", prompt: "Skriv a" },
  { id: "liten-b", klass: "koda-liten", prompt: "Skriv b" },
];
const KAND = [{ provider: "mistral", model: "m-1", ordning: 1 }, { provider: "deepinfra", model: "k-3", ordning: 2 },
  { provider: "anthropic", model: "c-1", ordning: 3 }];

type Anrop = { url: string; body: Record<string, unknown> };
function varld(svar: (b: Record<string, unknown>, las: Record<string, unknown> | null) => Response | Promise<Response>,
  kandidater: unknown = KAND, implementerade: string[] = ["anthropic", "mistral"]) {
  const logg: Anrop[] = [];
  let las: Record<string, unknown> | null = null;
  const hamta = async (url: string, init: RequestInit) => {
    const body = JSON.parse(String(init.body ?? "{}"));
    logg.push({ url: url.replace(ORIGIN, ""), body });
    const h = init.headers as Record<string, string>;
    assert.equal(h.Authorization, "Bearer hemlig-nyckel");
    if (url.endsWith("/rpc/zeus_provbank_kandidater")) return Response.json(body.p_klass === "koda-liten" ? kandidater : []);
    if (url.endsWith("/rpc/zeus_vaxel_implementerade")) return Response.json(implementerade);
    if (url.endsWith("/rpc/zeus_provbank_las")) { las = body; return Response.json({ ok: true }); }
    if (url.endsWith("/rpc/zeus_provbank_las_slapp")) { las = null; return Response.json(1); }
    if (url.endsWith("/functions/v1/vaxel")) return await svar(body, las);
    throw new Error("oväntat anrop " + url);
  };
  return { hamta, logg };
}
const ok = (b: Record<string, unknown>, las: Record<string, unknown> | null, kostnad = 0.4) => Response.json({
  contract_version: 2, anrop_id: "11111111-1111-4111-8111-111111111111", provider: las?.p_provider, model: las?.p_model,
  content: [{ type: "text", text: "```python\nx = 1\n```" }], kostnad_sek: kostnad, klass: b.klass });
const bas = { key: "hemlig-nyckel", korning: "77-1", takSek: 50, uppgifter: UPPGIFTER };

Deno.test("provbank: varje körbar kandidat får varje uppgift, låst till sin modell", async () => {
  const v = varld((b, las) => ok(b, las));
  const ut = await kor({ ...bas, hamta: v.hamta });
  const vaxel = v.logg.filter((a) => a.url === "/functions/v1/vaxel");
  assert.equal(vaxel.length, 4);
  for (const a of vaxel) {
    assert.equal(a.body.workspace, "provbank");
    assert.equal(a.body.exekverare, "provbank");
    assert.equal((a.body.request as { max_tokens: number }).max_tokens, 2000);
    assert.ok(!JSON.stringify(a.body).includes("unittest"));
  }
  // Låset sätts före varje anrop och släpps sist.
  const ordning = v.logg.map((a) => a.url.split("/").pop());
  assert.equal(ordning.filter((x) => x === "zeus_provbank_las").length, 4);
  for (let i = 0; i < ordning.length; i++) if (ordning[i] === "vaxel") assert.equal(ordning[i - 1], "zeus_provbank_las");
  assert.equal(ordning.at(-1), "zeus_provbank_las_slapp");
  assert.equal(ut.rader.filter((r) => r.status === "svar").length, 4);
  assert.equal(ut.forbrukat_sek, 1.6);
  assert.equal(ut.stoppad, null);
});

Deno.test("provbank: en leverantör utan kod i Växeln bokförs som ej körbar utan något anrop", async () => {
  const v = varld((b, las) => ok(b, las));
  const ut = await kor({ ...bas, hamta: v.hamta });
  const utan = ut.rader.filter((r) => r.provider === "deepinfra");
  assert.equal(utan.length, 2);
  assert.ok(utan.every((r) => r.status === "fel" && r.fel === "Växeln har ingen kod för leverantören" && r.kostnad_sek === 0));
  assert.ok(!v.logg.some((a) => a.url.endsWith("zeus_provbank_las") && a.body.p_provider === "deepinfra"));
});

Deno.test("provbank: taket stoppar fler anrop, och resten bokförs som ej prövad", async () => {
  const v = varld((b, las) => ok(b, las, 0.6));
  const ut = await kor({ ...bas, takSek: 1, hamta: v.hamta });
  assert.equal(v.logg.filter((a) => a.url === "/functions/v1/vaxel").length, 2);   // 0,6 + 0,6 >= 1
  assert.equal(ut.forbrukat_sek, 1.2);
  assert.equal(ut.rader.filter((r) => r.fel === "ej prövad: taket nåddes").length, 2);
  for (const tak of [0, -1, 51, Number.NaN]) await assert.rejects(kor({ ...bas, takSek: tak, hamta: v.hamta }));
});

Deno.test("provbank: rökprovet gör ett enda anrop", async () => {
  const v = varld((b, las) => ok(b, las));
  const ut = await kor({ ...bas, max: 1, hamta: v.hamta });
  assert.equal(v.logg.filter((a) => a.url === "/functions/v1/vaxel").length, 1);
  assert.equal(ut.rader.filter((r) => r.status === "svar").length, 1);
  assert.equal(ut.rader.filter((r) => r.fel === "ej prövad: körningen var begränsad").length, 3);
});

Deno.test("provbank: ett svar från en annan modell än den låsta är ett fel, men kostnaden räknas", async () => {
  const v = varld((b) => Response.json({ anrop_id: "22222222-2222-4222-8222-222222222222", provider: "anthropic",
    model: "en-annan", content: [{ type: "text", text: "x" }], kostnad_sek: 0.3, klass: b.klass }));
  const ut = await kor({ ...bas, max: 1, hamta: v.hamta });
  const r = ut.rader.find((x) => x.anrop_id)!;
  assert.equal(r.status, "fel");
  assert.match(r.fel!, /inte den låsta modellen/);
  assert.equal(r.text, null);
  assert.equal(ut.forbrukat_sek, 0.3);
});

Deno.test("provbank: en nekad begäran är ett fel utan omförsök; ett osäkert anrop stoppar bara den leverantören", async () => {
  let n = 0;
  const nekad = varld(() => { n++; return Response.json({ fel: "budget_slut", anrop_id: null }, { status: 409 }); });
  let ut = await kor({ ...bas, hamta: nekad.hamta });
  assert.equal(n, 4);                                    // varje par prövas en gång, aldrig två
  assert.ok(ut.rader.filter((r) => r.provider !== "deepinfra").every((r) => r.fel === "Växeln svarade 409: budget_slut"));
  assert.equal(ut.stoppad, null);

  // Mistral ger 502 vid första anropet; Anthropic svarar. Mistral prövas inte mer, Anthropic får båda uppgifterna.
  n = 0;
  const osaker = varld((b, las) => {
    n++;
    return las?.p_provider === "mistral" ? Response.json({ fel: "leverantor_fel" }, { status: 502 }) : ok(b, las);
  });
  ut = await kor({ ...bas, hamta: osaker.hamta });
  assert.equal(n, 3);
  assert.equal(ut.stoppad, null);
  const mistral = ut.rader.filter((r) => r.provider === "mistral");
  assert.equal(mistral.filter((r) => r.provad).length, 1);
  assert.equal(mistral.filter((r) => r.fel === "ej prövad: mistral gav ett osäkert anrop (HTTP 502)").length, 1);
  assert.equal(ut.rader.filter((r) => r.provider === "anthropic" && r.status === "svar").length, 2);

  // Tidsgräns: samma sak, bara den leverantören.
  n = 0;
  const tyst = varld((b, las) => { n++; if (las?.p_provider === "mistral") throw new Error("timeout"); return ok(b, las); });
  ut = await kor({ ...bas, hamta: tyst.hamta });
  assert.equal(n, 3);
  assert.equal(ut.stoppad, null);
  assert.ok(ut.rader.some((r) => r.fel === "ej prövad: mistral gav ett osäkert anrop (tidsgräns eller nätfel)"));
  assert.equal(osaker.logg.at(-1)!.url, "/rest/v1/rpc/zeus_provbank_las_slapp");   // låset släpps också efter ett stopp
});

Deno.test("provbank: tre leverantörer med osäkra anrop stoppar hela körningen", async () => {
  const fyra = [{ provider: "mistral", model: "m-1", ordning: 1 }, { provider: "openai", model: "o-1", ordning: 2 },
    { provider: "moonshot", model: "k-3", ordning: 3 }, { provider: "anthropic", model: "c-1", ordning: 4 }];
  let n = 0;
  const v = varld(() => { n++; return Response.json({ fel: "leverantor_fel" }, { status: 502 }); }, fyra,
    ["mistral", "openai", "moonshot", "anthropic"]);
  const ut = await kor({ ...bas, hamta: v.hamta });
  assert.equal(n, 3);                                    // den fjärde leverantören anropas aldrig
  assert.match(ut.stoppad!, /^3 leverantörer gav osäkra anrop/);
  assert.ok(ut.rader.filter((r) => r.provider === "anthropic").every((r) => r.provad === false && r.fel?.startsWith("ej prövad: 3 leverantörer")));
  assert.equal(ut.rader.length, 8);                       // varje par har en rad
});

Deno.test("provbank: ett svar utan kostnad stoppar bara den leverantören", async () => {
  let n = 0;
  const v = varld((b, las) => {
    n++;
    if (las?.p_provider === "mistral") return Response.json({ contract_version: 2, anrop_id: "11111111-1111-4111-8111-111111111111",
      provider: "mistral", model: "m-1", content: [] });
    return ok(b, las);
  });
  const ut = await kor({ ...bas, hamta: v.hamta });
  assert.equal(n, 3);
  assert.equal(ut.stoppad, null);
  assert.ok(ut.rader.some((r) => r.fel === "ej prövad: mistral gav ett osäkert anrop (svaret saknade kostnad)"));
});

Deno.test("provbank: kandidater med oväntad form stoppar körningen innan något anrop, och svarsfilen skrivs", async () => {
  for (const trasig of [[{ provider: "mistral" }], [{ provider: "a b", model: "x" }], { rader: [] }]) {
    const v = varld((b, las) => ok(b, las), trasig);
    // Körningen stoppas utan något anrop, men svarsfilen skrivs ändå (inget betalt går förlorat).
    const ut = await kor({ ...bas, hamta: v.hamta });
    assert.ok(ut.stoppad && ut.stoppad.includes("kandidaterna"));
    assert.equal(ut.rader.length, 0);
    assert.equal(v.logg.filter((a) => a.url === "/functions/v1/vaxel").length, 0);
  }
  await assert.rejects(kor({ ...bas, korning: "../x", hamta: varld((b, las) => ok(b, las)).hamta }));
});

Deno.test("provbank: nyckeln förekommer aldrig i svarsfilen", async () => {
  const v = varld((b, las) => ok(b, las));
  const ut = await kor({ ...bas, hamta: v.hamta });
  assert.ok(!JSON.stringify(ut).includes("hemlig-nyckel"));
});

Deno.test("provbank: ett fel mitt i körningen behåller betalda svar och ger varje par en rad", async () => {
  const v = varld((b, las) => ok(b, las));
  let lasAnrop = 0;
  const hamta = async (url: string, init: RequestInit) => {
    if (url.endsWith("/rpc/zeus_provbank_las") && ++lasAnrop === 2) return new Response("fel", { status: 503 });
    return await v.hamta(url, init);
  };
  const ut = await kor({ ...bas, hamta });
  assert.equal(ut.rader.filter((r) => r.status === "svar").length, 1, "det första, betalda svaret finns kvar");
  assert.equal(ut.forbrukat_sek, 0.4);
  assert.ok(ut.stoppad && ut.stoppad.includes("låset kunde inte sättas"));
  // 2 uppgifter × 3 kandidater, varje par exakt en gång.
  const par = new Set(ut.rader.map((r) => `${r.uppgift}|${r.provider}|${r.model}`));
  assert.equal(par.size, ut.rader.length);
  assert.equal(ut.rader.length, 6);
  assert.equal(v.logg.filter((a) => a.url === "/functions/v1/vaxel").length, 1, "inget anrop efter stoppet");
});

Deno.test("provbank: kandidatlistan som fallerar ger en svarsfil i stället för ett avbrott", async () => {
  const hamta = async (url: string) => {
    if (url.endsWith("/rpc/zeus_provbank_kandidater")) return new Response("fel", { status: 500 });
    if (url.endsWith("/rpc/zeus_provbank_las_slapp")) return Response.json(1);
    throw new Error("oväntat anrop " + url);
  };
  const ut = await kor({ ...bas, hamta });
  assert.ok(ut.stoppad && ut.stoppad.includes("kandidaterna"));
  assert.equal(ut.rader.length, 0);
});

Deno.test("provbank: ett skickat anrop är prövat också utan svar; ej prövade är det inte", async () => {
  let n = 0;
  const v = varld((b, las) => { if (++n === 1) throw new Error("tidsgräns"); return ok(b, las); });
  const ut = await kor({ ...bas, hamta: v.hamta });
  const forsta = ut.rader.find((r) => r.status === "fel" && r.fel?.startsWith("osäkert"));
  assert.ok(forsta && forsta.provad === true && forsta.anrop_id === null);
  assert.ok(ut.rader.filter((r) => r.fel?.startsWith("ej prövad")).every((r) => r.provad === false));
  assert.ok(ut.rader.filter((r) => r.status === "svar").every((r) => r.provad === true));
});
