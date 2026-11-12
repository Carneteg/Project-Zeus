import assert from "node:assert/strict";
import { AVAILABILITY_REVISION, AVAILABILITY_SNAPSHOT_RPC, availabilityMode, freshPriceSnapshot, policyFingerprint, providerAvailability, routeAttestation, verifiedReceipt } from "./availability.ts";

const now = new Date("2026-10-26T12:00:00.000Z");
const route = { ordning: 1, provider: "anthropic", model: "test-model" };
const price = { provider: route.provider, model: route.model, tier: "standard", aktiv: true,
  sek_per_mtok_in: 10, sek_per_mtok_out: 30, sek_per_mtok_cache_las: 1, sek_per_mtok_cache_skriv: 12 };
const receiptId = "00000000-0000-0000-0000-000000000001";
const attestation = { workspace: "zeus", provider: route.provider, model: route.model, receipt_id: receiptId,
  price_snapshot: { checked_at: now.toISOString(), source_ref: "https://example.invalid/pricing", price } };
const policy = { policy_version: 1, generation: 1, adapter_revision: AVAILABILITY_REVISION, mode: "enforce", attestations: [attestation] };
const receipt = { id: receiptId, workspace_id: "ws", provider: route.provider, model: route.model, status: "klar",
  tokens_in: 10, tokens_out: 2, kostnad_sek: 0.0002, fel: null, created_at: now.toISOString() };

Deno.test("classification: catalog, adapters, tests, live proof and separate runners", async () => {
  const catalog = JSON.parse(await Deno.readTextFile(new URL("../../../contracts/providers.json", import.meta.url)));
  assert.equal(catalog.availability_policy.atomic_snapshot_rpc, AVAILABILITY_SNAPSHOT_RPC);
  assert.equal(catalog.availability_policy.snapshot_rpc_installed_by_this_change, false);
  for (const p of catalog.leverantorer) {
    const a = providerAvailability(p.id);
    assert.deepEqual(a, Object.fromEntries(Object.entries(p.availability).filter(([key]) => key !== "live_evidence")));
    assert.equal(a.live_verified, false, p.id);
    assert.equal(a.callable, false, p.id);
  }
  for (const id of ["anthropic", "openai", "gemini_aistudio", "gemini_vertex_eu", "mistral", "moonshot", "jev", "deepseek", "xiaomi_mimo"]) {
    assert.equal(providerAvailability(id).implemented, true, id);
    assert.equal(providerAvailability(id, true, true).callable, true, id);
  }
  // Okända id:n, och de borttagna leverantörerna (303, #516), är aldrig implementerade eller anropbara.
  for (const id of ["okand_leverantor", "unknown", "deepinfra"]) {
    assert.equal(providerAvailability(id).implemented, false, id);
    assert.equal(providerAvailability(id, true, true).callable, false, id);
  }
  // 247: Jev går genom växeln, men bara i klassen typat_beslut (jev.ts).
  assert.equal(providerAvailability("jev").execution_path, "vaxel_typat_beslut");
});

Deno.test("activation: absent/shadow preserve flow, unknown policies close and attestations bind exact route", () => {
  assert.equal(availabilityMode(undefined), "shadow");
  assert.equal(availabilityMode({ ...policy, mode: "shadow" }), "shadow");
  for (const p of [null, {}, { ...policy, policy_version: 2 }, { ...policy, adapter_revision: "old" }, { ...policy, mode: "off" }]) {
    assert.equal(availabilityMode(p), "invalid");
  }
  assert.deepEqual(routeAttestation(policy, "zeus", route), attestation);
  for (const p of [{ ...policy, attestations: [] }, { ...policy, attestations: [attestation, attestation] },
    { ...policy, attestations: [{ ...attestation, receipt_id: "not-a-uuid" }] }]) {
    assert.equal(routeAttestation(p, "zeus", route), null);
  }
  assert.equal(routeAttestation(policy, "other", route), null);
  assert.equal(routeAttestation(policy, "zeus", { ...route, model: "other" }), null);
});

Deno.test("decision epoch is immutable and detects generation changes, revocation and edits", () => {
  const copy = JSON.parse(JSON.stringify(policy));
  const stamp = policyFingerprint(copy);
  assert.equal(typeof stamp, "string");
  assert.equal(policyFingerprint(Object.fromEntries(Object.entries(copy).reverse())), stamp);
  copy.generation++;
  assert.notEqual(policyFingerprint(copy), stamp);
  copy.generation--;
  copy.attestations[0].price_snapshot.source_ref = "https://example.invalid/rechecked";
  assert.notEqual(policyFingerprint(copy), stamp);
  copy.attestations = [];
  assert.notEqual(policyFingerprint(copy), stamp);
  assert.equal(policyFingerprint(undefined), null);
  assert.equal(policyFingerprint({ ...policy, mode: "shadow" }), null);
  for (const generation of [undefined, null, 0, -1, 1.5, "1", NaN, Infinity]) {
    assert.equal(availabilityMode({ ...policy, generation }), "invalid");
  }
});

Deno.test("price snapshots expire and bind all accounting fields without using effective date as freshness", () => {
  const snapshot = attestation.price_snapshot;
  assert.equal(freshPriceSnapshot(snapshot, price, now), true);
  assert.equal(freshPriceSnapshot({ ...snapshot, price: { ...price, sek_per_mtok_in: "10" } }, price, now), true);
  for (const p of [undefined, {}, { ...snapshot, checked_at: "2026-10-25T12:00:00.000Z" },
    { ...snapshot, checked_at: "2026-10-26T12:00:01.000Z" }, { ...snapshot, checked_at: "bad" },
    { ...snapshot, source_ref: "" }, { ...snapshot, price: { ...price, sek_per_mtok_cache_las: 2 } },
    { ...snapshot, price: { ...price, sek_per_mtok_in: "NaN" } }]) {
    assert.equal(freshPriceSnapshot(p, price, now), false);
  }
  for (const value of [NaN, Infinity, -1, "", "NaN", true, {}]) {
    const invalid = { ...price, sek_per_mtok_in: value };
    assert.equal(freshPriceSnapshot({ ...snapshot, price: invalid }, invalid as typeof price, now), false);
  }
  assert.equal(freshPriceSnapshot({price, giltig_fran: now.toISOString()}, price, now), false);
  assert.equal(freshPriceSnapshot(snapshot, { ...price, model: "different" }, now), false);
  assert.equal(freshPriceSnapshot(snapshot, price, new Date(NaN)), false);
});

Deno.test("live evidence requires exact terminal successful usage and known cost", () => {
  assert.equal(verifiedReceipt(receipt, attestation, "ws", now), true);
  for (const patch of [{ status: "reserverad" }, { status: "fel" }, { status: "hoppad" },
    { provider: "moonshot" }, { model: "other" }, { workspace_id: "other" }, { id: "other" },
    { kostnad_sek: null }, { kostnad_sek: "NaN" }, { tokens_out: 0 }, { tokens_in: 1.5 },
    { created_at: "bad" }, { created_at: "2026-10-27T12:00:00.000Z" }, { fel: "failure" }]) {
    assert.equal(verifiedReceipt({ ...receipt, ...patch }, attestation, "ws", now), false);
  }
  assert.equal(verifiedReceipt(null, attestation, "ws", now), false);
});
