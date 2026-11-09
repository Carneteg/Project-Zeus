import {
  digest,
  makeReviewEngine,
  MODEL,
  type Packet,
  PROJECT,
  ReviewError,
  validate,
} from "./pr_review.ts";
import { AVAILABILITY_SETTING } from "./availability.ts";
function eq(a: unknown, b: unknown) {
  if (JSON.stringify(a) !== JSON.stringify(b)) {
    throw new Error(`${JSON.stringify(a)} != ${JSON.stringify(b)}`);
  }
}
const packet: Packet = {
  repo: "Carneteg/Project-Zeus",
  pr: 660,
  base_sha: "a".repeat(40),
  head_sha: "b".repeat(40),
  builder_provider: "openai",
  changed_files: 1,
  files: [{ path: "app.py", before: "print(1)", after: "print(2)" }],
  checks: [],
};
const identity = { run_id: "12345", sha: "c".repeat(40) };
const id = "00000000-0000-4000-8000-000000000001";
type Options = {
  reserveDenied?: boolean;
  timeout?: boolean;
  usage?: unknown;
  invalid?: boolean;
  finishFailure?: boolean;
  oldPrice?: boolean;
  badPrice?: boolean;
  duplicate?: boolean;
  wrongModel?: boolean;
  truncated?: boolean;
  refused?: boolean;
  policy?: boolean;
  emptySettlement?: boolean;
  badReservation?: boolean;
};
function fixture(o: Options = {}) {
  const events: string[] = [], patches: Record<string, unknown>[] = [];
  let quoteCalls = 0, attempted = false;
  const fetcher: typeof fetch = async (url, init) => {
    const u = String(url), method = init?.method ?? "GET";
    events.push(`${method} ${u.split("/rest/v1/")[1] ?? "moonshot"}`);
    const json = (v: unknown, status = 200) =>
      new Response(JSON.stringify(v), {
        status,
        headers: { "content-type": "application/json" },
      });
    if (u === "https://api.moonshot.ai/v1/chat/completions") {
      quoteCalls++;
      if (o.timeout) throw new Error("SECRET MUST NEVER ESCAPE");
      if (o.refused) {
        return json({ error: { message: "insufficient credits" } }, 429);
      }
      eq(
        new Headers(init?.headers).get("authorization"),
        "Bearer provider-key",
      );
      const body = JSON.parse(String(init?.body));
      eq(body.model, MODEL);
      if (body.tools) throw new Error("tools forbidden");
      const review = {
        head_sha: packet.head_sha,
        files_reviewed: o.invalid ? [] : ["app.py"],
        verdict: "no_findings",
        findings: [],
      };
      return json({
        model: o.wrongModel ? "other" : MODEL,
        usage: o.usage ?? { prompt_tokens: 100, completion_tokens: 10 },
        choices: [{
          finish_reason: o.truncated ? "length" : "stop",
          message: { content: JSON.stringify(review) },
        }],
      });
    }
    if (!u.startsWith(PROJECT + "/rest/v1/")) throw new Error("wrong host");
    if (u.includes("zeus_workspaces?")) {
      return json([{
        id: "workspace",
        status: "aktiv",
        vaxel_pa: true,
        tillatna_leverantorer: ["moonshot"],
      }]);
    }
    if (u.includes("zeus_providers?")) return json([{ id: "moonshot" }]);
    if (u.includes("zeus_secrets?")) {
      return json([{
        id: "key",
        kind: "moonshot",
        status: "fungerar",
        senast_kontrollerad: "2026-11-09T01:00:00Z",
      }]);
    }
    if (u.includes("zeus_installningar?")) {
      return json(
        o.policy
          ? [{ nyckel: AVAILABILITY_SETTING, varde: { mode: "enforce" } }]
          : [],
      );
    }
    if (u.includes("zeus_model_prices?")) {
      return json([{
        provider: "moonshot",
        model: MODEL,
        aktiv: true,
        kontrollerad_den: o.oldPrice ? "2026-01-01" : "2026-11-09",
        sek_per_mtok_in: o.badPrice ? null : 33,
        sek_per_mtok_out: 165,
      }]);
    }
    if (u.includes("idempotency_key=")) {
      return json(o.duplicate || attempted ? [{ id, status: "osaker" }] : []);
    }
    if (u.endsWith("/rpc/zeus_edge_read_secret")) return json("provider-key");
    if (method === "POST" && u.endsWith("/zeus_vaxel_log")) {
      if (o.reserveDenied) return json({ error: "budget" }, 403);
      const row = JSON.parse(String(init?.body));
      eq(row.provider, "moonshot");
      eq(row.klass, "granska");
      if (row.kostnad_sek <= 0) throw new Error("reservation absent");
      if (attempted) return json({ error: "unique" }, 409);
      attempted = true;
      return json([{
        id,
        status: "reserverad",
        ...row,
        kostnad_sek: o.badReservation ? row.kostnad_sek + 1 : row.kostnad_sek,
      }]);
    }
    if (method === "PATCH") {
      const p = JSON.parse(String(init?.body));
      patches.push(p);
      if (o.finishFailure) throw new Error("accounting timeout");
      return json(o.emptySettlement ? [] : [{ id, ...p }]);
    }
    throw new Error("unexpected request");
  };
  const engine = makeReviewEngine(
    "server-key",
    fetcher,
    () => new Date("2026-11-09T05:00:00Z"),
  );
  const call = async (mode: "quote" | "review", quote_sha256?: string) =>
    await engine({
      packet,
      mode,
      max_cost_sek: 20,
      ...(quote_sha256 ? { quote_sha256 } : {}),
    }, identity);
  return { engine, call, events, patches, calls: () => quoteCalls };
}
async function fail(f: () => Promise<unknown>, code: string) {
  try {
    await f();
  } catch (e) {
    if (e instanceof ReviewError) {
      eq(e.code, code);
      return;
    }
    throw e;
  }
  throw new Error("expected failure");
}
Deno.test("quote has no provider call, reservation or key read", async () => {
  const f = fixture();
  const q = await f.call("quote");
  eq(q.kind, "quote");
  eq(f.calls(), 0);
  if (f.events.some((x) => x.startsWith("POST") || x.startsWith("PATCH"))) {
    throw new Error("quote wrote");
  }
});
Deno.test("Moonshot only, real budget reservation precedes provider, settlement precedes receipt", async () => {
  const f = fixture(),
    q = await f.call("quote"),
    r = await f.call("review", q.quote_sha256);
  eq(r.kind, "review");
  eq(f.calls(), 1);
  eq(f.patches[0].status, "klar");
  eq(f.patches[0].kostnad_sek, 0.005);
  if (
    f.events.findIndex((x) => x === "POST zeus_vaxel_log") >
      f.events.findIndex((x) => x === "POST moonshot")
  ) throw new Error("unreserved");
});
for (
  const [name, opts, code] of [
    ["budget refusal", { reserveDenied: true }, "database_denied"],
    ["duplicate", { duplicate: true }, "review_already_attempted"],
    ["stale price", { oldPrice: true }, "price_unverified"],
    ["missing price", { badPrice: true }, "price_unverified"],
    [
      "enforced policy cannot be bypassed",
      { policy: true },
      "availability_policy_requires_probe",
    ],
  ] as [string, Options, string][]
) {
  Deno.test(name, async () => {
    const f = fixture(opts);
    if (opts.duplicate || opts.reserveDenied) {
      const q = await f.call("quote");
      await fail(() => f.call("review", q.quote_sha256), code);
    } else await fail(() => f.call("quote"), code);
    eq(f.calls(), 0);
  });
}
for (
  const [name, opts] of [
    ["transport", { timeout: true }],
    ["missing usage", { usage: {} }],
    ["negative usage", { usage: { prompt_tokens: -1, completion_tokens: 1 } }],
    ["cache counters", {
      usage: {
        prompt_tokens: 100,
        completion_tokens: 10,
        prompt_tokens_details: { cached_tokens: 101 },
      },
    }],
    ["wrong model", { wrongModel: true }],
    ["refused provider", { refused: true }],
    ["accounting outage", { finishFailure: true }],
  ] as [string, Options][]
) {
  Deno.test(
    name + " preserves uncertain reservation and never retries",
    async () => {
      const f = fixture(opts), q = await f.call("quote");
      await fail(() => f.call("review", q.quote_sha256), "review_unsettled");
      eq(f.calls(), 1);
      eq(f.patches.at(-1)?.status, "osaker");
      if (f.patches.some((p) => p.kostnad_sek === 0)) {
        throw new Error("false free");
      }
    },
  );
}
for (
  const [name, opts] of [["partial coverage", { invalid: true }], [
    "truncated output",
    { truncated: true },
  ]] as [string, Options][]
) {
  Deno.test(
    name + " still pays known usage but is no valid review",
    async () => {
      const f = fixture(opts),
        q = await f.call("quote"),
        r = await f.call("review", q.quote_sha256);
      eq(r.kind, "review_invalid");
      eq(f.patches[0].status, "klar");
      eq(f.calls(), 1);
    },
  );
}
Deno.test("quote binding prevents changed price/input authorization", async () => {
  const f = fixture();
  await fail(() => f.call("review", "wrong"), "quote_changed");
  eq(f.calls(), 0);
});
Deno.test("cap is enforced before key read or model spend", async () => {
  const f = fixture();
  await fail(
    () => f.engine({ packet, mode: "quote", max_cost_sek: 0.0001 }, identity),
    "review_budget_exceeded",
  );
  eq(f.calls(), 0);
});
Deno.test("packet rejects cross repo, wrong builder, incomplete files and traversal", () => {
  for (
    const p of [
      { ...packet, repo: "other/repo" },
      { ...packet, builder_provider: "moonshot" },
      { ...packet, changed_files: 2 },
      { ...packet, files: [{ path: "../secret", before: null, after: "x" }] },
    ]
  ) {
    let denied = false;
    try {
      validate({ packet: p, mode: "quote", max_cost_sek: 20 });
    } catch {
      denied = true;
    }
    eq(denied, true);
  }
});
Deno.test("quote hash covers full immutable packet", async () => {
  eq(
    await digest(packet) ===
      await digest({ ...packet, head_sha: "d".repeat(40) }),
    false,
  );
});
Deno.test("empty settlement reply cannot become a verified receipt", async () => {
  const f = fixture({ emptySettlement: true }), q = await f.call("quote");
  await fail(() => f.call("review", q.quote_sha256), "review_unsettled");
  eq(f.calls(), 1);
});
Deno.test("mutated reservation is rejected before provider send", async () => {
  const f = fixture({ badReservation: true }), q = await f.call("quote");
  await fail(() => f.call("review", q.quote_sha256), "reservation_unverified");
  eq(f.calls(), 0);
  eq(f.patches[0].kostnad_sek, 0);
});
Deno.test("same head cannot be replayed after uncertain delivery", async () => {
  const f = fixture({ timeout: true }), q = await f.call("quote");
  await fail(() => f.call("review", q.quote_sha256), "review_unsettled");
  await fail(
    () => f.call("review", q.quote_sha256),
    "review_already_attempted",
  );
  eq(f.calls(), 1);
});
Deno.test("cache usage is settled with shared cache accounting", async () => {
  const f = fixture({
      usage: {
        prompt_tokens: 100,
        completion_tokens: 10,
        total_tokens: 110,
        prompt_tokens_details: { cached_tokens: 50 },
      },
    }),
    q = await f.call("quote"),
    r = await f.call("review", q.quote_sha256);
  eq(r.kind, "review");
  eq(f.patches[0].tokens_in, 50);
  eq(f.patches[0].cache_las_tokens, 50);
});
