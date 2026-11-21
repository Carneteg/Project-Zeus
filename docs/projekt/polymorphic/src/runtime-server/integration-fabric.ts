/**
 * Integration Fabric (CURSOR_MASTER_BUILD_GUIDE §6) — Zeus-adapted.
 * AES-256-GCM vault + MCP/REST discovery + Drift Guard + simulated dispatch badge.
 * No production secrets in repo; VAULT_MASTER_KEY optional via env.
 * Live fetch stays off unless POLY_FABRIC_ALLOW_FETCH=1 or an injected fetch (smoke/tests).
 * When live: SSRF gate (https/http only, no private/link-local/metadata IPs; optional host allowlist).
 */
import crypto from "node:crypto";
import dns from "node:dns/promises";
import net from "node:net";
import type { Id } from "../schema/dna-schema";
import type { OutboxEntry } from "./outbox";
import { MOCK_BADGE } from "./outbox";

export class FabricSsrfError extends Error {
  readonly code = "FABRIC_SSRF_DENIED";
  constructor(message: string) {
    super(message);
    this.name = "FabricSsrfError";
  }
}

/** True for IPv4/IPv6 addresses that must never be egress targets (SSRF). */
export function isBlockedFabricIp(ip: string): boolean {
  const v = ip.trim().toLowerCase();
  if (v === "::1" || v === "0:0:0:0:0:0:0:1") return true;
  if (v.startsWith("fe80:") || v.startsWith("fc") || v.startsWith("fd")) return true;
  if (v === "::" || v === "0:0:0:0:0:0:0:0") return true;
  // IPv4-mapped IPv6
  const mapped = v.match(/^::ffff:(\d+\.\d+\.\d+\.\d+)$/);
  if (mapped) return isBlockedFabricIp(mapped[1]!);
  if (!net.isIPv4(v)) return false;
  const parts = v.split(".").map((p) => Number(p));
  if (parts.length !== 4 || parts.some((n) => !Number.isInteger(n) || n < 0 || n > 255)) {
    return true;
  }
  const [a, b] = parts as [number, number, number, number];
  if (a === 0 || a === 10 || a === 127) return true;
  if (a === 169 && b === 254) return true; // link-local / cloud metadata
  if (a === 172 && b >= 16 && b <= 31) return true;
  if (a === 192 && b === 168) return true;
  if (a === 100 && b >= 64 && b <= 127) return true; // CGNAT
  if (a >= 224) return true; // multicast / reserved
  return false;
}

/**
 * Validate egress URL before live fabric fetch.
 * Injected-fetch tests skip this (caller controls destinations).
 */
export async function assertSafeFabricEgressUrl(rawUrl: string): Promise<URL> {
  let url: URL;
  try {
    url = new URL(rawUrl);
  } catch {
    throw new FabricSsrfError(`Invalid fabric URL: ${rawUrl}`);
  }
  if (url.protocol !== "https:" && url.protocol !== "http:") {
    throw new FabricSsrfError(`Fabric URL scheme denied: ${url.protocol}`);
  }
  if (url.username || url.password) {
    throw new FabricSsrfError("Fabric URL must not include credentials");
  }
  const host = url.hostname.replace(/^\[|\]$/g, "");
  if (!host) throw new FabricSsrfError("Fabric URL missing host");

  const allowHosts = (process.env.POLY_FABRIC_FETCH_HOSTS ?? "")
    .split(",")
    .map((s) => s.trim().toLowerCase())
    .filter(Boolean);
  if (allowHosts.length > 0 && !allowHosts.includes(host.toLowerCase())) {
    throw new FabricSsrfError(
      `Fabric host not in POLY_FABRIC_FETCH_HOSTS allowlist: ${host}`,
    );
  }

  if (net.isIP(host)) {
    if (isBlockedFabricIp(host)) {
      throw new FabricSsrfError(`Fabric IP blocked (SSRF): ${host}`);
    }
    return url;
  }

  let records: { address: string; family: number }[];
  try {
    records = await dns.lookup(host, { all: true, verbatim: true });
  } catch {
    throw new FabricSsrfError(`Fabric host DNS lookup failed: ${host}`);
  }
  if (!records.length) {
    throw new FabricSsrfError(`Fabric host resolved empty: ${host}`);
  }
  for (const r of records) {
    if (isBlockedFabricIp(r.address)) {
      throw new FabricSsrfError(
        `Fabric host resolves to blocked IP (SSRF): ${host} → ${r.address}`,
      );
    }
  }
  return url;
}

