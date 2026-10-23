import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import test from "node:test";
import { createHandler, wakeContract } from "./handler.ts";

const token = (role = "service_role") => {
  const b64 = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
  return `${b64({ alg: "none" })}.${b64({ role })}.x`;
};
const wake = {
  schema: 1,
  wake_id: "123e4567-e89b-42d3-a456-426614174000",
  queue: "agent_tasks",
  not_before: "2026-10-23T10:00:00.000Z",
  expires_at: "2026-10-23T10:08:00.000Z",
};
const request = (role = "service_role", body = { schema: 1 }, headers = {}) => new Request("https://example.test", {
  method: "POST", headers: {
    "Content-Type": "application/json",
    ...(role === "service_role" ? { apikey: "db-secret" } : { Authorization: `Bearer ${token(role)}` }),
    ...headers,
  },
  body: JSON.stringify(body),
});
const config = { url: "https://zxxxmxrhvhxpvgqebqhb.supabase.co", serviceKey: "db-secret", githubToken: "github-secret" };
const clock = () => new Date("2026-10-23T10:01:00.000Z");

function harness(reservation = wake, github = new Response(null, { status: 204 }), ack = true) {
  const calls = [];
  const send = async (input, init = {}) => {
    const url = String(input);
    calls.push({ url, init });
    if (url.endsWith("zeus_moln_wake_reservera")) return new Response(JSON.stringify(reservation), { status: 200 });
    if (url.includes("api.github.com")) {
      if (github instanceof Error) throw github;
      return github;
    }
    if (url.endsWith("zeus_moln_wake_kvittera")) {
      if (ack === "false") return new Response("false", { status: 200 });
      return new Response(ack ? "true" : "fail", { status: ack ? 200 : 500 });
    }
    if (url.endsWith("zeus_moln_wake_avvisad") || url.endsWith("zeus_moln_wake_oklar")) return new Response("true", { status: 200 });
    throw new Error(`unexpected ${url}`);
  };
  return { calls, handler: createHandler(config, send, clock) };
}

test("contract targets one fixed repository and event", () => {
  assert.deepEqual(wakeContract, { repository: "Carneteg/Project-Zeus", eventType: "zeus-work-available", supabaseOrigin: "https://zxxxmxrhvhxpvgqebqhb.supabase.co" });
});

test("rejects callers before database and GitHub", async () => {
  const { calls, handler } = harness();
  assert.equal((await handler(request("authenticated"))).status, 401);
  assert.equal(calls.length, 0);
});

test("accepts only the exact server key on apikey", async () => {
  const accepted = harness();
  const ok = await accepted.handler(request("authenticated", { schema: 1 }, { apikey: "db-secret" }));
  assert.equal(ok.status, 202);
  assert.equal(accepted.calls.filter((x) => x.url.includes("api.github.com")).length, 1);

  const rejected = harness();
  const denied = await rejected.handler(request("authenticated", { schema: 1 }, { apikey: "wrong" }));
  assert.equal(denied.status, 401);
  assert.equal(rejected.calls.length, 0);

  const forged = harness();
  const forgedJwt = await forged.handler(request("service_role", { schema: 1 }, {
    apikey: "wrong", Authorization: `Bearer ${token("service_role")}`,
  }));
  assert.equal(forgedJwt.status, 401);
  assert.equal(forged.calls.length, 0);
});

test("pins the database origin before any credential-bearing request", async () => {
  for (const url of [
    "https://other.supabase.co",
    "https://attacker.invalid",
    "https://zxxxmxrhvhxpvgqebqhb.supabase.co.attacker.invalid",
    "https://zxxxmxrhvhxpvgqebqhb.supabase.co/",
    "http://zxxxmxrhvhxpvgqebqhb.supabase.co",
  ]) {
    const calls = [];
    const handler = createHandler({ ...config, url }, async (...args) => {
      calls.push(args);
      throw new Error("must not send");
    }, clock);
    const response = await handler(request());
    assert.equal(response.status, 503, url);
    assert.equal(calls.length, 0, url);
  }
});

test("database RPC sends the server key only as apikey", async () => {
  const { calls, handler } = harness();
  assert.equal((await handler(request())).status, 202);
  const databaseCalls = calls.filter((x) => x.url.startsWith(config.url));
  assert.ok(databaseCalls.length >= 2);
  for (const call of databaseCalls) {
    assert.equal(call.init.headers.apikey, "db-secret");
    assert.equal(Object.hasOwn(call.init.headers, "Authorization"), false);
    assert.ok(!JSON.stringify(call.init).includes("Bearer db-secret"));
  }
});


test("an empty reservation exits without dispatch", async () => {
  const { calls, handler } = harness(null);
  assert.equal((await handler(request())).status, 204);
  assert.equal(calls.filter((x) => x.url.includes("api.github.com")).length, 0);
});

