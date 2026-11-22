/**
 * G2 — Independent consumer CLI against documented HTTP API (same runtime artifact).
 * Runs wedge + contrasting fixtures; measures tokens/calls from /ledger + wall time.
 *
 * Usage: npx tsx src/g2/dogfood-cli.ts [--port 8787]
 */
import { G2_FIXTURES } from "./fixtures";
import { demoAdminAuthHeaders } from "./http-session";

const port = Number(
  process.argv.includes("--port")
    ? process.argv[process.argv.indexOf("--port") + 1]
    : process.env.POLY_API_PORT ?? 8787,
);

async function main() {
  const base = `http://127.0.0.1:${port}`;
  const started = Date.now();
  const steps: Array<{ step: string; ok: boolean; ms: number; detail?: string }> = [];
  const auth = await demoAdminAuthHeaders(base);

  async function step(name: string, fn: () => Promise<string | void>) {
    const t0 = Date.now();
    try {
      const detail = (await fn()) ?? undefined;
      steps.push({ step: name, ok: true, ms: Date.now() - t0, detail });
    } catch (e) {
      steps.push({
        step: name,
        ok: false,
        ms: Date.now() - t0,
        detail: e instanceof Error ? e.message : String(e),
      });
    }
  }

  await step("health.live", async () => {
    const r = await fetch(`${base}/health/live`);
    if (!r.ok) throw new Error(`status ${r.status}`);
  });

  await step("pcs.manifest", async () => {
    const r = await fetch(`${base}/workspaces/ws_demo/pcs/manifest`, {
      headers: auth,
    });
    if (!r.ok) throw new Error(`status ${r.status}`);
    const j = (await r.json()) as { pcsVersion?: string; atoms?: Array<{ id: string }> };
    if (j.pcsVersion !== "0.1") throw new Error("bad pcsVersion");
    return j.pcsVersion;
  });

  for (const fix of G2_FIXTURES) {
    await step(`fixture.${fix.id}`, async () => {
      const r = await fetch(`${base}/workspaces/ws_demo/intent-sessions`, {
        method: "POST",
        headers: { ...auth, "content-type": "application/json" },
        body: JSON.stringify({
          requestId: `dogfood_${fix.id}_${Date.now()}`,
          input: fix.intentPrompt,
          mode: "CORRECT",
          clientCapabilities: ["dna:patch", "llm"],
        }),
      });
      if (!r.ok) throw new Error(`status ${r.status}`);
      return fix.kind;
    });
  }

  await step("ledger.read", async () => {
    const r = await fetch(`${base}/workspaces/ws_demo/ledger`, { headers: auth });
    if (!r.ok) throw new Error(`status ${r.status}`);
    const j = (await r.json()) as { summary?: { tokensIn?: number; contentHash?: string } };
    return `tokensIn=${j.summary?.tokensIn ?? 0} hash=${j.summary?.contentHash ?? ""}`;
  });

  const wallMs = Date.now() - started;
  const failed = steps.filter((s) => !s.ok).length;
  const report = {
    g2: "dogfood-cli",
    port,
    wallMs,
    fixtures: G2_FIXTURES.map((f) => f.id),
    failed,
    steps,
    exit: failed === 0 ? "ok" : "fail",
  };
  console.log(JSON.stringify(report, null, 2));
  process.exit(failed === 0 ? 0 : 1);
}

void main();
