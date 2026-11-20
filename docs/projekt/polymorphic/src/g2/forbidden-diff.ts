/**
 * G2 same-binary / forbidden-diff: wedge vs contrast must share one runtime
 * artifact; domain-specific drift in PCS atom ids / HTTP shape is flagged.
 */
import { createHash } from "node:crypto";
import { G2_FIXTURES, type DogfoodFixture } from "./fixtures";

export interface FixtureProbe {
  fixtureId: string;
  kind: DogfoodFixture["kind"];
  intentStatus: number;
  intentKeys: string[];
  intentHash: string;
  expectedAtoms: string[];
}

export interface ForbiddenDiffReport {
  g2: "forbidden-diff";
  pcsVersion: string | null;
  atomIds: string[];
  atomSetHash: string;
  probes: FixtureProbe[];
  forbidden: string[];
  exit: "ok" | "fail";
}

function stableHash(value: unknown): string {
  const raw = JSON.stringify(value);
  return `sha256:${createHash("sha256").update(raw).digest("hex")}`;
}

function sortedKeys(obj: unknown): string[] {
  if (!obj || typeof obj !== "object" || Array.isArray(obj)) return [];
  return Object.keys(obj as Record<string, unknown>).sort();
}

export async function runForbiddenDiff(
  baseUrl: string,
): Promise<ForbiddenDiffReport> {
  const forbidden: string[] = [];
  const probes: FixtureProbe[] = [];

  const manifestRes = await fetch(`${baseUrl}/workspaces/ws_demo/pcs/manifest`);
  if (!manifestRes.ok) {
    forbidden.push(`pcs.manifest status ${manifestRes.status}`);
  }
  const manifest = (await manifestRes.json().catch(() => ({}))) as {
    pcsVersion?: string;
    atoms?: Array<{ id: string }>;
  };
  const atomIds = (manifest.atoms ?? []).map((a) => a.id).sort();
  const atomSetHash = stableHash(atomIds);
  if (manifest.pcsVersion !== "0.1") {
    forbidden.push(`pcsVersion expected 0.1 got ${manifest.pcsVersion ?? "null"}`);
  }

  for (const fix of G2_FIXTURES) {
    const r = await fetch(`${baseUrl}/workspaces/ws_demo/intent-sessions`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        requestId: `fdiff_${fix.id}_${Date.now()}`,
        input: fix.intentPrompt,
        mode: "CREATE",
        clientCapabilities: ["dna:patch", "llm"],
      }),
    });
    const body = await r.json().catch(() => ({}));
    const keys = sortedKeys(body);
    probes.push({
      fixtureId: fix.id,
      kind: fix.kind,
      intentStatus: r.status,
      intentKeys: keys,
      intentHash: stableHash({ status: r.status, keys }),
      expectedAtoms: fix.expectedAtoms,
    });
    if (!r.ok) forbidden.push(`fixture.${fix.id} status ${r.status}`);
    for (const atom of fix.expectedAtoms) {
      if (!atomIds.includes(atom)) {
        forbidden.push(`fixture.${fix.id} missing atom ${atom} in PCS`);
      }
    }
  }

  // Same-binary: response key shape must match across fixtures (no domain forks).
  if (probes.length >= 2) {
    const keySig = probes.map((p) => p.intentKeys.join(","));
    if (new Set(keySig).size > 1) {
      forbidden.push("intent response key shape differs across fixtures (forbidden domain fork)");
    }
  }

  return {
    g2: "forbidden-diff",
    pcsVersion: manifest.pcsVersion ?? null,
    atomIds,
    atomSetHash,
    probes,
    forbidden,
    exit: forbidden.length === 0 ? "ok" : "fail",
  };
}
