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
import { DNA_WORKSPACE_JSON_SCHEMA } from "./dna-workspace.schema";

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

function issue(
  code: EngineErrorCode,
  message: string,
  path: string,
): ValidationIssue {
  return { code, message, path };
}

/**
 * Lightweight structural validation (no AJV dependency in Zeus CI).
 * Checks schemaVersion, required top-level keys, and array/object shapes
 * listed in DNA_WORKSPACE_JSON_SCHEMA.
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

  if ("seedData" in obj) {
    const seed = obj["seedData"];
    if (seed === null || typeof seed !== "object" || Array.isArray(seed)) {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          "seedData must be an object keyed by entityId",
          "/seedData",
        ),
      );
    } else {
      for (const [key, val] of Object.entries(
        seed as Record<string, unknown>,
      )) {
        if (!Array.isArray(val)) {
          issues.push(
            issue(
              "DNA_SCHEMA_INVALID",
              `seedData.${key} must be an array`,
              `/seedData/${key}`,
            ),
          );
        }
      }
    }
  }

  if ("metadata" in obj) {
    const meta = obj["metadata"];
    if (meta === null || typeof meta !== "object" || Array.isArray(meta)) {
      issues.push(
        issue(
          "DNA_SCHEMA_INVALID",
          "metadata must be an object",
          "/metadata",
        ),
      );
    } else {
      const m = meta as Record<string, unknown>;
      for (const k of ["systemName", "domain", "activeTheme"] as const) {
        if (!(k in m) || typeof m[k] !== "string") {
          issues.push(
            issue(
              "DNA_SCHEMA_INVALID",
              `metadata.${k} must be a string`,
              `/metadata/${k}`,
            ),
          );
        }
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
   * Non-objects never reach the compiler.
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
