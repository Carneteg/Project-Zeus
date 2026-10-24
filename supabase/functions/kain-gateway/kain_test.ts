// Deno-tester för kain-gatewayns kärna. Körs i GitHub Actions (kontrakt.yml)
// och lokalt: deno test --allow-read supabase/functions/kain-gateway/
// Valideringen prövas mot kontraktets exempel, och felsvaren valideras med
// Ajv mot samma JSON-scheman som pollern bygger mot.
import { assert, assertEquals, assertThrows } from "jsr:@std/assert@1.0.13";
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import {
  bearerToken, CLAIM_JOB_FIELDS, GRANSER, oversattFel, projekteraClaimJobb,
  redactSecrets, rpcFor, sha256Hex, timingSafeEqualHex, TOKEN_FORMAT,
  validateRequest, verifieraToken,
} from "./core.ts";

const here = new URL(".", import.meta.url);
const readJson = async (rel: string, base: URL = here) => JSON.parse(await Deno.readTextFile(new URL(rel, base)));
const examples = new URL("./examples/", import.meta.url);
const ajv = new Ajv2020({ allErrors: true, strict: false });
const requestSchema = ajv.compile(await readJson("schemas/request.schema.json"));
const errorSchema = ajv.compile(await readJson("schemas/error.schema.json"));

Deno.test("valideringen håller med kontraktet om alla anropsexempel", async () => {
  for await (const entry of Deno.readDir(examples)) {
    if (!entry.name.startsWith("request.")) continue;
    const body = await readJson(entry.name, examples);
    const ours = validateRequest(body).length === 0;
    const contract = requestSchema(body) as boolean;
    assertEquals(ours, contract, `${entry.name}: kärnan=${ours}, kontraktet=${contract}`);
    assertEquals(ours, entry.name.includes(".ok."), `${entry.name} har fel utfall`);
  }
});

Deno.test("okända nycklar, fel version och fel format nekas", () => {
  const ok = { contract_version: 2, instance: "kain-prod-1", action: "claim" };
  assert(validateRequest({ ...ok, hemlighet: "x" }).some((e) => e.includes("okänd nyckel")));
  assert(validateRequest({ ...ok, contract_version: 1 }).includes("contract_version måste vara 2"));
  assert(validateRequest({ ...ok, instance: "instans med mellanslag" }).includes("instance saknas eller har fel format"));
  assert(validateRequest({ ...ok, job_id: "inte-ett-uuid", fence: 1, action: "heartbeat" }).some((e) => e.includes("job_id")));
  assert(validateRequest({ ...ok, job_id: "3f6f8b9a-2c1d-4e5f-8a9b-0c1d2e3f4a5b", action: "heartbeat" }).some((e) => e.includes("fence")));
  assert(validateRequest({ ...ok, job_id: "3f6f8b9a-2c1d-4e5f-8a9b-0c1d2e3f4a5b", fence: 0, action: "heartbeat" }).some((e) => e.includes("fence")));
  assertEquals(validateRequest(ok), []);
});

Deno.test("storlekar spärras före RPC", () => {
  const forStortResultat = {
    contract_version: 2, instance: "kain-prod-1", action: "complete",
    job_id: "3f6f8b9a-2c1d-4e5f-8a9b-0c1d2e3f4a5b", fence: 1, status: "completed",
    result: { data: "x".repeat(GRANSER.result_bytes) },
  };
  assert(validateRequest(forStortResultat).some((e) => e.includes("result överstiger")));
  const forStortData = {
    contract_version: 2, instance: "kain-prod-1", action: "progress",
    job_id: "3f6f8b9a-2c1d-4e5f-8a9b-0c1d2e3f4a5b", fence: 1, data: { data: "y".repeat(GRANSER.data_bytes) },
  };
  assert(validateRequest(forStortData).some((e) => e.includes("data överstiger")));
});

Deno.test("bearerToken läser bara header, aldrig URL", () => {
  assertEquals(bearerToken("Bearer zkain_" + "a".repeat(64)), "zkain_" + "a".repeat(64));
  assertEquals(bearerToken(null), null);
  assertEquals(bearerToken("Basic abc"), null);
  assertEquals(bearerToken("Bearer token med mellanslag"), null);
});

Deno.test("tokenformat och constant-time-jämförelse", async () => {
  assert(TOKEN_FORMAT.test("zkain_" + "ab".repeat(32)));
  assert(!TOKEN_FORMAT.test("zkain_" + "AB".repeat(32)));
  assert(!TOKEN_FORMAT.test("någotannat"));
  assert(timingSafeEqualHex("ab".repeat(32), "ab".repeat(32)));
  assert(!timingSafeEqualHex("ab".repeat(32), "ab".repeat(31) + "aa"));
  assert(!timingSafeEqualHex("aa".repeat(32), "ab".repeat(32)));
  const hash = await sha256Hex("zkain_" + "c".repeat(64));
  assertEquals(hash, await sha256Hex("zkain_" + "c".repeat(64)));
  assert(!timingSafeEqualHex(hash, await sha256Hex("zkain_" + "d".repeat(64))));
});

