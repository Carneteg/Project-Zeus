/**
 * Integration Fabric (CURSOR_MASTER_BUILD_GUIDE §6) — Zeus-adapted.
 * AES-256-GCM vault + MCP/REST discovery + Drift Guard + simulated dispatch badge.
 * No production secrets in repo; VAULT_MASTER_KEY optional via env.
 * Live fetch stays off unless POLY_FABRIC_ALLOW_FETCH=1 or an injected fetch (smoke/tests).
 * When live: SSRF gate (https/http only, no private/link-local/metadata IPs; optional host allowlist).
 */
import crypto from "node:crypto";
import dns from "node:dns/promises";
import http from "node:http";
import https from "node:https";
import net from "node:net";
import type { Id } from "../schema/dna-schema";
import type { OutboxEntry, TimeoutPolicy } from "./outbox";
import { MOCK_BADGE, timeoutPolicy } from "./outbox";

/** Gate result: logical URL (Host/SNI) + resolved IP used for the TCP connect. */
export type FabricEgressTarget = {
  url: URL;
  connectIp: string;
};

export class FabricSsrfError extends Error {
  readonly code = "FABRIC_SSRF_DENIED";
  constructor(message: string) {
    super(message);
    this.name = "FabricSsrfError";
  }
}

/** Expand IPv6 (incl. ::) to eight lowercase hex hextets for stable SSRF checks. */
function expandIpv6(ip: string): string | null {
  const raw = ip.trim().toLowerCase();
  if (!net.isIPv6(raw)) return null;
  // Strip zone id (fe80::1%eth0)
  const v = raw.split("%")[0]!;
  // Dotted IPv4 tail (::ffff:127.0.0.1) → two hextets
  const dotted = v.match(/^(.*:)(\d+\.\d+\.\d+\.\d+)$/);
  let core = v;
  if (dotted) {
    const octets = dotted[2]!.split(".").map((p) => Number(p));
    if (
      octets.length !== 4 ||
      octets.some((n) => !Number.isInteger(n) || n < 0 || n > 255)
    ) {
      return null;
    }
    const [a, b, c, d] = octets as [number, number, number, number];
    core = `${dotted[1]}${((a << 8) | b).toString(16)}:${((c << 8) | d).toString(16)}`;
  }
  if ((core.match(/::/g) ?? []).length > 1) return null;
  const [left, right = ""] = core.split("::");
  const leftParts = left ? left.split(":") : [];
  const rightParts = right ? right.split(":") : [];
  if (leftParts.length + rightParts.length > 8) return null;
  const fill = 8 - leftParts.length - rightParts.length;
  const parts = [
    ...leftParts,
    ...Array.from({ length: Math.max(fill, 0) }, () => "0"),
    ...rightParts,
  ];
  if (parts.length !== 8) return null;
  return parts.map((h) => h.padStart(4, "0")).join(":");
}

