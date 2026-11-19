/**
 * P1 — Schema Registry for Polymorphic DNAWorkspace v2.0.0.
 * Structural gate before SemanticCompiler (ID/typ/referens/cykel).
 */
import {
  DNAWorkspace,
  EngineErrorCode,
} from "./dna-schema";
import {
  CompilationResult,
  SemanticCompiler,
  ValidationIssue,
} from "./semantic-compiler";
import {
  DNA_DOMAIN_ENUM,
  DNA_PROPERTY_TYPE_ENUM,
  DNA_THEME_ENUM,
  DNA_WORKSPACE_JSON_SCHEMA,
} from "./dna-workspace.schema";

export { DNA_WORKSPACE_JSON_SCHEMA };

const EXPECTED_SCHEMA_ID =
  "https://zeus.local/polymorphic/dna-workspace/2.0.0";

if (DNA_WORKSPACE_JSON_SCHEMA.$id !== EXPECTED_SCHEMA_ID) {
  throw new Error(
    `Internal schema registry $id mismatch: ${DNA_WORKSPACE_JSON_SCHEMA.$id}`,
  );
}

const REQUIRED_TOP_KEYS = [
  "schemaVersion",
  "metadata",
  "roles",
  "entities",
  "edges",
  "policies",
  "stateMachines",
  "pulses",
  "lenses",
  "bridges",
  "seedData",
] as const;

const DOMAIN_SET = new Set<string>(DNA_DOMAIN_ENUM);
const THEME_SET = new Set<string>(DNA_THEME_ENUM);
const PROPERTY_TYPE_SET = new Set<string>(DNA_PROPERTY_TYPE_ENUM);

function issue(
  code: EngineErrorCode,
  message: string,
  path: string,
): ValidationIssue {
  return { code, message, path };
}

function isPlainObject(v: unknown): v is Record<string, unknown> {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}

function requireString(
  obj: Record<string, unknown>,
  key: string,
  path: string,
  issues: ValidationIssue[],
): void {
  if (!(key in obj) || typeof obj[key] !== "string" || obj[key] === "") {
    issues.push(
      issue("DNA_SCHEMA_INVALID", `${key} must be a non-empty string`, path),
    );
  }
}

function requireArray(
  obj: Record<string, unknown>,
  key: string,
  path: string,
  issues: ValidationIssue[],
): void {
  if (!(key in obj) || !Array.isArray(obj[key])) {
    issues.push(issue("DNA_SCHEMA_INVALID", `${key} must be an array`, path));
  }
}

function requireObject(
  obj: Record<string, unknown>,
  key: string,
  path: string,
  issues: ValidationIssue[],
): void {
  if (!(key in obj) || !isPlainObject(obj[key])) {
    issues.push(issue("DNA_SCHEMA_INVALID", `${key} must be an object`, path));
  }
}

function requireBoolean(
  obj: Record<string, unknown>,
  key: string,
  path: string,
  issues: ValidationIssue[],
): void {
  if (!(key in obj) || typeof obj[key] !== "boolean") {
    issues.push(issue("DNA_SCHEMA_INVALID", `${key} must be a boolean`, path));
  }
}

function validateArrayItems(
  arr: unknown[],
  basePath: string,
  issues: ValidationIssue[],
  check: (item: Record<string, unknown>, path: string) => void,
): void {
  arr.forEach((item, idx) => {
    const path = `${basePath}/${idx}`;
    if (!isPlainObject(item)) {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          `${basePath}[${idx}] must be an object`,
          path,
        ),
      );
      return;
    }
    check(item, path);
  });
}

function validateEntityProperties(
  props: unknown,
  path: string,
  issues: ValidationIssue[],
): void {
  if (!isPlainObject(props)) {
    issues.push(
      issue("DNA_SCHEMA_INVALID", "properties must be an object", path),
    );
    return;
  }
  for (const [name, prop] of Object.entries(props)) {
    const pPath = `${path}/${name}`;
    if (!isPlainObject(prop)) {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          `property '${name}' must be an object`,
          pPath,
        ),
      );
      continue;
    }
    requireString(prop, "id", `${pPath}/id`, issues);
    if (!("type" in prop) || typeof prop["type"] !== "string") {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          `property '${name}' type must be a string`,
          `${pPath}/type`,
        ),
      );
    } else if (!PROPERTY_TYPE_SET.has(prop["type"] as string)) {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          `Unsupported property type: ${String(prop["type"])}`,
          `${pPath}/type`,
        ),
      );
    }
  }
}