export type IntegrationProtocol = "MCP_HTTP" | "REST_OPENAPI" | "WEBHOOK_IN";

export type FabricFetch = (
  input: string | URL | Request,
  init?: RequestInit,
) => Promise<Response>;

export interface IntegrationFabricOptions {
  /** Override fetch for Drift Guard smokes (no SSRF gate needed). */
  fetchImpl?: FabricFetch;
  /** Force live dispatch even without POLY_FABRIC_ALLOW_FETCH (tests only). */
  allowLiveFetch?: boolean;
}

export interface DiscoveredCapability {
  toolName: string;
  description: string;
  requiredScopes: string[];
  inputSchema: Record<string, { type: string; required?: boolean }>;
}

export interface SecretVaultRecord {
  bridgeId: Id;
  workspaceId: Id;
  protocol: IntegrationProtocol;
  endpointUrl: string;
  authType: "OAUTH2_PKCE" | "BEARER" | "NONE";
  grantedScopes: string[];
  encryptedAccessToken?: string;
  expiresAt?: string;
}

export interface VirtualNodeProjection {
  virtualNodeId: Id;
  sourceBridgeId: Id;
  externalId: string;
  mappedEntityId: Id;
  properties: Record<string, unknown>;
  syncedAt: string;
}

export interface FabricDispatchResult {
  outboxId: string;
  bridgeId: Id;
  protocol: IntegrationProtocol | "SIMULATED";
  badge: string;
  simulated: boolean;
  status: "OK" | "DRIFT_DETECTED" | "AUTH_REQUIRED" | "ERROR";
  driftProposal?: { message: string; failedPayload: Record<string, unknown> };
  responsePayload: Record<string, unknown>;
  dispatchedAt: string;
}

/** 64 hex chars = 32 bytes for AES-256-GCM. Empty/unset → ephemeral demo key. */
export function resolveVaultMasterKey(masterKeyHex?: string): Buffer {
  const hex = masterKeyHex ?? process.env.VAULT_MASTER_KEY;
  if (hex === undefined || hex === "") {
    return crypto.randomBytes(32);
  }
  if (!/^[0-9a-fA-F]{64}$/.test(hex)) {
    throw new Error(
      "VAULT_MASTER_KEY_INVALID: expected 64 hex chars (32 bytes), or unset for ephemeral demo key",
    );
  }
  return Buffer.from(hex, "hex");
}

export class IntegrationAuthVault {
  private readonly store = new Map<string, SecretVaultRecord>();
  private readonly encryptionKey: Buffer;

  constructor(masterKeyHex?: string) {
    this.encryptionKey = resolveVaultMasterKey(masterKeyHex);
  }

  saveConnection(
    record: Omit<SecretVaultRecord, "encryptedAccessToken">,
    rawToken?: string,
  ): void {
    const encryptedAccessToken = rawToken ? this.encrypt(rawToken) : undefined;
    this.store.set(`${record.workspaceId}:${record.bridgeId}`, {
      ...record,
      encryptedAccessToken,
    });
  }

  getConnectionWithToken(
    workspaceId: Id,
    bridgeId: Id,
    requiredScopes: string[] = [],
  ): { record: SecretVaultRecord; accessToken?: string } | null {
    const record = this.store.get(`${workspaceId}:${bridgeId}`);
    if (!record) return null;
    const missing = requiredScopes.filter((s) => !record.grantedScopes.includes(s));
    if (missing.length > 0) {
      throw new Error(
        `AUTH_SCOPE_MISSING: Bridge '${bridgeId}' lacks scopes: ${missing.join(", ")}`,
      );
    }
    return {
      record,
      accessToken: record.encryptedAccessToken
        ? this.decrypt(record.encryptedAccessToken)
        : undefined,
    };
  }

  private encrypt(plain: string): string {
    const iv = crypto.randomBytes(12);
    const cipher = crypto.createCipheriv("aes-256-gcm", this.encryptionKey, iv);
    const enc = Buffer.concat([cipher.update(plain, "utf8"), cipher.final()]);
    const tag = cipher.getAuthTag();
    return `${iv.toString("hex")}:${tag.toString("hex")}:${enc.toString("hex")}`;
  }

