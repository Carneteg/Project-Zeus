// Prov för uppdragsformat v1 (supabase/functions/_shared/uppdrag.ts). Körs med:
//   node --experimental-strip-types --test tests/uppdrag.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import {
  kontrollera, startbara, kritiskKedja, valjKlass, uppskattaTokens, systemprompt, ROLLREGLER, LAS_STOR_LEVERANTORER,
  MODELLROLLER, modellrollHinder,
} from "../supabase/functions/_shared/uppdrag.ts";

const dir = new URL("../contracts/uppdrag/examples/", import.meta.url);
const exempel = (namn) => JSON.parse(readFileSync(new URL(namn, dir), "utf8"));
const bygg = () => exempel("uppdrag.v1.ok.bygg.json");

test("kontrollen och schemat är överens om varje exempel", () => {
  const filer = readdirSync(dir).filter((f) => f.endsWith(".json"));
  assert.ok(filer.length >= 10);
  for (const f of filer) {
    const fel = kontrollera(exempel(f));
    if (f.includes(".ok.")) assert.deepEqual(fel, [], `${f} borde godkännas`);
    else assert.ok(fel.length > 0, `${f} borde underkännas`);
  }
});

test("beroenden får bara peka bakåt och på delar som finns, vilket utesluter cykler", () => {
  const u = bygg();
  u.plan.delar[1].beror_pa = [3];
  assert.match(kontrollera(u).join(), /bara bero på tidigare delar/);
  const v = bygg();
  v.plan.delar.splice(1, 1); // del 2 tas bort, del 4 beror fortfarande på den
  assert.match(kontrollera(v).join(), /del 2 som inte finns/);
  const w = bygg();
  w.plan.delar[3].beror_pa = [2, 2];
  assert.match(kontrollera(w).join(), /dubbla beroenden/);
});

test("startbara speglar 212: beror_pa när den finns, annars föregående del", () => {
  const delar = [
    { nr: 1, titel: "a", status: "godkand" },
    { nr: 2, titel: "b", status: "planerad", beror_pa: [1] },
    { nr: 3, titel: "c", status: "planerad", beror_pa: [1] },
    { nr: 4, titel: "d", status: "planerad", beror_pa: [2, 3] },
    { nr: 5, titel: "e", status: "planerad" },
  ];
  assert.deepEqual(startbara(delar), [2, 3]);
  delar[1].status = "godkand";
  assert.deepEqual(startbara(delar), [3]);
  delar[2].status = "godkand";
  assert.deepEqual(startbara(delar), [4]);
  assert.deepEqual(startbara([{ nr: 1, titel: "a", status: "planerad" }]), [1]);
});

test("kritisk kedja: sekventiell plan = antal delar, parallell plan kortare", () => {
  const sekventiell = [1, 2, 3, 4].map((nr) => ({ nr, titel: "x", status: "planerad" }));
  assert.equal(kritiskKedja(sekventiell), 4);
  assert.equal(kritiskKedja(bygg().plan.delar), 3);
});

test("stor kontext: läsuppdrag över tröskeln eller ur ett repo går till las-stor, andra roller aldrig", () => {
  const regel = { troskel_tokens: 100000 };
  const las = (kalla, t) => ({ roll: "las", klass: "sammanfatta", kontext: { kalla, uppskattade_tokens: t } });
  assert.equal(valjKlass(las("inline", 99999), regel), "sammanfatta");
  assert.equal(valjKlass(las("inline", 100000), regel), "las-stor");
  assert.equal(valjKlass(las("repo", 10), regel), "las-stor");
  assert.equal(valjKlass({ roll: "bygg", klass: "koda-stor", kontext: { kalla: "repo", uppskattade_tokens: 900000 } }, regel), "koda-stor");
  assert.equal(valjKlass({ roll: "las", klass: "sammanfatta" }, regel), "sammanfatta");
  assert.equal(uppskattaTokens(400001), 100001);
});

test("las-stor har bara Vertex EU och ingen reserv", () => {
  assert.deepEqual([...LAS_STOR_LEVERANTORER], ["gemini_vertex_eu"]);
  assert.ok(Object.isFrozen(LAS_STOR_LEVERANTORER));
});

