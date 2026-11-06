// Provider availability policy v1. Metadata is not permission to spend.
import { IMPLEMENTERADE } from "./contract.ts";
import type { Price, Route } from "./core.ts";

export const AVAILABILITY_SETTING = "vaxel.availability.v1";
// Future service_role-only RPC: no migration or production activation in this PR.
// One database snapshot must contain policy and exact current price together.
export const AVAILABILITY_SNAPSHOT_RPC = "zeus_vaxel_availability_snapshot_v1";
export const AVAILABILITY_REVISION = "vaxel-availability-1";
export const PRICE_MAX_AGE_MS = 24 * 60 * 60 * 1000;
const CATALOGUED = ["anthropic", "openai", "gemini_aistudio", "gemini_vertex_eu", "moonshot", "deepinfra", "nebius", "mistral", "jev",
  "deepseek", "xiaomi_mimo"];
// Explicit test coverage, not inferred when another adapter is implemented.
// 247: jev (jev_test.ts och tests/vaxel-accounting.test.mjs), bara i klassen typat_beslut.
const TESTED = ["anthropic", "openai", "gemini_aistudio", "gemini_vertex_eu", "moonshot", "mistral", "jev", "deepseek", "xiaomi_mimo"];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const object = (v: unknown): Record<string, unknown> | null =>
  v !== null && typeof v === "object" && !Array.isArray(v) ? v as Record<string, unknown> : null;
const amount = (v: unknown): number | null => {
  if (!(typeof v === "number" || typeof v === "string" && /^\d+(\.\d+)?$/.test(v))) return null;
  const n = Number(v);
  return Number.isFinite(n) && n >= 0 ? n : null;
};
const timestamp = (v: unknown): number => {
  if (typeof v !== "string" || !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$/.test(v)) return NaN;
  const t = Date.parse(v);
  return Number.isFinite(t) && new Date(t).toISOString() === v ? t : NaN;
};

export type Attestation = {
  workspace: string; provider: string; model: string; receipt_id: string;
  price_snapshot: unknown;
};

/** Absent policy and explicit shadow preserve the existing controlled flow.
 * Invalid configured policy fails closed. Activation is a separate reviewed change. */
export function availabilityMode(value: unknown): "shadow" | "enforce" | "invalid" {
  if (value === undefined) return "shadow";
  const p = object(value);
  if (!p || p.policy_version !== 1 || p.adapter_revision !== AVAILABILITY_REVISION ||
      !Array.isArray(p.attestations)) return "invalid";
  if (p.mode === "enforce" && !(Number.isSafeInteger(p.generation) && Number(p.generation) > 0)) return "invalid";
  return p.mode === "shadow" || p.mode === "enforce" ? p.mode : "invalid";
}

// An immutable decision epoch. Canonical JSON also catches edits made without
// incrementing generation; object key order has no policy significance.
export function policyFingerprint(value: unknown): string | null {
  if (availabilityMode(value) !== "enforce") return null;
  const canonical = (v: unknown): unknown => Array.isArray(v) ? v.map(canonical) :
    object(v) ? Object.fromEntries(Object.entries(v as Record<string, unknown>)
      .sort(([a], [b]) => a.localeCompare(b)).map(([k, x]) => [k, canonical(x)])) : v;
  try { return JSON.stringify(canonical(value)); } catch { return null; }
}

export function routeAttestation(value: unknown, workspace: string, route: Route): Attestation | null {
  if (availabilityMode(value) === "invalid") return null;
  const entries = object(value)?.attestations;
  if (!Array.isArray(entries)) return null;
  const matches = entries.map(object).filter((a) => a && a.workspace === workspace &&
    a.provider === route.provider && a.model === route.model);
  const a = matches.length === 1 ? matches[0] : null;
  return a && typeof a.receipt_id === "string" && UUID.test(a.receipt_id) ? a as Attestation : null;
}

/** giltig_fran is a price's effective date, never proof of a fresh check.
 * Bind the owner's checked snapshot to every price field used by accounting. */
export function freshPriceSnapshot(snapshot: unknown, price: Price, now: Date): boolean {
  const s = object(snapshot), p = object(s?.price);
  const checked = timestamp(s?.checked_at), time = now.getTime();
  if (!s || !p || !Number.isFinite(time) || !Number.isFinite(checked) || checked > time ||
      time - checked >= PRICE_MAX_AGE_MS || typeof s.source_ref !== "string" ||
      !/^https:\/\/[^\s]{1,500}$/.test(s.source_ref)) return false;
  const actual = price as unknown as Record<string, unknown>;
  for (const key of ["provider", "model", "tier", "aktiv", "giltig_fran"]) {
    if ((p[key] ?? null) !== (actual[key] ?? null)) return false;
  }
  if (price.aktiv !== true) return false;
  for (const key of ["sek_per_mtok_in", "sek_per_mtok_out", "sek_per_mtok_cache_las", "sek_per_mtok_cache_skriv",
    "lang_kontext_troskel", "lang_kontext_faktor"]) {
    const required = key === "sek_per_mtok_in" || key === "sek_per_mtok_out";
    const a = actual[key], b = p[key];
    if (a == null && b == null && !required) continue;
    if (amount(a) === null || amount(b) === null || amount(a) !== amount(b)) return false;
    if (key === "lang_kontext_troskel" && !Number.isSafeInteger(amount(a))) return false;
    if (key === "lang_kontext_faktor" && amount(a) === 0) return false;
  }
  return true;
}

/** The attestation is checked against a real terminal row, not a key check,
 * pulse, catalog entry or subscription. No provider response is retained here. */
export function verifiedReceipt(receipt: unknown, attestation: Attestation, workspaceId: string, now: Date): boolean {
  const r = object(receipt);
  if (!r || r.id !== attestation.receipt_id || r.workspace_id !== workspaceId ||
      r.provider !== attestation.provider || r.model !== attestation.model || r.status !== "klar" ||
      r.fel != null || amount(r.kostnad_sek) === null) return false;
  if (!(Number.isSafeInteger(r.tokens_in) && Number.isSafeInteger(r.tokens_out) &&
      Number(r.tokens_in) >= 0 && Number(r.tokens_out) > 0)) return false;
  // PostgreSQL may serialize more than millisecond precision and a +00:00 offset.
  const created = typeof r.created_at === "string" ? Date.parse(r.created_at) : NaN;
  return Number.isFinite(created) && Number.isFinite(now.getTime()) && created <= now.getTime();
}

/** Reporting and static recommendations are strict even while runtime shadows.
 * callable means eligible to attempt reservation; budget/auth gates still apply. */
export function providerAvailability(provider: string, liveVerified = false, priceFresh = false) {
  const catalogued = CATALOGUED.includes(provider);
  const implemented = IMPLEMENTERADE.includes(provider);
  const tested = TESTED.includes(provider);
  const live_verified = implemented && tested && liveVerified === true;
  return { catalogued, implemented, tested, live_verified,
    callable: catalogued && implemented && tested && live_verified && priceFresh === true,
    execution_path: provider === "jev" ? "vaxel_typat_beslut" :
      implemented ? "vaxel" : "catalogue_only" };
}