  private decrypt(packed: string): string {
    const parts = packed.split(":");
    if (parts.length !== 3) {
      throw new Error("Malformed encrypted token format.");
    }
    const [ivHex, tagHex, dataHex] = parts;
    const decipher = crypto.createDecipheriv(
      "aes-256-gcm",
      this.encryptionKey,
      Buffer.from(ivHex!, "hex"),
    );
    decipher.setAuthTag(Buffer.from(tagHex!, "hex"));
    return Buffer.concat([
      decipher.update(Buffer.from(dataHex!, "hex")),
      decipher.final(),
    ]).toString("utf8");
  }
}

export class IntegrationFabric {
  private readonly fetchImpl: FabricFetch;
  private readonly allowLiveFetch: boolean;
  /** Injected fetch (smokes) skips SSRF gate — production path always gates. */
  private readonly skipSsrfGate: boolean;

  constructor(
    private readonly vault: IntegrationAuthVault,
    options: IntegrationFabricOptions = {},
  ) {
    this.skipSsrfGate = options.fetchImpl !== undefined;
    this.fetchImpl = options.fetchImpl ?? fetch;
    this.allowLiveFetch =
      options.allowLiveFetch === true ||
      options.fetchImpl !== undefined ||
      process.env.POLY_FABRIC_ALLOW_FETCH === "1";
  }

  private liveDispatchEnabled(): boolean {
    return this.allowLiveFetch;
  }

  private async safeFetch(
    rawUrl: string,
    init?: RequestInit,
  ): Promise<Response> {
    const url = this.skipSsrfGate
      ? new URL(rawUrl)
      : await assertSafeFabricEgressUrl(rawUrl);
    return this.fetchImpl(url.toString(), {
      ...init,
      redirect: "error",
    });
  }