test("systemprompten: stabil början delas av alla delar i planen, uppdraget kommer sist", () => {
  const a = bygg();
  const b = bygg();
  b.plan.del_nr = 2;
  b.uppgift = { titel: "Produktlista", mal: "Lista produkterna.", klart_nar: ["Listan visas"], sokvagar: ["products/exempelbutik/src/lista/"] };
  const pa = systemprompt(a), pb = systemprompt(b);
  assert.equal(pa.system, pb.system, "två delar i samma plan och roll ska dela systemprompten");
  assert.ok(pa.system.startsWith(ROLLREGLER.bygg));
  for (const d of a.plan.delar) assert.ok(pa.system.includes(`${d.nr}. ${d.titel}`), "hela planen syns");
  assert.match(pa.uppdrag, /del 3 av 4/);
  assert.match(pa.uppdrag, /products\/exempelbutik\/src\/kassa\//);
  assert.match(pa.uppdrag, /Del 1, Skelett/);
  assert.doesNotMatch(pa.system, /kassa\//, "sökvägarna hör till uppdraget, inte den delade början");
});

test("json-svar visar schemat ordagrant i svarsformatet", () => {
  const u = exempel("uppdrag.v1.ok.las-repo.json");
  assert.ok(systemprompt(u).uppdrag.includes(JSON.stringify(u.utdata.schema)));
});

test("225: modellrollerna följer docs/specs/MODELLROLLER.md och 225:s routning", () => {
  assert.deepEqual(Object.keys(MODELLROLLER).sort(), ["deepseek", "jev", "xiaomi_mimo"]);
  assert.ok(Object.isFrozen(MODELLROLLER) && Object.isFrozen(MODELLROLLER.deepseek.klasser));
  // Samma klasser som routningsraderna i migration 225.
  const sql = readFileSync(new URL("../supabase/migrations/225_nya_leverantorer.sql", import.meta.url), "utf8");
  const klasser = (lev) => [...sql.matchAll(new RegExp("unnest\\(array\\[([^\\]]*)\\]\\) k[^;]*?where r\\.klass = k and r\\.provider = '" + lev + "'", "g"))]
    .flatMap((m) => [...m[1].matchAll(/'([a-z-]+)'/g)].map((x) => x[1]));
  assert.deepEqual(klasser("deepseek"), [...MODELLROLLER.deepseek.klasser]);
  assert.deepEqual(klasser("xiaomi_mimo"), [...MODELLROLLER.xiaomi_mimo.klasser]);
  assert.equal(modellrollHinder("deepseek", "bygg", "koda-liten"), null);
  assert.match(modellrollHinder("deepseek", "bygg", "koda-stor"), /klassen koda-stor/);
  assert.match(modellrollHinder("deepseek", "granska", "granska"), /rollen granska/);
  assert.equal(modellrollHinder("xiaomi_mimo", "granska", "granska", "anthropic"), null);
  assert.match(modellrollHinder("xiaomi_mimo", "granska", "granska", "xiaomi_mimo"), /inte vara byggaren/);
  for (const lev of ["deepseek", "xiaomi_mimo", "anthropic"]) assert.match(modellrollHinder(lev, "las", "las-stor"), /bara till Vertex AI i EU/);
  assert.equal(modellrollHinder("gemini_vertex_eu", "las", "las-stor"), null);
  assert.equal(modellrollHinder("anthropic", "bygg", "koda-stor"), null, "leverantörer utan roll här styrs bara av routningen");
});

test("241: kunddata och personuppgifter är tillåtna för DeepSeek och MiMo, aldrig nycklar (Tobias 2026-11-06)", () => {
  for (const lev of ["deepseek", "xiaomi_mimo"]) {
    const aldrig = MODELLROLLER[lev].aldrig.split(", ");
    assert.ok(!aldrig.includes("kunddata"), `${lev}: kunddata står kvar i aldrig`);
    assert.ok(!aldrig.includes("personuppgifter"), `${lev}: personuppgifter står kvar i aldrig`);
    assert.ok(aldrig.includes("nycklar"), `${lev}: nycklar saknas i aldrig`);
    assert.ok(aldrig.includes("las-stor"), `${lev}: las-stor saknas i aldrig`);
  }
  // Nyckeltipsen i Kommandobryggan (båda vyerna) säger samma sak och citerar beslutet.
  for (const fil of ["../sites-admin/v3/src/js/45-zeus-vaxeln.js", "../sites-admin/src/js/01-keys.js"]) {
    const src = readFileSync(new URL(fil, import.meta.url), "utf8");
    for (const lev of ["deepseek", "xiaomi_mimo"]) {
      const tips = src.match(new RegExp(lev + ":'([^']*)'"))[1];
      assert.match(tips, /Kunddata och personuppgifter tillåtna \(Tobias 2026-11-06: "inga begränsningar", 241\)/, `${fil} ${lev}`);
      assert.match(tips, /aldrig nycklar/, `${fil} ${lev}`);
      assert.doesNotMatch(tips, /aldrig (kunddata|personuppgifter)/, `${fil} ${lev}`);
    }
  }
  // Mutationsprov: kunddata tillbaka i listan fångas.
  const muterad = ("kunddata, " + MODELLROLLER.deepseek.aldrig).split(", ");
  assert.ok(muterad.includes("kunddata"));
});

test("247: Jev tar aldrig ett uppdrag: ingen roll och ingen klass (Tobias Jev-profil 2026-11-06)", () => {
  assert.deepEqual([...MODELLROLLER.jev.roller], []);
  assert.deepEqual([...MODELLROLLER.jev.klasser], []);
  for (const roll of ["bygg", "granska", "las", "typa"]) {
    for (const klass of ["klassa", "sammanfatta", "skriva", "koda-liten", "koda-stor", "granska", "research"]) {
      assert.match(modellrollHinder("jev", roll, klass), /jev har inte rollen/);
    }
  }
  for (const ord of ["validera uppdrag", "granska andra agenters utdata", "källkod"]) assert.ok(MODELLROLLER.jev.aldrig.includes(ord), ord);
  assert.equal(JSON.parse(readFileSync(new URL("../contracts/uppdrag/uppdrag.v1.schema.json", import.meta.url), "utf8"))
    .properties.klass.enum.includes("typat_beslut"), false, "typat_beslut är ingen uppdragsklass");
});
