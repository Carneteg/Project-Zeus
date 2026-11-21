/**
 * Drift Guard smoke (CURSOR_MASTER_BUILD_GUIDE §6):
 * live dispatch maps 422 → DRIFT_DETECTED, 401 → AUTH_REQUIRED, 200 → OK.
 * Uses loopback mock + injected fetch — no POLY_FABRIC_ALLOW_FETCH, no secrets.
 */
import http from "node:http";
import {
  IntegrationAuthVault,
  IntegrationFabric,
} from "./integration-fabric";
import type { OutboxEntry } from "./outbox";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

function entry(partial: Partial<OutboxEntry> & { id: string }): OutboxEntry {
  return {
    bridgeId: "bridge_drift",
    atom: "Atom.Bridge.Call",
    payload: { sku: "PAD-1" },
    idempotent: true,
    simulatedInDemo: false,
    createdAt: new Date().toISOString(),
    attempts: 0,
    ...partial,
  };
}

async function main() {
  const mock = http.createServer((req, res) => {
    const url = req.url ?? "/";
    if (url === "/ok") {
      res.writeHead(200, { "content-type": "application/json" });
      res.end(JSON.stringify({ ok: true }));
      return;
    }
    if (url === "/drift") {
      res.writeHead(422, { "content-type": "text/plain" });
      res.end("unknown field: sku");
      return;
    }
    if (url === "/auth") {
      res.writeHead(401, { "content-type": "application/json" });
      res.end(JSON.stringify({ error: "unauthorized" }));
      return;
    }
    if (url === "/err-array") {
      res.writeHead(500, { "content-type": "application/json" });
      res.end(JSON.stringify(["boom"]));
      return;
    }
    res.writeHead(500);
    res.end("nope");
  });

  await new Promise<void>((resolve) => {
    mock.listen(0, "127.0.0.1", () => resolve());
  });
  const addr = mock.address();
  assert(addr && typeof addr === "object", "mock port");
  const base = `http://127.0.0.1:${addr.port}`;

  const vault = new IntegrationAuthVault();
  const fabric = new IntegrationFabric(vault, {
    fetchImpl: fetch,
    allowLiveFetch: true,
  });

  vault.saveConnection(
    {
      bridgeId: "bridge_ok",
      workspaceId: "ws_demo",
      protocol: "REST_OPENAPI",
      endpointUrl: `${base}/ok`,
      authType: "BEARER",
      grantedScopes: [],
    },
    "tok_demo",
  );
  vault.saveConnection({
    bridgeId: "bridge_drift",
    workspaceId: "ws_demo",
    protocol: "REST_OPENAPI",
    endpointUrl: `${base}/drift`,
    authType: "NONE",
    grantedScopes: [],
  });
  vault.saveConnection({
    bridgeId: "bridge_auth",
    workspaceId: "ws_demo",
    protocol: "MCP_HTTP",
    endpointUrl: `${base}/auth`,
    authType: "BEARER",
    grantedScopes: [],
  });

  const sim = await fabric.dispatchOutbox("ws_demo", [
    entry({ id: "ob_sim", simulatedInDemo: true, bridgeId: "bridge_ok" }),
  ]);
  assert(sim[0]?.status === "OK" && sim[0]?.simulated === true, "simulated path");

  const ok = await fabric.dispatchOutbox("ws_demo", [
    entry({ id: "ob_ok", bridgeId: "bridge_ok" }),
  ]);
  assert(ok[0]?.status === "OK" && ok[0]?.simulated === false, "live OK");
  assert(ok[0]?.responsePayload?.ok === true, "live OK payload");

  const drift = await fabric.dispatchOutbox("ws_demo", [
    entry({ id: "ob_drift", bridgeId: "bridge_drift", payload: { sku: "PAD-1" } }),
  ]);
  assert(drift[0]?.status === "DRIFT_DETECTED", "422 → DRIFT_DETECTED");
  assert(
    drift[0]?.driftProposal?.message.includes("422"),
    "drift proposal names status",
  );
  assert(
    drift[0]?.driftProposal?.failedPayload?.sku === "PAD-1",
    "failedPayload preserved",
  );
  assert(
    String(drift[0]?.badge).startsWith("Drift Detected:"),
    "drift badge",
  );

  const auth = await fabric.dispatchOutbox("ws_demo", [
    entry({ id: "ob_auth", bridgeId: "bridge_auth" }),
  ]);
  assert(auth[0]?.status === "AUTH_REQUIRED", "401 → AUTH_REQUIRED");

  vault.saveConnection({
    bridgeId: "bridge_500",
    workspaceId: "ws_demo",
    protocol: "REST_OPENAPI",
    endpointUrl: `${base}/nope`,
    authType: "NONE",
    grantedScopes: [],
  });
  const errRetry = await fabric.dispatchOutbox("ws_demo", [
    entry({ id: "ob_err_retry", bridgeId: "bridge_500", idempotent: true }),
  ]);
  assert(errRetry[0]?.status === "ERROR", "500 → ERROR");
  assert(errRetry[0]?.timeoutPolicy === "RETRY", "AT-19 idempotent → RETRY");

  const errManual = await fabric.dispatchOutbox("ws_demo", [
    entry({
      id: "ob_err_manual",
      bridgeId: "bridge_500",
      idempotent: false,
    }),
  ]);
  assert(errManual[0]?.status === "ERROR", "500 → ERROR (manual)");
  assert(
    errManual[0]?.timeoutPolicy === "MANUAL_RECONCILE",
    "AT-19 non-idempotent → MANUAL_RECONCILE",
  );

  vault.saveConnection({
    bridgeId: "bridge_err_array",
    workspaceId: "ws_demo",
    protocol: "REST_OPENAPI",
    endpointUrl: `${base}/err-array`,
    authType: "NONE",
    grantedScopes: [],
  });
  const errArray = await fabric.dispatchOutbox("ws_demo", [
    entry({ id: "ob_err_array", bridgeId: "bridge_err_array" }),
  ]);
  assert(errArray[0]?.status === "ERROR", "array body → ERROR");
  assert(
    Array.isArray(errArray[0]?.responsePayload?.data),
    "non-object JSON wrapped as { data }",
  );
  assert(
    errArray[0]?.responsePayload?.httpStatus === 500,
    "httpStatus preserved on wrapped ERROR",
  );

  // Gated fabric (default): connected bridge stays queued, no network.
  const gated = new IntegrationFabric(vault);
  const queued = await gated.dispatchOutbox("ws_demo", [
    entry({ id: "ob_queued", bridgeId: "bridge_ok" }),
  ]);
  assert(queued[0]?.status === "OK", "gated OK");
  assert(
    (queued[0]?.responsePayload as { queued?: boolean })?.queued === true,
    "gated queued marker",
  );

  await new Promise<void>((resolve, reject) => {
    mock.close((err) => (err ? reject(err) : resolve()));
  });

  console.log(
    JSON.stringify(
      {
        driftGuard: "ok",
        paths: [
          "simulated",
          "OK",
          "DRIFT_DETECTED",
          "AUTH_REQUIRED",
          "ERROR_RETRY",
          "ERROR_MANUAL",
          "ERROR_WRAP",
          "gated",
        ],
        exit: "ok",
      },
      null,
      2,
    ),
  );
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
