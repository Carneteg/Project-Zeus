import { test } from "node:test";
import assert from "node:assert/strict";

let handler;
globalThis.Deno = {
  env: {get: k => ({SUPABASE_URL:"https://db.invalid", SUPABASE_SERVICE_ROLE_KEY:"test-only"}[k])},
  serve: h => { handler = h; },
};
await import("../supabase/functions/vaxel/index.ts");

test("P1 reserverar hela sökkontexten före transport även för kort fråga", async () => {
  const price = { provider:"anthropic", model:"claude-haiku-4-5", aktiv:true,
    sek_per_mtok_in:11, sek_per_mtok_out:55 };
  const data = {
    zeus_installningar: Object.entries({"panel.pa":true,"vaxel.websok_max_per_anrop":3,
      "vaxel.websok_sek_per_sokning":"0.1"}).map(([nyckel,varde]) => ({nyckel,varde})),
    zeus_workspaces: [{ id:"ws", status:"aktiv", vaxel_pa:true, tillatna_leverantorer:["anthropic"] }],
    zeus_klasser: [{ max_tokens_tak:8000, aktiv:true }],
    zeus_routing: [{ ordning:1, provider:price.provider, model:price.model }],
    zeus_model_locks: [], zeus_utredning: [], zeus_model_prices_idag:[price],
    zeus_providers: [{id:"anthropic"}], zeus_vaxel_log:[],
    zeus_secrets: [{id:"fake", kind:"anthropic",status:"fungerar",nyckel_satt_den:"2020-01-01T00:00:00Z"}],
    zeus_edge_read_secret_bunden:"test-only", zeus_panel_sok_470:true, agent_events:null,
  };
  const request = { contract_version:2, workspace:"zeus", klass:"skriva", trace_id:"panel-test",
    prompt_version:"test", exekverare:"test", idempotency_key:"panel-fixture-1",
    task_id:"4fad967d-224a-4412-ab52-3026730f14f1",
    request:{max_tokens:3000,messages:[{role:"user",content:"Sök"}],
      tools:[{type:"web_search_20250305",name:"web_search",max_uses:4}]} };
  for (const max of [11.01,null]) {
    const anrop = [];
    globalThis.fetch = async (url, init={}) => {
      const u = new URL(url);
      const path = u.pathname.split("/").pop();
      if (u.origin !== "https://db.invalid") anrop.push("transport");
      if (path === "zeus_panel_maxpris_470") {
        anrop.push(JSON.parse(init.body));
        return Response.json(max);
      }
      if (path === "zeus_vaxel_reservera_324") {
        anrop.push(JSON.parse(init.body).p_rad.kostnad_sek);
        return Response.json({panel_stop:true});
      }
      return Response.json(data[path]);
    };
    const response = await handler(new Request("https://edge.invalid", {
      method:"POST", headers:{Authorization:"Bearer test-only"}, body:JSON.stringify(request),
    }));
    assert.deepEqual(anrop,[{p_model:price.model,p_tokens:3000,p_antal:3},...(max ? [max] : [])],
      await response.text());
    assert.equal(response.ok,false);
  }
});
