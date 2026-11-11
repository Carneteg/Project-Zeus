import {
  generateKeyPair,
  type JWTVerifyGetKey,
  SignJWT,
} from "npm:jose@6.2.15";
import { AUDIENCE, ISSUER, verifyReviewer } from "./auth.ts";
import { makeHandler } from "./handler.ts";
import { MODEL, PROJECT } from "../vaxel/pr_review.ts";
const now = new Date("2026-11-09T05:00:00Z"), iat = now.getTime() / 1000;
const claims = {
  iss: ISSUER,
  aud: AUDIENCE,
  sub:
    "repo:Carneteg@83163288/Project-Zeus@1342799409:environment:zeus-readback",
  repository: "Carneteg/Project-Zeus",
  repository_id: "1342799409",
  repository_owner_id: "83163288",
  ref: "refs/heads/main",
  ref_type: "branch",
  workflow_ref:
    "Carneteg/Project-Zeus/.github/workflows/zeus-kimi-review.yml@refs/heads/main",
  event_name: "workflow_dispatch",
  actor: "Carneteg",
  actor_id: "83163288",
  run_attempt: "1",
  run_id: "123",
  sha: "a".repeat(40),
  iat,
  exp: iat + 300,
  jti: "identity-1",
};
const { privateKey, publicKey } = await generateKeyPair("RS256");
const key: JWTVerifyGetKey = () => Promise.resolve(publicKey);
async function token(p: Record<string, unknown>) {
  return await new SignJWT(p).setProtectedHeader({ alg: "RS256" }).sign(
    privateKey,
  );
}
Deno.test("real signed owner/main/manual identity passes", async () => {
  await verifyReviewer(await token(claims), key, now);
});
for (
  const [field, value] of Object.entries({
    iss: "https://evil.test",
    aud: "zeus-readback:zxxxmxrhvhxpvgqebqhb",
    sub: "repo:other/repo:environment:zeus-readback",
    repository: "other/repo",
    repository_id: "2",
    repository_owner_id: "2",
    ref: "refs/heads/evil",
    ref_type: "tag",
    workflow_ref:
      "Carneteg/Project-Zeus/.github/workflows/zeus-readback.yml@refs/heads/main",
    event_name: "pull_request",
    actor: "other",
    actor_id: "2",
    run_attempt: "2",
    run_id: "../bad",
    sha: "not-sha",
    exp: iat - 10,
  })
) {
  Deno.test("signed wrong " + field + " is denied", async () => {
    let denied = false;
    try {
      await verifyReviewer(
        await token({ ...claims, [field]: value }),
        key,
        now,
      );
    } catch {
      denied = true;
    }
    if (!denied) throw new Error("accepted " + field);
  });
}
Deno.test("disabled endpoint never reads secrets or spends", async () => {
  let called = false;
  const h = makeHandler({ enabled: false, url: "bad", key: "unused" }, () => {
    called = true;
    throw new Error();
  });
  const r = await h(new Request("https://local", { method: "POST" }));
  if (r.status !== 503 || called) throw new Error("disabled failed");
});
Deno.test("unsigned/unauthorized call never reaches storage", async () => {
  let called = false;
  const h = makeHandler({
    enabled: true,
    url: "https://zxxxmxrhvhxpvgqebqhb.supabase.co",
    key: "unused",
  }, () => {
    throw new Error("SECRET");
  }, () => {
    called = true;
    throw new Error();
  });
  const r = await h(
    new Request("https://local", {
      method: "POST",
      headers: { authorization: "Bearer fake" },
    }),
  );
  if (r.status !== 401 || called || (await r.text()).includes("SECRET")) {
    throw new Error("auth failed");
  }
});
Deno.test("signed OIDC -> handler -> reservation -> fixed adapter -> accounted receipt", async () => {
  let paid = 0, reserved = false, settled = false;
  const id = "00000000-0000-4000-8000-000000000001";
  const head = "b".repeat(40),
    packet = {
      repo: "Carneteg/Project-Zeus",
      pr: 660,
      head_sha: head,
      base_sha: "a".repeat(40),
      builder_provider: "openai",
      changed_files: 1,
      files: [{ path: "app.py", before: "x=1", after: "x=2" }],
      checks: [],
    };
  const fetcher: typeof fetch = async (u, init) => {
    const s = String(u),
      j = (v: unknown) =>
        new Response(JSON.stringify(v), {
          headers: { "content-type": "application/json" },
        });
    if (s === "https://api.moonshot.ai/v1/chat/completions") {
      if (!reserved) throw new Error("unreserved");
      paid++;
      return j({
        model: MODEL,
        usage: { prompt_tokens: 100, completion_tokens: 10 },
        choices: [{
          finish_reason: "stop",
          message: {
            content: JSON.stringify({
              head_sha: head,
              files_reviewed: ["app.py"],
              verdict: "no_findings",
              findings: [],
            }),
          },
        }],
      });
    }
    if (!s.startsWith(PROJECT + "/rest/v1/")) throw new Error("wrong host");
    if (s.includes("zeus_workspaces?")) {
      return j([{
        id: "ws",
        status: "aktiv",
        vaxel_pa: true,
        tillatna_leverantorer: ["moonshot"],
      }]);
    }
    if (s.includes("zeus_providers?")) return j([{ id: "moonshot" }]);
    if (s.includes("zeus_secrets?")) {
      return j([{ kind: "moonshot", status: "fungerar" }]);
    }
    if (s.includes("zeus_installningar?")) return j([]);
    if (s.includes("zeus_model_prices?")) {
      return j([{
        kontrollerad_den: "2026-11-09",
        sek_per_mtok_in: 33,
        sek_per_mtok_out: 165,
      }]);
    }
    if (s.includes("idempotency_key=")) return j([]);
    if (s.endsWith("rpc/zeus_edge_read_secret")) return j("provider-key");
    if (init?.method === "POST") {
      reserved = true;
      return j([{
        id,
        status: "reserverad",
        ...JSON.parse(String(init.body)),
      }]);
    }
    if (init?.method === "PATCH") {
      settled = true;
      return j([{ id, ...JSON.parse(String(init.body)) }]);
    }
    throw new Error("unexpected request");
  };
  const h = makeHandler(
    { enabled: true, url: PROJECT, key: "internal" },
    (t) => verifyReviewer(t, key, now),
    fetcher,
    () => now,
  );
  const signed = await token(claims),
    request = (b: unknown) =>
      new Request("https://local", {
        method: "POST",
        headers: {
          authorization: "Bearer " + signed,
          "content-type": "application/json",
        },
        body: JSON.stringify(b),
      });
  const q = await h(request({ packet, mode: "quote", max_cost_sek: 50 }));
  if (q.status !== 200) throw new Error(await q.text());
  const quote = await q.json();
  if (paid || reserved) throw new Error("quote spent");
  const r = await h(
    request({
      packet,
      mode: "review",
      max_cost_sek: 50,
      quote_sha256: quote.quote_sha256,
    }),
  );
  const result = await r.json();
  if (
    r.status !== 200 || result.kind !== "review" || result.receipt_id !== id ||
    !settled || paid !== 1 || result.verified_by.run_id !== "123"
  ) throw new Error(JSON.stringify(result));
});