Deno.test("verifieraToken: fel token nekas, rätt token ger id, hash läcker aldrig", async () => {
  const kainHash = await sha256Hex("zkain_" + "e".repeat(64));
  const hamta = (hash: string) => Promise.resolve(hash === kainHash ? { id: "token-id-1", token_sha256: kainHash } : null);
  assertEquals(await verifieraToken("zkain_" + "f".repeat(64), hamta), null);
  assertEquals(await verifieraToken("fel-format", hamta), null);
  assertEquals(await verifieraToken("zkain_" + "e".repeat(64), hamta), { id: "token-id-1" });
  // Uppslagsfunktionen får aldrig se något annat än hashen.
  let sett: string | null = null;
  await verifieraToken("zkain_" + "e".repeat(64), async (hash) => {
    sett = hash;
    return { id: "token-id-1", token_sha256: kainHash };
  });
  assertEquals(sett, kainHash);
});

Deno.test("redactSecrets döljer tokens och nycklar", () => {
  const text = "token=sk-kimi-ABCDEFGH12345 annat ghp_abcdefghijklmnop ya29.flt.från.google";
  const rensat = redactSecrets(text);
  assert(!rensat.includes("sk-kimi-ABCDEFGH12345"));
  assert(!rensat.includes("ghp_abcdefghijklmnop"));
  assert(!rensat.includes("ya29.flt"));
  assert(rensat.includes("[REDAKT]"));
  assertEquals(redactSecrets("zkain_" + "a".repeat(64)).includes("zkain_"), false);
});

Deno.test("oversattFel släpper bara egna spärrar, aldrig interna fel", () => {
  assertEquals(oversattFel(new Error("kain_spärr: leasen har gått ut")).kod, "sparr");
  assertEquals(oversattFel(new Error('kain_spärr: ogiltig token')).kod, "sparr");
  assertEquals(oversattFel(new Error('duplicate key value violates unique constraint "kain_tokens_pkey"')).kod, "internt_fel");
  assertEquals(oversattFel(new Error("connect ECONNREFUSED 10.0.0.1:443")).kod, "internt_fel");
  assertEquals(oversattFel(new Error("payload exceeds max")).kod, "for_stort");
  assert(!oversattFel(new Error("connect ECONNREFUSED")).meddelande.includes("ECONNREFUSED"));
});

Deno.test("felsvaren följer kontraktet", async () => {
  const fel = { contract_version: 2, fel: { kod: "obehorig", meddelande: "obehorig" } };
  assert(errorSchema(fel), "felsvaret måste följa error.schema.json");
  const felKoder = ["ogiltigt_anrop", "obehorig", "sparr", "for_stort", "internt_fel"];
  for (const kod of felKoder) {
    assert(errorSchema({ contract_version: 2, fel: { kod, meddelande: "x" } }), `kod ${kod} saknas i schemat`);
  }
});

Deno.test("claim projicerar databasraden till exakt envelope-kontrakt", () => {
  const rad = {
    id: "3f6f8b9a-2c1d-4e5f-8a9b-0c1d2e3f4a5b",
    workspace_id: "22222222-3333-4444-5555-666666666666",
    agent_profile: "kain-main",
    payload: { uppgift: "testa" },
    status: "claimed",
    attempts: 1,
    max_attempts: 3,
    fence: 1,
    lease_until: "2030-01-01T00:00:00Z",
    priority: 100,
    run_after: "2026-10-24T07:00:00Z",
    claimed_at: "2026-10-24T07:00:01Z",
    claimed_by: "kain-production",
    completed_at: null,
    cost_sek: "0.0000",
    created_at: "2026-10-24T07:00:00Z",
    error: null,
    heartbeat_at: "2026-10-24T07:00:01Z",
    idempotency_key: "test",
    result: null,
    started_at: null,
    tokens_in: 0,
    tokens_out: 0,
  };
  const jobb = projekteraClaimJobb([rad]);
  assertEquals(Object.keys(jobb!).sort(), [...CLAIM_JOB_FIELDS].sort());
  assertEquals(jobb!.id, rad.id);
  assertEquals(jobb!.payload, rad.payload);
  assertEquals(projekteraClaimJobb([]), null);
  assertThrows(() => projekteraClaimJobb(rad));
  assertThrows(() => projekteraClaimJobb([rad, rad]));
  assertThrows(() => projekteraClaimJobb([null]));
});

Deno.test("rpcFor mappar actions till rätt RPC och parametrar", () => {
  const token = "11111111-2222-3333-4444-555555555555";
  const jobb = "3f6f8b9a-2c1d-4e5f-8a9b-0c1d2e3f4a5b";
  const base = { contract_version: 2, instance: "kain-prod-1" };

  const claim = rpcFor("claim", { ...base, action: "claim" }, token);
  assertEquals(claim.rpc, "kain_claim");
  assertEquals(claim.params, { p_token: token, p_instance: "kain-prod-1", p_lease_seconds: 300 });

  const complete = rpcFor("complete", { ...base, action: "complete", job_id: jobb, fence: 7, status: "failed", error: "sönder", result: { ska: "kastas" } }, token);
  assertEquals(complete.rpc, "kain_slutfor");
  assertEquals(complete.params.p_result, null);
  assertEquals(complete.params.p_error, "sönder");
  assertEquals(complete.params.p_fence, 7);
  assertEquals(complete.params.p_cost_sek, null);

  const release = rpcFor("release", { ...base, action: "release", job_id: jobb, fence: 7, reason: "omstart", backoff_seconds: 30 }, token);
  assertEquals(release.rpc, "kain_frigor");
  assertEquals(release.params.p_backoff_seconds, 30);

  const progress = rpcFor("progress", { ...base, action: "progress", job_id: jobb, fence: 7, data: { steg: 1 }, cost_sek: 0.2 }, token);
  assertEquals(progress.rpc, "kain_framsteg");
  assertEquals(progress.params.p_cost_sek, 0.2);
});
