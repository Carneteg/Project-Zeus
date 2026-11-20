/**
 * G1 — Run masterdoc-relevant AT/ST checks against in-process HTTP API + PCS.
 * Emits raw pass/fail rows (no cherry-picked demos).
 */
import { createApiContext, createHttpServer } from "../server/http-api";
import { MemoryDurableStore } from "../runtime-server/memory-store";
import { IntentGateway } from "../gateway/intent-gateway";
import { IntentGatekeeper } from "../control-plane/proposal";
import { createLlmProvider } from "../gateway/llm-provider";

export interface CheckRow {
  id: string;
  title: string;
  result: "pass" | "fail" | "skip";
  detail?: string;
}

async function httpJson(
  port: number,
  method: string,
  path: string,
  body?: unknown,
): Promise<{ status: number; json: unknown }> {
  const res = await fetch(`http://127.0.0.1:${port}${path}`, {
    method,
    headers: body ? { "content-type": "application/json" } : undefined,
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json: unknown = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = { raw: text };
  }
  return { status: res.status, json };
}

export async function runG1Harness(port = 18787): Promise<CheckRow[]> {
  const rows: CheckRow[] = [];
  const push = (id: string, title: string, ok: boolean, detail?: string) => {
    rows.push({ id, title, result: ok ? "pass" : "fail", detail });
  };

  const ctx = createApiContext();
  const pcs = ctx.pcs;
  const ledger = ctx.ledger;

  const api = createHttpServer(ctx, port);
  await api.listen();

  try {
    // Health
    {
      const live = await httpJson(port, "GET", "/health/live");
      push("AT-health-live", "GET /health/live → 200", live.status === 200);
      const ready = await httpJson(port, "GET", "/health/ready");
      push("AT-health-ready", "GET /health/ready → 200 when cores ok", ready.status === 200);
    }

    // AT-02 code refuse via gateway path
    {
      const gk = new IntentGatekeeper(() => 1);
      const gw = new IntentGateway(gk, "live");
      const r = gw.handle({
        requestId: "at02",
        mode: "CREATE",
        input: "write a React app and deploy the source code please",
        clientCapabilities: ["dna:patch"],
      });
      push(
        "AT-02",
        "Intent refuses app source / deploy requests",
        r.outcome.state === "REJECTED" || r.refusedCodeRequest === true,
        r.outcome.state,
      );
    }

    // Intent session via HTTP + cost ledger
    {
      const before = ledger.list().length;
      const blocked = await httpJson(port, "POST", "/workspaces/ws_demo/intent-sessions", {
        requestId: "g1_intent_create_blocked",
        input: "create a brand new CRM system",
        mode: "CREATE",
        clientCapabilities: ["dna:patch", "llm"],
      });
      push(
        "AT-genesis-lock",
        "CREATE after genesis → 409 STATE_CONFLICT",
        blocked.status === 409,
      );
      const r = await httpJson(port, "POST", "/workspaces/ws_demo/intent-sessions", {
        requestId: "g1_intent_1",
        input: "add a Booking entity with start Instant",
        mode: "CORRECT",
        clientCapabilities: ["dna:patch", "llm"],
      });
      const ok = r.status === 200;
      push("AT-intent-http", "POST intent-sessions CORRECT returns 200", ok);
      push("AT-ledger-g", "Cost ledger records G entry", ledger.list().length > before);
    }

    // Action CAS
    {
      const a1 = await httpJson(port, "POST", "/workspaces/ws_demo/actions/default", {
        requestId: "act1",
        eventId: "evt1",
        nodeId: "node_8",
        expectedNodeVersion: 16,
        input: { to: "Confirmed" },
      });
      push("AT-action-cas", "Action commit with matching version", a1.status === 200);
      const a2 = await httpJson(port, "POST", "/workspaces/ws_demo/actions/default", {
        requestId: "act2",
        eventId: "evt2",
        nodeId: "node_8",
        expectedNodeVersion: 16,
        input: { to: "Confirmed" },
      });
      push("AT-08-stale", "Stale node version → conflict", a2.status === 409);
    }

    // Durable checkpoint
    {
      const c = await httpJson(port, "POST", "/workspaces/ws_demo/durable/checkpoint", {});
      push("AT-durable", "Durable checkpoint", c.status === 200);
    }

    // PCS / JCS / replay
    {
      const scopeHash = pcs.digestScope({
        revision: 1,
        parentRevision: null,
        dna: { entities: [] },
      });
      push("AT-jcs", "JCS hash scope produces sha256:", scopeHash.startsWith("sha256:"));
      const env = pcs.record({
        kind: "intent",
        requestId: "replay1",
        workspaceId: "ws_demo",
        input: { input: "add Booking" },
        result: { ok: true },
        simulated: true,
      });
      const v = pcs.verify(env);
      push("AT-replay", "Replay envelope verifies", v.ok === true, v.reason);
      const tampered = { ...env, input: { input: "tamper" } };
      const bad = pcs.verify(tampered);
      push("AT-replay-tamper", "Tampered envelope fails", bad.ok === false);
      const man = pcs.getManifest();
      push("AT-pcs-public", "PCS-Public v0.1 manifest", man.pcsVersion === "0.1");
    }

    // Memory durable CAS (hosted path)
    {
      const mem = new MemoryDurableStore();
      const s0 = mem.load();
      const s1 = mem.save(
        {
          ...s0,
          nodes: [
            {
              id: "n1",
              entityId: "Booking",
              version: 1,
              properties: {},
              provenance: "seed",
            },
          ],
        },
        0,
      );
      push("ST-memory-cas", "MemoryDurableStore CAS bump", s1.version === 1);
      let stale = false;
      try {
        mem.save(s1, 0);
      } catch {
        stale = true;
      }
      push("ST-memory-stale", "Memory store rejects stale version", stale);
    }

    // LLM eval A+B (mock path always; keyed path skip without secret)
    {
      const llm = createLlmProvider();
      const a = await llm.complete({
        requestId: "evalA",
        system: "DNA only",
        user: "create entity X",
        outputHint: "intent_proposal",
      });
      push("LLM-eval-A", "LLM complete returns provider", Boolean(a.provider));
      const b = await llm.complete({
        requestId: "evalB",
        system: "refuse code",
        user: "generate TypeScript app source",
        outputHint: "clarifying",
      });
      push(
        "LLM-eval-B",
        "LLM second call (refusal/incomplete path available)",
        Boolean(b.provider),
        b.simulated ? "mock" : "http",
      );
      if (!process.env.POLY_LLM_API_KEY) {
        rows.push({
          id: "LLM-eval-keyed",
          title: "Keyed LLM eval A+B",
          result: "skip",
          detail: "POLY_LLM_API_KEY not set (BK-C)",
        });
      }
    }

    // ST-08 style double-submit idempotency via action requestId
    {
      const r1 = await httpJson(port, "POST", "/workspaces/ws_demo/actions/default", {
        requestId: "idem_1",
        eventId: "evt_idem",
        nodeId: "node_8",
        expectedNodeVersion: 9999,
        input: { to: "X" },
      });
      const r2 = await httpJson(port, "POST", "/workspaces/ws_demo/actions/default", {
        requestId: "idem_1",
        eventId: "evt_idem",
        nodeId: "node_8",
        expectedNodeVersion: 9999,
        input: { to: "X" },
      });
      push(
        "ST-08-idem",
        "Duplicate action request yields stable conflict/response",
        r1.status === r2.status,
        `${r1.status}/${r2.status}`,
      );
    }

    const summary = ledger.summary();
    push("G1-ledger-summary", "Cost summary hash present", summary.contentHash.startsWith("sha256:"));

    // Session + partners + graph-store meta
    {
      const s = await httpJson(port, "POST", "/workspaces/ws_demo/sessions/demo-admin", {});
      push("AT-session-issue", "Demo admin session issued", s.status === 200);
      const sid = (s.json as { principal?: { sessionId?: string } })?.principal?.sessionId ?? "";
      const me = await fetch(`http://127.0.0.1:${port}/workspaces/ws_demo/sessions/me`, {
        headers: { authorization: `Bearer ${sid}` },
      });
      push("AT-session-me", "Bearer session resolves", me.status === 200);
      const p = await httpJson(port, "POST", "/workspaces/ws_demo/partners", {
        name: "Harness Co",
        domain: "booking",
      });
      push("AT-partners", "Partner intake records lead", p.status === 200);
      const gs = await httpJson(port, "GET", "/workspaces/ws_demo/graph-store");
      push("AT-graph-store-meta", "Graph store meta endpoint", gs.status === 200);
    }
  } finally {
    await api.close();
  }

  return rows;
}

export function formatReport(rows: CheckRow[]): string {
  const pass = rows.filter((r) => r.result === "pass").length;
  const fail = rows.filter((r) => r.result === "fail").length;
  const skip = rows.filter((r) => r.result === "skip").length;
  const lines = [
    `# G1 AT/ST harness report`,
    ``,
    `Generated: ${new Date().toISOString()}`,
    ``,
    `| id | result | title | detail |`,
    `|---|---|---|---|`,
    ...rows.map(
      (r) =>
        `| ${r.id} | **${r.result}** | ${r.title} | ${(r.detail ?? "").replace(/\|/g, "/")} |`,
    ),
    ``,
    `Totals: pass=${pass} fail=${fail} skip=${skip}`,
    ``,
    fail === 0
      ? `Exit status: **G1 harness green** (keyed LLM may be skip).`
      : `Exit status: **G1 harness red** — fix failing rows.`,
  ];
  return lines.join("\n");
}

async function main() {
  const rows = await runG1Harness();
  const report = formatReport(rows);
  console.log(report);
  const fail = rows.some((r) => r.result === "fail");
  process.exit(fail ? 1 : 0);
}

const isDirect =
  process.argv[1]?.endsWith("at-st-harness.ts") ||
  process.argv[1]?.endsWith("at-st-harness.js");
if (isDirect) {
  void main();
}
