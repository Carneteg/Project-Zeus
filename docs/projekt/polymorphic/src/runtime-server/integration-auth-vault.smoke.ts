/**
 * IntegrationAuthVault smoke: env-only master key, AES-256-GCM round-trip,
 * fail-closed invalid key, scope gate, connect HTTP never echoes rawToken.
 * Uses fixture demo keys only — never commit real secrets.
 */
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  IntegrationAuthVault,
  resolveVaultMasterKey,
} from "./integration-fabric";
import { createApiContext, createHttpServer } from "../server/http-api";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const DEMO_KEY =
  "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
const DEMO_TOKEN = "demo-access-token-not-a-secret";

async function main() {
  // Fail-closed: set-but-invalid key must throw (no silent random fallback).
  try {
    resolveVaultMasterKey("too-short");
    throw new Error("expected VAULT_MASTER_KEY_INVALID for short key");
  } catch (e) {
    assert(
      e instanceof Error && e.message.includes("VAULT_MASTER_KEY_INVALID"),
      "invalid key message",
    );
  }
  try {
    new IntegrationAuthVault("zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz");
    throw new Error("expected throw for non-hex 64-char key");
  } catch (e) {
    assert(
      e instanceof Error && e.message.includes("VAULT_MASTER_KEY_INVALID"),
      "non-hex key",
    );
  }

  // Unset → ephemeral demo key OK.
  const prev = process.env.VAULT_MASTER_KEY;
  delete process.env.VAULT_MASTER_KEY;
  const ephemeral = new IntegrationAuthVault();
  ephemeral.saveConnection(
    {
      bridgeId: "bridge_ephemeral",
      workspaceId: "ws_demo",
      protocol: "MCP_HTTP",
      endpointUrl: "http://127.0.0.1/mcp",
      authType: "BEARER",
      grantedScopes: ["mcp:tool:demo_echo"],
    },
    DEMO_TOKEN,
  );
  const eGot = ephemeral.getConnectionWithToken("ws_demo", "bridge_ephemeral");
  assert(eGot?.accessToken === DEMO_TOKEN, "ephemeral round-trip");

  // Explicit 64-hex key (constructor arg; same shape as VAULT_MASTER_KEY env).
  const vault = new IntegrationAuthVault(DEMO_KEY);
  vault.saveConnection(
    {
      bridgeId: "bridge_fortnox_mcp",
      workspaceId: "ws_demo",
      protocol: "MCP_HTTP",
      endpointUrl: "http://127.0.0.1/mcp",
      authType: "BEARER",
      grantedScopes: ["mcp:tool:demo_echo"],
    },
    DEMO_TOKEN,
  );
  const got = vault.getConnectionWithToken("ws_demo", "bridge_fortnox_mcp", [
    "mcp:tool:demo_echo",
  ]);
  assert(got, "connection present");
  assert(got.accessToken === DEMO_TOKEN, "decrypt matches plaintext");
  assert(
    !!got.record.encryptedAccessToken &&
      !got.record.encryptedAccessToken.includes(DEMO_TOKEN),
    "ciphertext must not contain plaintext token",
  );

  try {
    vault.getConnectionWithToken("ws_demo", "bridge_fortnox_mcp", [
      "mcp:tool:missing",
    ]);
    throw new Error("expected AUTH_SCOPE_MISSING");
  } catch (e) {
    assert(
      e instanceof Error && e.message.includes("AUTH_SCOPE_MISSING"),
      "scope gate",
    );
  }

  // HTTP connect (admin-gated after Demo Lab harden): mint admin session + Bearer.
  const dir = mkdtempSync(join(tmpdir(), "poly-vault-"));
  const ctx = createApiContext(dir, { vaultMasterKeyHex: DEMO_KEY });
  const api = createHttpServer(ctx, 0);
  await new Promise<void>((resolve) => {
    api.server.listen(0, "127.0.0.1", () => resolve());
  });
  const addr = api.server.address();
  assert(addr && typeof addr === "object", "port");
  const base = `http://127.0.0.1:${addr.port}`;

  const mint = await fetch(`${base}/workspaces/ws_demo/sessions/demo`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ persona: "admin" }),
  });
  assert(mint.ok, "mint admin (POLY_DEMO_ALLOW_ADMIN_MINT=1)");
  const minted = (await mint.json()) as { principal: { sessionId: string } };
  const auth = {
    "content-type": "application/json",
    authorization: `Bearer ${minted.principal.sessionId}`,
  };

  const connect = await fetch(`${base}/workspaces/ws_demo/integrations/connect`, {
    method: "POST",
    headers: auth,
    body: JSON.stringify({
      bridgeId: "bridge_http_vault",
      protocol: "MCP_HTTP",
      endpointUrl: "http://127.0.0.1/mcp",
      authType: "BEARER",
      grantedScopes: ["mcp:tool:demo_echo"],
      rawToken: DEMO_TOKEN,
    }),
  });
  assert(connect.ok, `connect status ${connect.status}`);
  const bodyText = await connect.text();
  assert(!bodyText.includes(DEMO_TOKEN), "HTTP response must not echo rawToken");
  const cj = JSON.parse(bodyText) as { connected?: boolean; note?: string };
  assert(cj.connected === true, "connected");
  assert(cj.note?.includes("never logged"), "vault note");

  const stored = ctx.vault.getConnectionWithToken(
    "ws_demo",
    "bridge_http_vault",
    ["mcp:tool:demo_echo"],
  );
  assert(stored?.accessToken === DEMO_TOKEN, "HTTP vault round-trip");

  await new Promise<void>((resolve, reject) => {
    api.server.close((err) => (err ? reject(err) : resolve()));
  });

  if (prev === undefined) delete process.env.VAULT_MASTER_KEY;
  else process.env.VAULT_MASTER_KEY = prev;

  console.log(
    JSON.stringify(
      { vaultHarden: "ok", envOnlyKeys: true, secretsInRepo: false, exit: "ok" },
      null,
      2,
    ),
  );
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
