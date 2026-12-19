import { deepStrictEqual, equal, throws } from "node:assert/strict";
import { type VaxelRequest, WEBSOK_TYP } from "./core.ts";
import { panelSearch, searchCount } from "./panel.ts";

const settings = {
  "panel.pa": true,
  "vaxel.websok_max_per_anrop": 4,
  "vaxel.websok_sek_per_sokning": "0.12",
};
const task = "4fad967d-224a-4412-ab52-3026730f14f1";
const search = (max_uses: number): VaxelRequest => ({
  klass:"skriva", workspace:"zeus", task_id:task, contract_version:2, trace_id:"panel-test", exekverare:"test",
  kritisk:false, underkannanden:0,
  prompt_version:"panel", request:{ messages:[{ role:"user", content:"Fråga" }], max_tokens:300,
    tools:[{ name:"web_search", type:WEBSOK_TYP, max_uses }] },
});

Deno.test("P1: femte uppslaget nekas även över anrop och den lägre globala gränsen gäller", async () => {
  let total = 0;
  const claim = (id: string, count: number) => {
    equal(id, task);
    return Promise.resolve((total += count) <= 4);
  };
  const lower = { ...settings, "vaxel.websok_max_per_anrop":3 };
  const first = await panelSearch(search(4), lower, claim);
  deepStrictEqual(first, { tool:{ name:"web_search", type:WEBSOK_TYP, max_uses:3 }, uses:3, price:0.12 });
  const fourth = await panelSearch(search(1), settings, claim);
  equal(fourth && "uses" in fourth && fourth.uses, 1);
  const fifth = await panelSearch(search(1), settings, claim);
  equal(fifth && "fel" in fifth, true);
});

Deno.test("P1: ingen sökning utan bindning, pris och rätt verktyg", async () => {
  const unexpected = () => { throw new Error("ingen plats ska förbrukas"); };
  const mixed = search(1);
  mixed.request.tools = [...mixed.request.tools as unknown[], {name:"finish_task", input_schema:{}}];
  for (const r of [search(5), search(0), mixed, { ...search(1), task_id:null }]) {
    const result = await panelSearch(r, settings, unexpected);
    equal(result && "fel" in result, true);
  }
  for (const patch of [{"panel.pa":false}, {"vaxel.websok_sek_per_sokning":""}, {"vaxel.research_sparrad":true}]) {
    const result = await panelSearch(search(1), {...settings,...patch}, unexpected);
    equal(result && "fel" in result, true);
  }
  const denied = await panelSearch(search(1), settings, () => Promise.resolve({approved:true}));
  equal(denied && "fel" in denied, true);
  equal(await panelSearch({...search(1), klass:"research"}, settings, unexpected), null);
});

Deno.test("P1: otolkbar eller överskriden användning får inte avräknas till noll", () => {
  const usage = (web_search_requests: unknown) => ({ server_tool_use: { web_search_requests } });
  equal(searchCount(usage(3), 4), 3);
  equal(searchCount(usage(0), 4), 0);
  for (const bad of [undefined, -1, 5, "1", null, 1.5]) throws(() => searchCount(usage(bad), 4));
  throws(() => searchCount({},4));
});
