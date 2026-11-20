/**
 * Fill discovery scorecard cost section from live ledger + dogfood fixtures.
 * Does NOT choose beachhead (Bevisplan L-02 — discovery still required).
 *
 * Usage: npx tsx src/g2/discovery-fill-cli.ts [--port 8787]
 */
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { G2_FIXTURES } from "./fixtures";

const port = Number(
  process.argv.includes("--port")
    ? process.argv[process.argv.indexOf("--port") + 1]
    : process.env.POLY_API_PORT ?? 8787,
);

async function main() {
  const base = `http://127.0.0.1:${port}`;
  const fixtureMs: Record<string, number> = {};
  for (const fix of G2_FIXTURES) {
    const t0 = Date.now();
    const res = await fetch(`${base}/workspaces/ws_demo/intent-sessions`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        requestId: `disc_${fix.id}_${Date.now()}`,
        input: fix.intentPrompt,
        mode: "CORRECT",
        clientCapabilities: ["dna:patch", "llm"],
      }),
    });
    if (!res.ok) {
      throw new Error(
        `Failed to post intent-session for ${fix.id}: ${res.status} ${res.statusText}`,
      );
    }
    fixtureMs[fix.id] = Date.now() - t0;
  }
  const lr = await fetch(`${base}/workspaces/ws_demo/ledger`);
  if (!lr.ok) {
    throw new Error(`Failed to fetch ledger: ${lr.status} ${lr.statusText}`);
  }
  const ledger = (await lr.json()) as {
    summary?: { tokensIn?: number; contentHash?: string };
  };
  const summary = ledger.summary ?? {};

  const here = dirname(fileURLToPath(import.meta.url));
  const template = readFileSync(join(here, "discovery-scorecard.md"), "utf8");
  const stamp = new Date().toISOString().slice(0, 10);
  const filled = template
    .replace(
      "| tokensIn | | |",
      `| tokensIn | ${summary.tokensIn ?? "?"} | (shared ledger) |`,
    )
    .replace(
      "| wallMs | | |",
      `| wallMs | ${fixtureMs["wedge-booking"] ?? "?"} | ${fixtureMs["contrast-inventory"] ?? "?"} |`,
    )
    .replace(
      "| ledger contentHash | | |",
      `| ledger contentHash | \`${summary.contentHash ?? ""}\` | same |`,
    );

  const outDir = join(here, "../../reports");
  mkdirSync(outDir, { recursive: true });
  const outPath = join(outDir, `G2-discovery-fill-${stamp}.md`);
  writeFileSync(
    outPath,
    [
      filled,
      "",
      "---",
      "",
      `_Auto-filled cost rows ${stamp}. Beachhead still **pending discovery**._`,
      "",
    ].join("\n"),
  );

  console.log(
    JSON.stringify(
      {
        g2: "discovery-fill",
        outPath,
        tokensIn: summary.tokensIn ?? null,
        fixtureMs,
        exit: "ok",
      },
      null,
      2,
    ),
  );
}

void main();
