/**
 * CLI: npx tsx src/g2/forbidden-diff-cli.ts [--port 8787]
 */
import { writeFileSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { runForbiddenDiff } from "./forbidden-diff";

const port = Number(
  process.argv.includes("--port")
    ? process.argv[process.argv.indexOf("--port") + 1]
    : process.env.POLY_API_PORT ?? 8787,
);

async function main() {
  const base = `http://127.0.0.1:${port}`;
  const report = await runForbiddenDiff(base);
  console.log(JSON.stringify(report, null, 2));

  const here = dirname(fileURLToPath(import.meta.url));
  const outDir = join(here, "../../reports");
  mkdirSync(outDir, { recursive: true });
  const stamp = new Date().toISOString().slice(0, 10);
  writeFileSync(
    join(outDir, `G2-forbidden-diff-${stamp}.md`),
    [
      `# G2 forbidden-diff — ${stamp}`,
      "",
      "Same-binary check: wedge + contrast against one HTTP artifact.",
      "",
      "```json",
      JSON.stringify(report, null, 2),
      "```",
      "",
      report.exit === "ok"
        ? "Exit: **ok** (no forbidden domain forks)."
        : `Exit: **fail** — ${report.forbidden.join("; ")}`,
      "",
    ].join("\n"),
  );

  process.exit(report.exit === "ok" ? 0 : 1);
}

void main();