/** True for IPv4/IPv6 addresses that must never be egress targets (SSRF). */
export function isBlockedFabricIp(ip: string): boolean {
  const v = ip.trim().toLowerCase().split("%")[0]!;

  if (net.isIPv4(v)) {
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

  const expanded = expandIpv6(v);
  if (!expanded) {
    // Unknown / unparseable — fail closed when it looked like an IP family.
    return net.isIP(v) !== 0;
  }

  // Unspecified + loopback
  if (expanded === "0000:0000:0000:0000:0000:0000:0000:0000") return true;
  if (expanded === "0000:0000:0000:0000:0000:0000:0000:0001") return true;

  // IPv4-mapped / IPv4-compatible → reuse IPv4 rules
  if (
    expanded.startsWith("0000:0000:0000:0000:0000:ffff:") ||
    expanded.startsWith("0000:0000:0000:0000:0000:0000:")
  ) {
    const hextets = expanded.split(":");
    const hi = Number.parseInt(hextets[6]!, 16);
    const lo = Number.parseInt(hextets[7]!, 16);
    const mapped = `${(hi >> 8) & 0xff}.${hi & 0xff}.${(lo >> 8) & 0xff}.${lo & 0xff}`;
    // Only treat as IPv4-mapped when prefix is ::ffff: or historically ::a.b.c.d
    if (expanded.startsWith("0000:0000:0000:0000:0000:ffff:")) {
      return isBlockedFabricIp(mapped);
    }
    // IPv4-compatible ::a.b.c.d (deprecated) — block private/mapped the same way
    if (expanded.startsWith("0000:0000:0000:0000:0000:0000:") && mapped !== "0.0.0.1") {
      return isBlockedFabricIp(mapped);
    }
  }

  const prefix = Number.parseInt(expanded.slice(0, 4), 16);
  // ULA fc00::/7, link-local fe80::/10, site-local fec0::/10, multicast ff00::/8
  if ((prefix & 0xfe00) === 0xfc00) return true; // fc00::/7
  if ((prefix & 0xffc0) === 0xfe80) return true; // fe80::/10
  if ((prefix & 0xffc0) === 0xfec0) return true; // fec0::/10
  if ((prefix & 0xff00) === 0xff00) return true; // ff00::/8
  return false;
}

/**
 * Validate egress URL before live fabric fetch.
 * Returns the logical URL plus the IP that must be used for TCP connect (DNS pin).
 * Injected-fetch tests skip this (caller controls destinations).
 */
export async function assertSafeFabricEgressUrl(
  rawUrl: string,
): Promise<FabricEgressTarget> {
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
    // Normalize literals (expanded/compressed IPv6 variants) before the blocklist.
    let normalized = host;
    try {
      const record = await dns.lookup(host, { verbatim: true });
      normalized = record.address;
    } catch {
      // Fall through with the raw literal; isBlockedFabricIp expands IPv6 itself.
    }
    if (isBlockedFabricIp(normalized) || isBlockedFabricIp(host)) {
      throw new FabricSsrfError(`Fabric IP blocked (SSRF): ${host}`);
    }
    return { url, connectIp: normalized };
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
  // Prefer IPv4 for the pin when both exist (simpler path logging / smoke).
  const preferred = records.find((r) => r.family === 4) ?? records[0]!;
  return { url, connectIp: preferred.address };
}

/** Build headers for a DNS-pinned request (Host stays the logical hostname). */
export function pinnedEgressHeaders(
  target: FabricEgressTarget,
  init?: RequestInit,
): Record<string, string> {
  const headers: Record<string, string> = {};
  if (init?.headers) {
    new Headers(init.headers as HeadersInit).forEach((value, key) => {
      headers[key] = value;
    });
  }
  if (!Object.keys(headers).some((k) => k.toLowerCase() === "host")) {
    // url.host includes non-default ports; hostname alone would drop :8080.
    headers.host = target.url.host;
  }
  return headers;
}

/** Fetch Response ctor accepts 200–599 only; map missing/out-of-range → 500. */
export function clampFabricResponseStatus(statusCode: number | undefined): number {
  const code = statusCode ?? 500;
  if (code < 200 || code > 599) return 500;
  return code;
}

/**
 * Build a Fetch Response from a Node HTTP response without throwing on
 * null-body statuses (204/205/304) or invalid status codes.
 */
export function fabricNodeResponseToFetch(
  statusCode: number | undefined,
  headers: Headers,
  body: Buffer,
): Response {
  const status = clampFabricResponseStatus(statusCode);
  // WHATWG: 204/205/304 must not carry a body — even an empty Buffer throws.
  const nullBody = status === 204 || status === 205 || status === 304;
  return new Response(nullBody ? null : new Uint8Array(body), {
    status,
    headers,
  });
}

/** Strip URL brackets so IPv6 literals pass net.isIP (URL.hostname keeps []). */
export function fabricLogicalHostForSni(hostname: string): string | undefined {
  const host = hostname.replace(/^\[|\]$/g, "");
  if (!host || net.isIP(host)) return undefined;
  return host;
}

/**
 * Connect to `connectIp` while keeping Host/SNI as the logical hostname.
 * Avoids DNS rebinding between resolve-check and TCP connect.
 */
export async function pinnedFabricFetch(
  target: FabricEgressTarget,
  init?: RequestInit,
): Promise<Response> {
  const isHttps = target.url.protocol === "https:";
  const transport = isHttps ? https : http;
  const headers = pinnedEgressHeaders(target, init);
  const method = (init?.method ?? "GET").toUpperCase();
  let bodyBuf: Buffer | undefined;
  if (init?.body != null) {
    if (typeof init.body === "string") bodyBuf = Buffer.from(init.body);
    else if (Buffer.isBuffer(init.body)) bodyBuf = init.body;
    else bodyBuf = Buffer.from(await new Response(init.body).arrayBuffer());
  }

  return new Promise<Response>((resolve, reject) => {
    // RFC 6066: SNI must be a DNS hostname, never a literal IP (incl. bracketed IPv6).
    const sniHost = isHttps
      ? fabricLogicalHostForSni(target.url.hostname)
      : undefined;
    const req = transport.request(
      {
        host: target.connectIp,
        servername: sniHost,
        port: target.url.port
          ? Number(target.url.port)
          : isHttps
            ? 443
            : 80,
        path: `${target.url.pathname}${target.url.search}`,
        method,
        headers,
        timeout: 30_000,
      },
      (res) => {
        res.on("error", reject);
        const chunks: Buffer[] = [];
        res.on("data", (chunk: Buffer) => chunks.push(chunk));
        res.on("end", () => {
          try {
            const out = new Headers();
            for (const [key, value] of Object.entries(res.headers)) {
              if (value == null) continue;
              if (Array.isArray(value)) {
                for (const item of value) out.append(key, item);
              } else {
                out.set(key, value);
              }
            }
            resolve(
              fabricNodeResponseToFetch(
                res.statusCode,
                out,
                Buffer.concat(chunks),
              ),
            );
          } catch (err) {
            reject(err);
          }
        });
      },
    );
    req.on("error", reject);
    req.on("timeout", () => {
      req.destroy();
      reject(new Error("fabric fetch timeout"));
    });
    if (bodyBuf) req.write(bodyBuf);
    req.end();
  });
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
  /** AT-19: set on ERROR — RETRY if idempotent, else MANUAL_RECONCILE. */
  timeoutPolicy?: TimeoutPolicy;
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
    if (this.skipSsrfGate) {
      return this.fetchImpl(rawUrl, {
        ...init,
        redirect: "error",
      });
    }
    const target = await assertSafeFabricEgressUrl(rawUrl);
    // Default live path: pin TCP to resolved IP (Host/SNI keep logical name).
    // Custom fetchImpl (non-skip) is unused here — skipSsrfGate covers injected tests.
    return pinnedFabricFetch(target, init);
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

      const raw = await res.json().catch(() => ({}));
      // Keep responsePayload a plain object (arrays/scalars/null → wrap).
      const responseObj: Record<string, unknown> =
        typeof raw === "object" && raw !== null && !Array.isArray(raw)
          ? (raw as Record<string, unknown>)
          : { data: raw };
      if (res.ok) {
        return {
          outboxId: entry.id,
          bridgeId,
          protocol: conn.record.protocol,
          badge: `${conn.record.protocol}: ${bridgeId}`,
          simulated: false,
          status: "OK",
          responsePayload: responseObj,
          dispatchedAt,
        };
      }
      // AT-19: non-2xx (not drift/auth) → ERROR + timeout policy
      return {
        outboxId: entry.id,
        bridgeId,
        protocol: conn.record.protocol,
        badge: `${conn.record.protocol}: ${bridgeId}`,
        simulated: false,
        status: "ERROR",
        timeoutPolicy: timeoutPolicy(entry.idempotent),
        responsePayload: { ...responseObj, httpStatus: res.status },
        dispatchedAt,
      };
    } catch (err) {
      // AT-19: transport/timeout failure → ERROR + timeout policy
      return {
        outboxId: entry.id,
        bridgeId,
        protocol: conn.record.protocol,
        badge: `Error: ${bridgeId}`,
        simulated: false,
        status: "ERROR",
        timeoutPolicy: timeoutPolicy(entry.idempotent),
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