test("dispatches the exact closed payload once and acknowledges", async () => {
  const { calls, handler } = harness();
  const response = await handler(request());
  assert.equal(response.status, 202);
  const github = calls.filter((x) => x.url.includes("api.github.com"));
  assert.equal(github.length, 1);
  assert.equal(github[0].url, "https://api.github.com/repos/Carneteg/Project-Zeus/dispatches");
  assert.equal(github[0].init.headers.Authorization, "Bearer github-secret");
  assert.deepEqual(JSON.parse(github[0].init.body), { event_type: "zeus-work-available", client_payload: wake });
  assert.equal(calls.filter((x) => x.url.endsWith("zeus_moln_wake_kvittera")).length, 1);
  assert.ok(!(await response.text()).includes("secret"));
});

test("a provider rejection is parked without retry or response-body logging", async () => {
  const provider = new Response("SENSITIVE PROVIDER BODY", { status: 403 });
  const { calls, handler } = harness(wake, provider);
  const response = await handler(request());
  assert.equal(response.status, 502);
  assert.equal(calls.filter((x) => x.url.includes("api.github.com")).length, 1);
  assert.equal(calls.filter((x) => x.url.endsWith("zeus_moln_wake_avvisad")).length, 1);
  assert.ok(!(await response.text()).includes("SENSITIVE"));
});

test("an uncertain network result is parked and never retried", async () => {
  const { calls, handler } = harness(wake, new Error("token=SENSITIVE"));
  const response = await handler(request());
  assert.equal(response.status, 503);
  assert.equal(calls.filter((x) => x.url.includes("api.github.com")).length, 1);
  assert.equal(calls.filter((x) => x.url.endsWith("zeus_moln_wake_oklar")).length, 1);
  assert.ok(!(await response.text()).includes("SENSITIVE"));
});

test("a provider 5xx is uncertain rather than a safe rejection", async () => {
  const { calls, handler } = harness(wake, new Response("SENSITIVE", { status: 503 }));
  const response = await handler(request());
  assert.equal(response.status, 503);
  assert.equal(calls.filter((x) => x.url.includes("api.github.com")).length, 1);
  assert.equal(calls.filter((x) => x.url.endsWith("zeus_moln_wake_oklar")).length, 1);
  assert.equal(calls.filter((x) => x.url.endsWith("zeus_moln_wake_avvisad")).length, 0);
});

test("lost acknowledgement is uncertain and does not redispatch", async () => {
  const { calls, handler } = harness(wake, new Response(null, { status: 204 }), false);
  const response = await handler(request());
  assert.equal(response.status, 503);
  assert.equal(calls.filter((x) => x.url.includes("api.github.com")).length, 1);
  assert.equal(calls.filter((x) => x.url.endsWith("zeus_moln_wake_oklar")).length, 1);
});

test("a false acknowledgement is uncertain even with HTTP 200", async () => {
  const { calls, handler } = harness(wake, new Response(null, { status: 204 }), "false");
  const response = await handler(request());
  assert.equal(response.status, 503);
  assert.equal(calls.filter((x) => x.url.includes("api.github.com")).length, 1);
  assert.equal(calls.filter((x) => x.url.endsWith("zeus_moln_wake_oklar")).length, 1);
});

test("sender and receiver share the canonical UTC timestamp contract", async () => {
  const receiver = (value) => spawnSync("python3", [
    "-c",
    "import sys; from cloud.wake_admission import _timestamp; _timestamp(sys.argv[1])",
    value,
  ], { encoding: "utf8" });

  for (const value of ["2026-10-23T10:00:00.000Z", "2026-12-31T23:59:59.999Z"]) {
    assert.equal(receiver(value).status, 0, receiver(value).stderr);
  }

  for (const value of [
    "2026-10-23T10:00:00+00:00",
    "2026-10-23T10:00:00Z",
    "2026-02-31T10:00:00.000Z",
  ]) {
    const candidate = { ...wake, not_before: value };
    const { calls, handler } = harness(candidate);
    assert.equal((await handler(request())).status, 503, value);
    assert.equal(calls.filter((x) => x.url.includes("api.github.com")).length, 0, value);
  }
});

test("malformed or overly long reservations never reach GitHub", async () => {
  for (const bad of [
    { ...wake, extra: true },
    { ...wake, wake_id: "not-a-uuid" },
    { ...wake, expires_at: "2026-10-23T10:20:00.000Z" },
    { ...wake, not_before: "2026-10-23T10:05:00.000Z", expires_at: "2026-10-23T10:04:00.000Z" },
    { ...wake, not_before: "2026-10-23T10:00:00+00:00" },
  ]) {
    const { calls, handler } = harness(bad);
    assert.equal((await handler(request())).status, 503);
    assert.equal(calls.filter((x) => x.url.includes("api.github.com")).length, 0);
  }
});

test("missing secrets fail before creating a reservation", async () => {
  const calls = [];
  const handler = createHandler({ ...config, githubToken: "" }, async (...args) => { calls.push(args); throw new Error(); }, clock);
  assert.equal((await handler(request())).status, 503);
  assert.equal(calls.length, 0);
});
