// X7 fall 2 (docs/zeus/BYGGPLAN.json): ett giltigt modellsvar avvisades av Växelns formkontroll 27/11.
// 14:44: omplaneringen ([OMPLANERA], agentloop med verktyg) nekades med "ogiltigt strukturerat svar: saknar JSON-block"
// av sex modeller i fem familjer, eftersom slutsvaret kom som finish_task (tool_use) och textdelen var tom. 19:27:
// verifieringen (utan verktyg) nekades, eftersom dess prompt citerar planens formatinstruktion "mellan ```json och ```".
// Rättat i #1127 och #1135: kravet gäller bara när anroparen sätter kraver_json_block=true. Planens form prövas av
// databasens mottagare (tests/db/incidentprov_907_fall2.sql).
// Provet kör Växelns eget beslut (anropKraverJsonBlock och struktureratSvarBeslut, som index.ts) på anropen och svaren i
// incidentens form. Körs med: deno test --allow-read tests/x7/ (och av tests/test_incidentprov_x7.py när deno finns).
import {
  anropKraverJsonBlock,
  contentText,
  struktureratSvarBeslut,
  type VaxelRequest,
} from "../../supabase/functions/vaxel/core.ts";

function assert(cond: unknown, msg = "assert"): asserts cond {
  if (!cond) throw new Error(msg);
}

const PLAN = '{"motivering": "Markören skrivs i index.html enligt repot.", "delar": [{"nr": 1, "titel": "Skriv nattens ' +
  'markör", "mal": "Skriv nattens markör i index.html.", "klart_nar": ["Markören finns"], "sokvagar": ["index.html"], ' +
  '"uppskattad_sek": 5, "klass": "koda-liten"}]}';
const FORMAT = "Svara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:";
const FINISH = { name: "finish_task", description: "Avsluta uppdraget", input_schema: { type: "object", properties: {} } };
// De sex modellerna 27/11 14:44 (agent_events 97572–97632).
const MODELLER = [
  "anthropic/claude-opus-5-5",
  "anthropic/claude-sonnet-5-5",
  "openai/gpt-6-luna",
  "mistral/mistral-small-2603",
  "xiaomi_mimo/mimo-v2.6-pro",
  "deepseek/deepseek-flash",
];

function anrop(klass: string, prompt: string, verktyg: boolean, extra: Record<string, unknown> = {}): VaxelRequest {
  const request: Record<string, unknown> = { max_tokens: 4000, messages: [{ role: "user", content: prompt }] };
  if (verktyg) request.tools = [FINISH];
  return { contract_version: 2, workspace: "zeus", klass, kritisk: true, request, ...extra } as unknown as VaxelRequest;
}

// Som index.ts: kravet ur anropet, texten ur svarets innehåll.
function beslut(b: VaxelRequest, innehall: unknown) {
  return struktureratSvarBeslut({
    kraver: anropKraverJsonBlock(b),
    text: contentText(innehall),
    lasStor: b.klass === "las-stor",
    kontrollprov: false,
  });
}

Deno.test("X7 fall 2: omplaneringen i agentloopen nekas inte när slutsvaret kommer som finish_task", () => {
  const b = anrop("skriva", `[TEXTLÄGE] [OMPLANERA x] [KRITISK] Planera om delarna mot repot. ${FORMAT}`, true);
  for (const modell of MODELLER) {
    const svar = [{
      type: "tool_use",
      id: "t1",
      name: "finish_task",
      input: { summary: "Repot är läst.\n```json\n" + PLAN + "\n```" },
    }];
    const r = beslut(b, svar);
    assert(r.krav === false, `${modell}: ett giltigt svar i finish_task fälldes av formkontrollen`);
  }
});

Deno.test("X7 fall 2: verifieringen nekas inte för att prompten citerar planens format", () => {
  const b = anrop("granska", `Verifiera agentens sammanfattning. Uppdraget sa: ${FORMAT} Svara VERIFIERAT eller UNDERKÄNT.`, false);
  for (const modell of MODELLER) {
    const r = beslut(b, [{ type: "text", text: "VERIFIERAT: planen har en del och sökvägen index.html finns." }]);
    assert(r.krav === false, `${modell}: ett giltigt omdöme fälldes av formkontrollen`);
  }
});

Deno.test("X7 fall 2: ett textsvar med planen nekas inte heller utan verktyg", () => {
  const b = anrop("skriva", `[TEXTLÄGE] [BYGGPLAN x] ${FORMAT}`, false);
  const r = beslut(b, [{ type: "text", text: "Motivering.\n```json\n" + PLAN + "\n```" }]);
  assert(r.krav === false);
});

Deno.test("X7 fall 2: kontrollen finns kvar när anroparen uttryckligen kräver blocket", () => {
  const b = anrop("skriva", `[TEXTLÄGE] [BYGGPLAN x] ${FORMAT}`, true, { kraver_json_block: true });
  const ok = beslut(b, [{ type: "text", text: "Motivering.\n```json\n" + PLAN + "\n```" }]);
  assert(ok.krav === true && ok.ok === true, "ett giltigt block godtas när kravet är uttryckligt");
  const saknas = beslut(b, [{ type: "text", text: "Bara en sammanfattning." }]);
  assert(saknas.krav === true && saknas.ok === false && saknas.status === "fel" && saknas.nasta === "fortsatt",
    "ett svar utan block blir fel och nästa kandidat, aldrig klar");
});
