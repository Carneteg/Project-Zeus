/**
 * G1 — RFC 8785 / JCS-inspired canonicalization + sha256 hash scope (Bevisplan G1).
 * Re-exports the same rules as PatchControlPlane.canonicalHash for PCS-Public.
 */
import { createHash } from "node:crypto";

export function jcsCanonicalize(value: unknown): string {
  if (value === null || typeof value !== "object") {
    if (typeof value === "number" && !Number.isFinite(value)) {
      throw new Error("JCS: NaN/Infinity not allowed");
    }
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return "[" + value.map(jcsCanonicalize).join(",") + "]";
  }
  const obj = value as Record<string, unknown>;
  const keys = Object.keys(obj)
    .filter((k) => obj[k] !== undefined)
    .sort();
  return (
    "{" +
    keys.map((k) => JSON.stringify(k) + ":" + jcsCanonicalize(obj[k])).join(",") +
    "}"
  );
}

export function jcsHash(value: unknown): string {
  return "sha256:" + createHash("sha256").update(jcsCanonicalize(value)).digest("hex");
}

/** Hash scope used by PCS-Public v0.1 — DNA + revision metadata only. */
export interface HashScope {
  revision: number;
  dna: unknown;
  parentRevision: number | null;
}

export function hashScopeDigest(scope: HashScope): string {
  return jcsHash({
    revision: scope.revision,
    parentRevision: scope.parentRevision,
    dna: scope.dna,
  });
}
