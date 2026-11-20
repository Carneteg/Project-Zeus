/**
 * P10 — Version Scrubber (read-only). AT-28/29.
 * Scrub never mutates active revision or business data.
 */
import type { Id } from "../schema/dna-schema";

export interface ScrubFrame {
  revision: number;
  contentHash: string;
  missingFields: string[];
  unknownFields: string[];
  readOnly: true;
}

export interface RestorePreview {
  fromRevision: number;
  requiresChoice: boolean;
  options: Array<"null" | "default" | "mapping" | "abort">;
  message: string;
}

export function scrubToRevision(args: {
  revision: number;
  contentHash: string;
  projectedKeys: string[];
  availableKeys: string[];
}): ScrubFrame {
  const missing = args.projectedKeys.filter((k) => !args.availableKeys.includes(k));
  const unknown = args.availableKeys.filter((k) => !args.projectedKeys.includes(k));
  return {
    revision: args.revision,
    contentHash: args.contentHash,
    missingFields: missing,
    unknownFields: unknown,
    readOnly: true,
  };
}

/** AT-29: restore-as-new requires explicit choice when required field lacks data. */
export function restorePreview(args: {
  fromRevision: number;
  missingRequired: Id[];
}): RestorePreview {
  if (args.missingRequired.length === 0) {
    return {
      fromRevision: args.fromRevision,
      requiresChoice: false,
      options: ["default"],
      message: "Restore can proceed with defaults",
    };
  }
  return {
    fromRevision: args.fromRevision,
    requiresChoice: true,
    options: ["null", "default", "mapping", "abort"],
    message: `Missing required fields: ${args.missingRequired.join(",")}`,
  };
}
