/**
 * G2 cost baseline — dogfood + forbidden-diff + ledger snapshot → report.
 * Usage: npx tsx src/g2/cost-baseline-cli.ts [--port 8787]
 */
import { writeFileSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { G2_FIXTURES } from "./fixtures";
import { runForbiddenDiff } from "./forbidden-diff";
import { demoAdminAuthHeaders } from "./http-session";

const port = Number(
  process.argv.includes("--port")
    ? process.argv[process.argv.indexOf("--port") + 1]
    : process.env.POLY_API_PORT ?? 8787,
);

async function main() {
  const base = `http://127.0.0.1:${port}`;
  const started = Date.now();
  const auth = await demoAdminAuthHeaders(base);
  const fixtureRuns: Array<{
    id: string;
    kind: string;
    ok: boolean;
    ms: number;
  }> = [];

  for (const fix of G2_FIXTURES) {
    const t0 = Date.now();
    try {
      const r = await fetch(`${base}/workspaces/ws_demo/intent-sessions`, {
        method: "POST",
        headers: { ...auth, "content-type": "application/json" },
        body: JSON.stringify({
          requestId: `cost_${fix.id}_${Date.now()}`,
          input: fix.intentPrompt,
          mode: "CORRECT",
          clientCapabilities: ["dna:patch", "llm"],
        }),
      });
      fixtureRuns.push({
        id: fix.id,
        kind: fix.kind,
        ok: r.ok,
        ms: Date.now() - t0,
      });
    } catch {
      fixtureRuns.push({
        id: fix.id,
        kind: fix.kind,
        ok: false,
        ms: Date.now() - t0,
      });
    }
  }

  let ledger: {
    summary?: { tokensIn?: number; tokensOut?: number; contentHash?: string };
  } = {};
  try {
    const lr = await fetch(`${base}/workspaces/ws_demo/ledger`, { headers: auth });
    ledger = (await lr.json()) as typeof ledger;
  } catch {
    /* leave empty */
  }

  const fdiff = await runForbiddenDiff(base);
  const wallMs = Date.now() - started;
  const failed =
    fixtureRuns.filter((f) => !f.ok).length + (fdiff.exit === "ok" ? 0 : 1);

  const payload = {
    g2: "cost-baseline",
    port,
    wallMs,
    fixtures: fixtureRuns,
    ledger: ledger.summary ?? null,
    forbiddenDiff: { exit: fdiff.exit, atomSetHash: fdiff.atomSetHash },
    exit: failed === 0 ? "ok" : "fail",
  };

  console.log(JSON.stringify(payload, null, 2));

  const here = dirname(fileURLToPath(import.meta.url));
  const outDir = join(here, "../../reports");
  mkdirSync(outDir, { recursive: true });
  const stamp = new Date().toISOString().slice(0, 10);
  writeFileSync(
    join(outDir, `G2-cost-baseline-${stamp}.md`),
    [
      `# G2 cost baseline — ${stamp}`,
      "",
      "Mock/local stack. Not a commercial claim. Keyed LLM cost is separate (BK-C).",
      "",
      "```json",
      JSON.stringify(payload, null, 2),
      "```",
      "",
      `Exit: **${payload.exit}**`,
      "",
    ].join("\n"),
  );

  process.exit(failed === 0 ? 0 : 1);
}

void main();