/**
 * Lightweight structural validation (no AJV dependency in Zeus CI).
 * Checks schemaVersion, required top-level keys, nested shapes and enums
 * listed in DNA_WORKSPACE_JSON_SCHEMA before SemanticCompiler runs.
 */
export function validateStructure(raw: unknown): ValidationIssue[] {
  const issues: ValidationIssue[] = [];
  if (raw === null || typeof raw !== "object" || Array.isArray(raw)) {
    issues.push(
      issue(
        "DNA_SCHEMA_INVALID",
        "DNAWorkspace must be a JSON object",
        "/",
      ),
    );
    return issues;
  }
  const obj = raw as Record<string, unknown>;

  for (const key of REQUIRED_TOP_KEYS) {
    if (!(key in obj)) {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          `Missing required key: ${key}`,
          `/${key}`,
        ),
      );
    }
  }

  if ("schemaVersion" in obj && obj["schemaVersion"] !== "2.0.0") {
    issues.push(
      issue(
        "DNA_SCHEMA_INVALID",
        `Unsupported schemaVersion: ${String(obj["schemaVersion"])} (canonical is 2.0.0)`,
        "/schemaVersion",
      ),
    );
  }

  const arrayKeys = [
    "roles",
    "entities",
    "edges",
    "policies",
    "stateMachines",
    "pulses",
    "lenses",
    "bridges",
  ] as const;
  for (const key of arrayKeys) {
    if (key in obj && !Array.isArray(obj[key])) {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          `${key} must be an array`,
          `/${key}`,
        ),
      );
    }
  }

  if ("metadata" in obj) {
    const meta = obj["metadata"];
    if (!isPlainObject(meta)) {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          "metadata must be an object",
          "/metadata",
        ),
      );
    } else {
      requireString(meta, "systemName", "/metadata/systemName", issues);
      if (!("domain" in meta) || typeof meta["domain"] !== "string") {
        issues.push(
          issue(
            "DNA_SCHEMA_INVALID",
            "metadata.domain must be a string",
            "/metadata/domain",
          ),
        );
      } else if (!DOMAIN_SET.has(meta["domain"] as string)) {
        issues.push(
          issue(
            "DNA_SCHEMA_INVALID",
            `Unsupported metadata.domain: ${String(meta["domain"])}`,
            "/metadata/domain",
          ),
        );
      }
      if (
        !("activeTheme" in meta) ||
        typeof meta["activeTheme"] !== "string"
      ) {
        issues.push(
          issue(
            "DNA_SCHEMA_INVALID",
            "metadata.activeTheme must be a string",
            "/metadata/activeTheme",
          ),
        );
      } else if (!THEME_SET.has(meta["activeTheme"] as string)) {
        issues.push(
          issue(
            "DNA_SCHEMA_INVALID",
            `Unsupported metadata.activeTheme: ${String(meta["activeTheme"])}`,
            "/metadata/activeTheme",
          ),
        );
      }
    }
  }

  if ("roles" in obj && Array.isArray(obj["roles"])) {
    validateArrayItems(obj["roles"] as unknown[], "/roles", issues, (item, path) => {
      requireString(item, "id", `${path}/id`, issues);
      requireString(item, "name", `${path}/name`, issues);
      requireArray(item, "capabilities", `${path}/capabilities`, issues);
    });
  }

  if ("entities" in obj && Array.isArray(obj["entities"])) {
    validateArrayItems(
      obj["entities"] as unknown[],
      "/entities",
      issues,
      (item, path) => {
        requireString(item, "id", `${path}/id`, issues);
        requireString(item, "name", `${path}/name`, issues);
        validateEntityProperties(item["properties"], `${path}/properties`, issues);
      },
    );
  }

  if ("edges" in obj && Array.isArray(obj["edges"])) {
    validateArrayItems(obj["edges"] as unknown[], "/edges", issues, (item, path) => {
      requireString(item, "id", `${path}/id`, issues);
      requireString(item, "fromEntityId", `${path}/fromEntityId`, issues);
      requireString(item, "toEntityId", `${path}/toEntityId`, issues);
      requireString(item, "relation", `${path}/relation`, issues);
      const card = item["cardinality"];
      if (card !== "1:1" && card !== "1:N" && card !== "N:M") {
        issues.push(
          issue(
            "DNA_SCHEMA_INVALID",
            "cardinality must be 1:1, 1:N or N:M",
            `${path}/cardinality`,
          ),
        );
      }
    });
  }

  if ("policies" in obj && Array.isArray(obj["policies"])) {
    validateArrayItems(
      obj["policies"] as unknown[],
      "/policies",
      issues,
      (item, path) => {
        requireString(item, "id", `${path}/id`, issues);
        requireString(item, "entityId", `${path}/entityId`, issues);
        const vis = item["visibility"];
        if (vis !== "workspace" && vis !== "relation") {
          issues.push(
            issue(
              "DNA_SCHEMA_INVALID",
              "visibility must be workspace or relation",
              `${path}/visibility`,
            ),
          );
        }
        requireArray(
          item,
          "requiredCapabilities",
          `${path}/requiredCapabilities`,
          issues,
        );
      },
    );
  }

  if ("stateMachines" in obj && Array.isArray(obj["stateMachines"])) {
    validateArrayItems(
      obj["stateMachines"] as unknown[],
      "/stateMachines",
      issues,
      (item, path) => {
        requireString(item, "id", `${path}/id`, issues);
        requireString(item, "name", `${path}/name`, issues);
        requireString(item, "bindEntityId", `${path}/bindEntityId`, issues);
        requireString(
          item,
          "bindEnumPropertyId",
          `${path}/bindEnumPropertyId`,
          issues,
        );
        requireString(item, "initialState", `${path}/initialState`, issues);
        requireArray(item, "transitions", `${path}/transitions`, issues);
        if (Array.isArray(item["transitions"])) {
          validateArrayItems(
            item["transitions"] as unknown[],
            `${path}/transitions`,
            issues,
            (tr, tPath) => {
              requireString(tr, "id", `${tPath}/id`, issues);
              requireString(tr, "from", `${tPath}/from`, issues);
              requireString(tr, "to", `${tPath}/to`, issues);
              requireArray(tr, "allowedRoles", `${tPath}/allowedRoles`, issues);
              if ("guards" in tr) {
                requireArray(tr, "guards", `${tPath}/guards`, issues);
                if (Array.isArray(tr["guards"])) {
                  validateArrayItems(
                    tr["guards"] as unknown[],
                    `${tPath}/guards`,
                    issues,
                    (g, gPath) => {
                      requireString(g, "kind", `${gPath}/kind`, issues);
                    },
                  );
                }
              }
            },
          );
        }
      },
    );
  }

  if ("pulses" in obj && Array.isArray(obj["pulses"])) {
    validateArrayItems(
      obj["pulses"] as unknown[],
      "/pulses",
      issues,
      (item, path) => {
        requireString(item, "id", `${path}/id`, issues);
        requireString(item, "name", `${path}/name`, issues);
        requireObject(item, "trigger", `${path}/trigger`, issues);
        requireArray(item, "guards", `${path}/guards`, issues);
        requireArray(item, "mutations", `${path}/mutations`, issues);
        requireArray(item, "emits", `${path}/emits`, issues);
        if (Array.isArray(item["guards"])) {
          validateArrayItems(
            item["guards"] as unknown[],
            `${path}/guards`,
            issues,
            (g, gPath) => {
              requireString(g, "kind", `${gPath}/kind`, issues);
            },
          );
        }
        if (Array.isArray(item["mutations"])) {
          validateArrayItems(
            item["mutations"] as unknown[],
            `${path}/mutations`,
            issues,
            (m, mPath) => {
              requireString(m, "targetPropertyId", `${mPath}/targetPropertyId`, issues);
              requireString(m, "operation", `${mPath}/operation`, issues);
              if (!("value" in m) || !isPlainObject(m["value"])) {
                issues.push(
                  issue(
                    "DNA_SCHEMA_INVALID",
                    "mutation value must be an Expression object",
                    `${mPath}/value`,
                  ),
                );
              } else {
                requireString(
                  m["value"] as Record<string, unknown>,
                  "kind",
                  `${mPath}/value/kind`,
                  issues,
                );
              }
            },
          );
        }
        if (Array.isArray(item["emits"])) {
          validateArrayItems(
            item["emits"] as unknown[],
            `${path}/emits`,
            issues,
            (e, ePath) => {
              requireString(e, "atom", `${ePath}/atom`, issues);
              requireObject(e, "payload", `${ePath}/payload`, issues);
            },
          );
        }
      },
    );
  }

  if ("lenses" in obj && Array.isArray(obj["lenses"])) {
    validateArrayItems(
      obj["lenses"] as unknown[],
      "/lenses",
      issues,
      (item, path) => {
        requireString(item, "id", `${path}/id`, issues);
        requireString(item, "name", `${path}/name`, issues);
        requireString(item, "bindEntityId", `${path}/bindEntityId`, issues);
        requireString(item, "layout", `${path}/layout`, issues);
        requireArray(item, "projections", `${path}/projections`, issues);
        if (Array.isArray(item["projections"])) {
          validateArrayItems(
            item["projections"] as unknown[],
            `${path}/projections`,
            issues,
            (p, pPath) => {
              requireString(p, "id", `${pPath}/id`, issues);
              requireString(p, "type", `${pPath}/type`, issues);
            },
          );
        }
        if ("filter" in item) {
          requireArray(item, "filter", `${path}/filter`, issues);
          if (Array.isArray(item["filter"])) {
            validateArrayItems(
              item["filter"] as unknown[],
              `${path}/filter`,
              issues,
              (f, fPath) => {
                requireString(f, "kind", `${fPath}/kind`, issues);
              },
            );
          }
        }
      },
    );
  }

  if ("bridges" in obj && Array.isArray(obj["bridges"])) {
    validateArrayItems(
      obj["bridges"] as unknown[],
      "/bridges",
      issues,
      (item, path) => {
        requireString(item, "id", `${path}/id`, issues);
        requireString(item, "name", `${path}/name`, issues);
        const proto = item["protocol"];
        if (
          proto !== "REST_WEBHOOK" &&
          proto !== "MCP_STDIO" &&
          proto !== "MCP_SSE"
        ) {
          issues.push(
            issue(
              "DNA_SCHEMA_INVALID",
              "protocol must be REST_WEBHOOK, MCP_STDIO or MCP_SSE",
              `${path}/protocol`,
            ),
          );
        }
        requireString(
          item,
          "endpointOrCommand",
          `${path}/endpointOrCommand`,
          issues,
        );
        requireArray(item, "egressAllowlist", `${path}/egressAllowlist`, issues);
        requireBoolean(item, "idempotent", `${path}/idempotent`, issues);
        requireBoolean(
          item,
          "simulatedInDemo",
          `${path}/simulatedInDemo`,
          issues,
        );
      },
    );
  }

  if ("seedData" in obj) {
    const seed = obj["seedData"];
    if (!isPlainObject(seed)) {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          "seedData must be an object keyed by entityId",
          "/seedData",
        ),
      );
    } else {
      for (const [key, val] of Object.entries(seed)) {
        const arrPath = `/seedData/${key}`;
        if (!Array.isArray(val)) {
          issues.push(
            issue(
              "DNA_SCHEMA_INVALID",
              `seedData.${key} must be an array`,
              arrPath,
            ),
          );
          continue;
        }
        validateArrayItems(val as unknown[], arrPath, issues, (item, path) => {
          requireString(item, "id", `${path}/id`, issues);
          requireObject(item, "properties", `${path}/properties`, issues);
        });
      }
    }
  }

  return issues;
}

export class SchemaRegistry {
  static readonly CANONICAL_VERSION = "2.0.0" as const;

  /** Registered JSON Schema document for DNAWorkspace 2.0.0. */
  static jsonSchema(): typeof DNA_WORKSPACE_JSON_SCHEMA {
    return DNA_WORKSPACE_JSON_SCHEMA;
  }

  /**
   * Full P1 pipeline: structure → SemanticCompiler.
   * Non-objects / malformed nested members never reach the compiler.
   */
  static validate(raw: unknown): CompilationResult {
    const structural = validateStructure(raw);
    if (structural.length > 0) {
      return {
        valid: false,
        issues: structural,
        propertyIndex: new Map(),
        machineBoundProperties: new Set(),
      };
    }
    return SemanticCompiler.compile(raw as DNAWorkspace);
  }

  /** Compile a typed workspace (skips redundant top-level shape checks beyond compiler). */
  static compile(dna: DNAWorkspace): CompilationResult {
    return SemanticCompiler.compile(dna);
  }
}