  async discoverMcpCapabilities(
    endpointUrl: string,
    bearerToken?: string,
  ): Promise<DiscoveredCapability[]> {
    // Local/demo: refuse arbitrary SSRF to unknown hosts unless POLY_FABRIC_ALLOW_FETCH=1
    if (process.env.POLY_FABRIC_ALLOW_FETCH !== "1" && !this.allowLiveFetch) {
      return [
        {
          toolName: "demo_echo",
          description: "Simulated MCP tool (set POLY_FABRIC_ALLOW_FETCH=1 for live discovery)",
          requiredScopes: ["mcp:tool:demo_echo"],
          inputSchema: { message: { type: "string", required: true } },
        },
      ];
    }
    const res = await this.safeFetch(endpointUrl, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        ...(bearerToken ? { authorization: `Bearer ${bearerToken}` } : {}),
      },
      body: JSON.stringify({
        jsonrpc: "2.0",
        id: `disc_${Date.now()}`,
        method: "tools/list",
        params: {},
      }),
    });
    if (!res.ok) {
      throw new Error(`MCP discovery failed (${res.status}) for ${endpointUrl}`);
    }
    const body = (await res.json()) as {
      result?: {
        tools?: Array<{
          name: string;
          description?: string;
          inputSchema?: {
            properties?: Record<string, { type: string }>;
            required?: string[];
          };
        }>;
      };
    };
    return (body.result?.tools ?? [])
      .filter(
        (t): t is NonNullable<typeof t> =>
          !!t && typeof t === "object" && typeof t.name === "string",
      )
      .map((t) => {
        const reqSet = new Set(t.inputSchema?.required ?? []);
        const mappedSchema: Record<string, { type: string; required?: boolean }> = {};
        for (const [k, v] of Object.entries(t.inputSchema?.properties ?? {})) {
          if (v && typeof v === "object" && typeof v.type === "string") {
            mappedSchema[k] = { type: v.type, required: reqSet.has(k) };
          }
        }
        return {
          toolName: t.name,
          description: t.description ?? "",
          requiredScopes: [`mcp:tool:${t.name}`],
          inputSchema: mappedSchema,
        };
      });
  }

  async dispatchOutbox(
    workspaceId: Id,
    entries: OutboxEntry[],
  ): Promise<FabricDispatchResult[]> {
    const results: FabricDispatchResult[] = [];
    for (const entry of entries) {
      const bridgeId = entry.bridgeId ?? "default_mcp_mock";
      const conn = entry.simulatedInDemo
        ? null
        : this.vault.getConnectionWithToken(workspaceId, bridgeId);
      if (!conn) {
        results.push({
          outboxId: entry.id,
          bridgeId,
          protocol: "SIMULATED",
          badge: MOCK_BADGE,
          simulated: true,
          status: "OK",
          responsePayload: { mocked: true, echoedPayload: entry.payload },
          dispatchedAt: new Date().toISOString(),
        });
        continue;
      }
      if (!this.liveDispatchEnabled()) {
        // Connected but live egress off (default): queue marker, no network.
        results.push({
          outboxId: entry.id,
          bridgeId,
          protocol: conn.record.protocol,
          badge: `${conn.record.protocol}: ${bridgeId}`,
          simulated: false,
          status: "OK",
          responsePayload: {
            queued: true,
            note: "live dispatch gated (set POLY_FABRIC_ALLOW_FETCH=1)",
          },
          dispatchedAt: new Date().toISOString(),
        });
        continue;
      }
      results.push(await this.dispatchLive(conn, entry, bridgeId));
    }
    return results;
  }

  /**
   * Drift Guard (guide §6): 400/422 → DRIFT_DETECTED + delta proposal;
   * 401/403 → AUTH_REQUIRED; other failures → ERROR; 2xx → OK.
   */
  private async dispatchLive(
    conn: { record: SecretVaultRecord; accessToken?: string },
    entry: OutboxEntry,
    bridgeId: Id,
  ): Promise<FabricDispatchResult> {
    const dispatchedAt = new Date().toISOString();
    try {
      const isMcp = conn.record.protocol === "MCP_HTTP";
      const bodyPayload = isMcp
        ? {
            jsonrpc: "2.0",
            id: entry.id,
            method: "tools/call",
            params: {
              name: entry.payload._toolName ?? entry.atom,
              arguments: entry.payload,
            },
          }
        : entry.payload;

      const res = await this.safeFetch(conn.record.endpointUrl, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          ...(conn.accessToken
            ? { authorization: `Bearer ${conn.accessToken}` }
            : {}),
        },
        body: JSON.stringify(bodyPayload),
      });

      if (res.status === 422 || res.status === 400) {
        const errText = await res.text();
        return {
          outboxId: entry.id,
          bridgeId,
          protocol: conn.record.protocol,
          badge: `Drift Detected: ${bridgeId}`,
          simulated: false,
          status: "DRIFT_DETECTED",
          driftProposal: {
            message: `Externt schema avvek (${res.status}). Skapa en Delta-Patch för att uppdatera fältmappningen: ${errText}`,
            failedPayload: entry.payload,
          },
          responsePayload: { error: errText },
          dispatchedAt,
        };
      }

      if (res.status === 401 || res.status === 403) {
        return {
          outboxId: entry.id,
          bridgeId,
          protocol: conn.record.protocol,
          badge: `Auth Required: ${bridgeId}`,
          simulated: false,
          status: "AUTH_REQUIRED",
          responsePayload: { status: res.status },
          dispatchedAt,
        };
      }

      const json = (await res.json().catch(() => ({}))) as Record<
        string,
        unknown
      >;
      return {
        outboxId: entry.id,
        bridgeId,
        protocol: conn.record.protocol,
        badge: `${conn.record.protocol}: ${bridgeId}`,
        simulated: false,
        status: res.ok ? "OK" : "ERROR",
        responsePayload: json,
        dispatchedAt,
      };
    } catch (err) {
      return {
        outboxId: entry.id,
        bridgeId,
        protocol: conn.record.protocol,
        badge: `Error: ${bridgeId}`,
        simulated: false,
        status: "ERROR",
        responsePayload: { message: String(err) },
        dispatchedAt,
      };
    }
  }

  projectExternalToVirtualNode(params: {
    sourceBridgeId: Id;
    externalId: string;
    mappedEntityId: Id;
    rawPayload: Record<string, unknown>;
    fieldMap: Record<string, string>;
  }): VirtualNodeProjection {
    const properties: Record<string, unknown> = {};
    for (const [internalPropId, externalKey] of Object.entries(params.fieldMap)) {
      properties[internalPropId] = params.rawPayload[externalKey] ?? null;
    }
    return {
      virtualNodeId: `vnode_${params.sourceBridgeId}_${params.externalId}`,
      sourceBridgeId: params.sourceBridgeId,
      externalId: params.externalId,
      mappedEntityId: params.mappedEntityId,
      properties,
      syncedAt: new Date().toISOString(),
    };
  }
}
