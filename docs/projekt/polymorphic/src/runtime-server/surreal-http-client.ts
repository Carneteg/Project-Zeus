/**
 * Minimal SurrealDB HTTP client for non-prod graph persistence.
 * Uses POST /sql only — no official SDK, no secrets in repo.
 * Fail-closed: callers must treat network/auth errors as hard failures.
 */

export type SurrealHttpConfig = {
  url: string;
  namespace: string;
  database: string;
  user?: string;
  pass?: string;
  /** Optional pre-minted token (never commit). */
  token?: string;
  timeoutMs?: number;
};

export class SurrealHttpError extends Error {
  constructor(
    public readonly code:
      | "UNSET"
      | "UNREACHABLE"
      | "HTTP_ERROR"
      | "QUERY_ERROR"
      | "BAD_RESPONSE",
    message: string,
  ) {
    super(message);
    this.name = "SurrealHttpError";
  }
}

export function surrealConfigFromEnv(
  env: NodeJS.ProcessEnv = process.env,
): SurrealHttpConfig {
  const url = (env.POLY_SURREAL_URL ?? "").trim();
  if (!url) {
    throw new SurrealHttpError(
      "UNSET",
      "POLY_SURREAL_URL unset — Surreal graph store fails closed (use memory|file)",
    );
  }
  return {
    url: url.replace(/\/$/, ""),
    namespace: (env.POLY_SURREAL_NS ?? "polymorphic").trim() || "polymorphic",
    database: (env.POLY_SURREAL_DB ?? "graph").trim() || "graph",
    user: env.POLY_SURREAL_USER?.trim() || undefined,
    pass: env.POLY_SURREAL_PASS?.trim() || undefined,
    token: env.POLY_SURREAL_TOKEN?.trim() || undefined,
    timeoutMs: Number(env.POLY_SURREAL_TIMEOUT_MS ?? 3000) || 3000,
  };
}

type SurrealSqlRow = {
  status?: string;
  result?: unknown;
  time?: string;
  detail?: string;
};

export class SurrealHttpClient {
  constructor(private readonly cfg: SurrealHttpConfig) {}

  get endpoint(): string {
    return this.cfg.url;
  }

  get namespace(): string {
    return this.cfg.namespace;
  }

  get database(): string {
    return this.cfg.database;
  }

  private authHeader(): string | undefined {
    if (this.cfg.token) return `Bearer ${this.cfg.token}`;
    if (this.cfg.user != null) {
      const user = this.cfg.user;
      const pass = this.cfg.pass ?? "";
      return `Basic ${Buffer.from(`${user}:${pass}`, "utf8").toString("base64")}`;
    }
    return undefined;
  }

  async sql<T = unknown>(
    query: string,
    variables?: Record<string, unknown>,
  ): Promise<T> {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), this.cfg.timeoutMs ?? 3000);
    let res: Response;
    try {
      const headers: Record<string, string> = {
        Accept: "application/json",
        "surreal-ns": this.cfg.namespace,
        "surreal-db": this.cfg.database,
        // Legacy Surreal 1.x header aliases still accepted by many local builds
        NS: this.cfg.namespace,
        DB: this.cfg.database,
      };
      const auth = this.authHeader();
      if (auth) headers.Authorization = auth;

      let body: string;
      if (variables && Object.keys(variables).length > 0) {
        headers["Content-Type"] = "application/json";
        // Surreal accepts either `query`+`variables` or `sql`+`variables`
        body = JSON.stringify({ query, sql: query, variables });
      } else {
        headers["Content-Type"] = "text/plain";
        body = query;
      }

      res = await fetch(`${this.cfg.url}/sql`, {
        method: "POST",
        headers,
        body,
        signal: controller.signal,
      });
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      throw new SurrealHttpError(
        "UNREACHABLE",
        `Surreal unreachable at ${this.cfg.url}: ${msg}`,
      );
    } finally {
      clearTimeout(timer);
    }

    if (!res.ok) {
      const text = await res.text().catch(() => "");
      throw new SurrealHttpError(
        "HTTP_ERROR",
        `Surreal HTTP ${res.status} at ${this.cfg.url}/sql: ${text.slice(0, 240)}`,
      );
    }

    let rows: SurrealSqlRow[];
    try {
      rows = (await res.json()) as SurrealSqlRow[];
    } catch (e) {
      throw new SurrealHttpError(
        "BAD_RESPONSE",
        `Surreal returned non-JSON: ${e instanceof Error ? e.message : String(e)}`,
      );
    }
    if (!Array.isArray(rows) || rows.length === 0) {
      throw new SurrealHttpError("BAD_RESPONSE", "Surreal SQL returned empty array");
    }
    const last = rows[rows.length - 1]!;
    if (last.status && last.status !== "OK") {
      throw new SurrealHttpError(
        "QUERY_ERROR",
        `Surreal status=${last.status}: ${last.detail ?? JSON.stringify(last).slice(0, 240)}`,
      );
    }
    return last.result as T;
  }

  /** Cheap liveness: INFO FOR DB must round-trip. */
  async ping(): Promise<void> {
    await this.sql("INFO FOR DB;");
  }
}
