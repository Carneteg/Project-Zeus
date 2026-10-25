import test from "node:test";
import assert from "node:assert/strict";
import { deriveProjectSnapshot, deriveWorkLane, evidenceKind } from "../sites-admin/dashboard-contracts.js";

test("stage and health stay separate", () => {
  const result = deriveProjectSnapshot({
    projekt_status: "aktiv",
    bygg_status: "bygger",
    budget_bygge_sek: 40,
    forbrukat_bygge_sek: 45,
    senaste_uppdrag: "2026-10-24T12:00:00Z",
  }, new Date("2026-10-25T12:00:00Z"));
  assert.equal(result.stage.key, "bygger");
  assert.equal(result.health.key, "critical");
  assert.equal(result.budget.remaining, -5);
});

test("work status derives one of four lanes", () => {
  assert.equal(deriveWorkLane({ status: "completed" }), "built");
  assert.equal(deriveWorkLane({ status: "running" }), "now");
  assert.equal(deriveWorkLane({ status: "pending" }), "next");
  assert.equal(deriveWorkLane({ status: "failed" }), "blocked");
});

test("unknown evidence never masquerades as assessment", () => {
  assert.equal(evidenceKind("forecast"), "forecast");
  assert.equal(evidenceKind("invented"), "fact");
});
