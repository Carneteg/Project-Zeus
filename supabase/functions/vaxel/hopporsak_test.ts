// M1: varje hopp i Växeln bär en orsakskod ur den fasta listan HOPP_ORSAKER (i DB-fältet fel).
import assert from "node:assert/strict";
import { arKandHoppOrsak, hoppOrsakKod, HOPP_ORSAKER } from "./core.ts";

Deno.test("HOPP_ORSAKER är den fasta listan verktyg/format/policy/anslutning/kvot", () => {
  assert.deepEqual([...HOPP_ORSAKER], ["verktyg", "format", "policy", "anslutning", "kvot"]);
});

Deno.test("hoppOrsakKod mappar kända fri-textorsaker till listan", () => {
  assert.equal(hoppOrsakKod("output_config stöds inte i OpenAI-formatet"), "format");
  assert.equal(hoppOrsakKod("systemprompten innehåller annat än text"), "format");
  assert.equal(hoppOrsakKod("ett verktygssvar innehåller annat än text"), "verktyg");
  assert.equal(hoppOrsakKod("gpt-6-luna tar inte verktyg i Chat Completions (kräver OpenAI:s Responses API)"), "verktyg");
  assert.equal(hoppOrsakKod("tool_choice auto stöds inte i OpenAI-formatet"), "verktyg");
  assert.equal(hoppOrsakKod("leverantören är inte tillåten i arbetsytan"), "policy");
  assert.equal(hoppOrsakKod("utanför las_familjer"), "policy");
  assert.equal(hoppOrsakKod("unacknowledged_recent_failure"), "policy");
  assert.equal(hoppOrsakKod("modellen saknar aktivt pris"), "policy");
  assert.equal(hoppOrsakKod("budgeten räcker inte för toppmodellen"), "kvot");
  assert.equal(hoppOrsakKod("saldo_slut"), "kvot");
  assert.equal(hoppOrsakKod("taktgrans"), "kvot");
  assert.equal(hoppOrsakKod("anthropic saknar krediter; prövas igen efter 60 min eller vid Kontrollera igen"), "kvot");
  assert.equal(hoppOrsakKod("tillgänglighetsbeslutet återkallades eller löpte ut före transport"), "anslutning");
  assert.equal(hoppOrsakKod("anthropic kunde inte anropas (se hoppade)"), "anslutning");
  assert.equal(hoppOrsakKod("connection_unavailable"), "anslutning");
  assert.equal(hoppOrsakKod("reservmodellen saknar verifierad behörighet för arbetsrollen"), "policy");
  assert.equal(hoppOrsakKod("Vertex-nyckelns private_key saknas eller har fel format"), "policy");
});

Deno.test("hoppOrsakKod ger alltid en känd kod (även okänd text → policy)", () => {
  for (const s of ["", "okänt fel XYZ", "something weird", "fel_nyckel"]) {
    const k = hoppOrsakKod(s);
    assert.ok(arKandHoppOrsak(k), k);
  }
});

Deno.test("index.ts skip kodar DB-fel men behåller fri text i rejectCandidate och hoppade", async () => {
  const src = await Deno.readTextFile(new URL("./index.ts", import.meta.url));
  assert.match(src, /hoppOrsakKod\(orsak\)/);
  assert.match(src, /fel:\s*kod/);
  assert.match(src, /rejectCandidate\(route,\s*orsak\)/);
  assert.doesNotMatch(src, /rejectCandidate\(route,\s*kod\)/);
  // hoppade ska behålla fri text (orsak), inte kod
  assert.match(src, /hoppade\.push\(\{ provider: route\.provider, model: route\.model, orsak \}\)/);
});
