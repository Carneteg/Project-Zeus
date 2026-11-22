/**
 * Smoke: SessionStore-bound persona; admin-only restore; admin mint lock; CORS never `*`.
 */
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { AddressInfo } from "node:net";
import WebSocket from "ws";
import { createApiContext, createHttpServer } from "./http-api";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const prevMint = process.env.POLY_DEMO_ALLOW_ADMIN_MINT;
process.env.POLY_DEMO_ALLOW_ADMIN_MINT = "1";

const dir = mkdtempSync(join(tmpdir(), "poly-auth-"));
const ctx = createApiContext(dir, { fixture: "padel" });
const api = createHttpServer(ctx, 0);
await new Promise<void>((resolve) => {
  api.server.listen(0, "127.0.0.1", () => resolve());
});
const port = (api.server.address() as AddressInfo).port;
const base = `http://127.0.0.1:${port}`;

try {
  const noAuth = await fetch(`${base}/api/lens/lens_bookings`, {
    headers: { "x-persona": "admin" },
  });
  assert(noAuth.status === 401, `spoof header alone must 401, got ${noAuth.status}`);

  const mintB = await fetch(`${base}/workspaces/ws_demo/sessions/demo`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ persona: "kund_b" }),
  });
  assert(mintB.status === 200, "mint kund_b");
  const kundB = (await mintB.json()) as {
    principal: { sessionId: string; cursorViewerSub?: string };
  };
  const sidB = kundB.principal.sessionId;
  assert(
    Boolean(kundB.principal.cursorViewerSub),
    "mint must bind cursorViewerSub",
  );

  const restoreDenied = await fetch(`${base}/api/time-machine/restore`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      authorization: `Bearer ${sidB}`,
    },
    body: JSON.stringify({ revision: 1 }),
  });
  assert(restoreDenied.status === 403, `kund restore must 403, got ${restoreDenied.status}`);

  const mintA = await fetch(`${base}/workspaces/ws_demo/sessions/demo`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ persona: "admin" }),
  });
  assert(mintA.status === 200, "mint admin with unlock");
  const admin = (await mintA.json()) as { principal: { sessionId: string } };

  const lens = await fetch(`${base}/api/lens/lens_bookings`, {
    headers: {
      authorization: `Bearer ${sidB}`,
      "x-persona": "admin",
    },
  });
  assert(lens.status === 200, "lens with session");
  const view = (await lens.json()) as { rows: unknown[] };
  assert(view.rows.length === 1, `kund_b sees 1 row, got ${view.rows.length}`);

  // Transition on unseen node denied for kund_b
  const trDenied = await fetch(`${base}/api/state/transition`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      authorization: `Bearer ${sidB}`,
    },
    body: JSON.stringify({
      nodeId: "node_booking_1",
      stateMachineId: "sm_booking_status",
      transitionId: "tr_confirm",
    }),
  });
  assert(trDenied.status === 403, `kund transition unseen must 403, got ${trDenied.status}`);

  const mut = await fetch(`${base}/workspaces/ws_demo/actions/default`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({}),
  });
  assert(mut.status === 401, "mutation without session");

  const opt = await fetch(`${base}/health/live`, {
    method: "OPTIONS",
    headers: { origin: "https://evil.example" },
  });
  const acao = opt.headers.get("access-control-allow-origin");
  assert(acao !== "*", "CORS must not be *");

  const badWs = new WebSocket(`ws://127.0.0.1:${port}/ws?persona=admin`);
  const badMsg = await new Promise<Record<string, unknown>>((resolve, reject) => {
    const t = setTimeout(() => reject(new Error("ws timeout")), 5000);
    badWs.on("message", (d) => {
      clearTimeout(t);
      resolve(JSON.parse(String(d)) as Record<string, unknown>);
    });
    badWs.on("error", (e) => {
      clearTimeout(t);
      reject(e);
    });
  });
  assert(badMsg.code === "AUTH_REQUIRED", "ws auth required");
  badWs.close();

  const goodWs = new WebSocket(
    `ws://127.0.0.1:${port}/ws?sessionId=${encodeURIComponent(sidB)}&lensId=default`,
  );
  const goodMsg = await new Promise<Record<string, unknown>>((resolve, reject) => {
    const t = setTimeout(() => reject(new Error("ws ok timeout")), 5000);
    goodWs.on("message", (d) => {
      clearTimeout(t);
      resolve(JSON.parse(String(d)) as Record<string, unknown>);
    });
    goodWs.on("error", (e) => {
      clearTimeout(t);
      reject(e);
    });
  });
  assert(goodMsg.type === "LENS_PROJECTION", "ws projection");
  assert(goodMsg.persona === "kund_b", "ws persona from session");
  goodWs.close();

  // Admin mint locked without env — no cold first-caller free mint
  delete process.env.POLY_DEMO_ALLOW_ADMIN_MINT;
  const dir2 = mkdtempSync(join(tmpdir(), "poly-auth2-"));
  const ctx2 = createApiContext(dir2, { fixture: "padel" });
  let locked = false;
  try {
    ctx2.sessions.bootstrapDemoSeat("admin");
  } catch {
    locked = true;
  }
  assert(locked, "admin mint locked without env (including first call)");
  rmSync(dir2, { recursive: true, force: true });

  // Hosting cold process: no admin via HTTP; sensitive reads need session
  const dir3 = mkdtempSync(join(tmpdir(), "poly-auth3-"));
  const ctx3 = createApiContext(dir3, { fixture: "padel" });
  const api3 = createHttpServer(ctx3, 0);
  await new Promise<void>((resolve) => {
    api3.server.listen(0, "127.0.0.1", () => resolve());
  });
  const port3 = (api3.server.address() as AddressInfo).port;
  const base3 = `http://127.0.0.1:${port3}`;
  try {
    const coldAdmin = await fetch(`${base3}/workspaces/ws_demo/sessions/demo`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ persona: "admin" }),
    });
    assert(coldAdmin.status === 403, `cold admin mint must 403, got ${coldAdmin.status}`);

    const coldAdminAlias = await fetch(
      `${base3}/workspaces/ws_demo/sessions/demo-admin`,
      { method: "POST" },
    );
    assert(
      coldAdminAlias.status === 403,
      `demo-admin must 403 without unlock, got ${coldAdminAlias.status}`,
    );

    const dnaNoAuth = await fetch(`${base3}/workspaces/ws_demo/dna`);
    assert(dnaNoAuth.status === 401, `dna without session must 401, got ${dnaNoAuth.status}`);

    const partnersNoAuth = await fetch(`${base3}/workspaces/ws_demo/partners`);
    assert(
      partnersNoAuth.status === 401,
      `partners without session must 401, got ${partnersNoAuth.status}`,
    );

    const offersNoAuth = await fetch(`${base3}/workspaces/ws_demo/offers`);
    assert(
      offersNoAuth.status === 401,
      `offers without session must 401, got ${offersNoAuth.status}`,
    );

    const badPersona = await fetch(`${base3}/workspaces/ws_demo/sessions/demo`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ persona: "not-a-seat" }),
    });
    assert(badPersona.status === 400, `invalid persona must 400, got ${badPersona.status}`);
    const badBody = (await badPersona.json()) as {
      error?: { code?: string };
      principal?: unknown;
    };
    assert(
      badBody.error?.code === "INVALID_PERSONA",
      `expected INVALID_PERSONA, got ${badBody.error?.code}`,
    );
    assert(!badBody.principal, "invalid persona must not return a principal");

    const defaultMint = await fetch(`${base3}/workspaces/ws_demo/sessions/demo`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({}),
    });
    assert(defaultMint.status === 200, "omitted persona defaults kund_a");
    const def = (await defaultMint.json()) as {
      persona: string;
      principal: { sessionId: string; memberships: { persona: string; roleIds: string[] }[] };
    };
    assert(def.persona === "kund_a", `default persona kund_a, got ${def.persona}`);
    assert(
      def.principal.memberships[0]?.persona === "Kund_A",
      "default seat must be Kund_A, never Admin",
    );
    assert(
      !def.principal.memberships[0]?.roleIds.includes("role_admin"),
      "default mint must not include role_admin",
    );

    const dnaOk = await fetch(`${base3}/workspaces/ws_demo/dna`, {
      headers: { authorization: `Bearer ${def.principal.sessionId}` },
    });
    assert(dnaOk.status === 200, `dna with kund session must 200, got ${dnaOk.status}`);
  } finally {
    await api3.close();
    rmSync(dir3, { recursive: true, force: true });
  }

  console.log("hosted-auth.smoke OK", { admin: admin.principal.sessionId.slice(0, 12) });
} finally {
  if (prevMint === undefined) delete process.env.POLY_DEMO_ALLOW_ADMIN_MINT;
  else process.env.POLY_DEMO_ALLOW_ADMIN_MINT = prevMint;
  await api.close();
  rmSync(dir, { recursive: true, force: true });
}
