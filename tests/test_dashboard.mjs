// Stubbed data through the REAL dashboard code extracted from admin/index.html.
import { readFileSync } from "fs";
import assert from "assert";

const html = readFileSync(new URL("../admin/index.html", import.meta.url), "utf8");
const start = html.indexOf("// ---------- 📊 Portfölj (Board OS dashboard) ----------");
const end = html.indexOf("// ---------- Live-cockpit");
assert.ok(start > 0 && end > start, "portfolio block found");
const block = html.slice(start, end);

const nodes = {};
const $ = (id) => (nodes[id] = nodes[id] || { innerHTML: "", textContent: "",
  classList: { add() {}, remove() {} }, querySelectorAll: () => [],
  set onclick(f) {} });
const esc = (s) => (s ?? "").toString().replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const stClass = (s) => "st-" + (s || "").replace(/[^a-z_]/gi, "");
const toast = () => {};
const localStorage = { getItem: () => "[]", setItem: () => {} };
const sb = { from: () => ({ select: () => ({ order: () => ({ limit: () => ({ data: [] }) }) }) }) };
globalThis.localStorage = localStorage;

const api = new Function("$", "esc", "stClass", "toast", "sb",
  block + "\nreturn { PHASES, trafficLight, projectEconomy, renderSummary, renderQueue, renderProjects, renderFunnel, renderAccuracy, queueRank, kr, setPF: (v) => { PF = v; } };")
  ($, esc, stClass, toast, sb);

const iso = (d) => d.toISOString().slice(0, 10);
const day = 86400000;
const today = new Date();

// ---- stub portfolio ----
const projects = [
  { id: "p1", name: "Beslutsverktyg", thesis: "Säljs till ledningsgrupper", status: "aktiv",
    phase: "Validering", phase_since: new Date(today - 5 * day).toISOString(),
    goal_metric: "Första betalande kund", goal_deadline: iso(new Date(+today + 20 * day)),
    stop_criteria: "Noll betalande efter 30 dagar", next_action: "Tre pilotsamtal",
    waiting_on_owner: false, keep_alive_reason: null },
  { id: "p2", name: "Sen deadline", thesis: "x", status: "aktiv", phase: "Bygge",
    phase_since: new Date(today - 40 * day).toISOString(), goal_metric: "10 kunder",
    goal_deadline: iso(new Date(+today - 5 * day)), stop_criteria: "s",
    waiting_on_owner: true, keep_alive_reason: "Två piloter i slutförhandling" },
  { id: "p3", name: "Utan mål", thesis: null, status: "aktiv", phase: "Idé",
    phase_since: today.toISOString(), goal_deadline: null, waiting_on_owner: false },
];
const PF = {
  projects,
  requests: [
    { id: "r1", project_id: "p1", kind: "beslut", title: "Köp domän", status: "öppen",
      recommendation: "Godkänn", motivation: "Behövs för lansering", consequence: "Domänen kan tas",
      value_sek: 200, deadline: iso(new Date(+today + 10 * day)), ledger_id: "l1" },
    { id: "r2", project_id: "p2", kind: "stöd", title: "Logga in hos leverantören", status: "öppen",
      consequence: "Projektet står still", value_sek: 5000, deadline: iso(new Date(+today - 2 * day)) },
    { id: "r3", project_id: null, kind: "beslut", title: "Stort värde, ingen deadline", status: "öppen",
      consequence: "Inget", value_sek: 99999, deadline: null },
  ],
  revenue: [
    { project_id: "p1", amount_sek: 2500, kind: "verifierad", source: "Stripe utbetalning", occurred_on: iso(today), created_at: today.toISOString() },
    { project_id: "p1", amount_sek: 90000, kind: "antagen", occurred_on: iso(today), created_at: today.toISOString() },
  ],
  ledger: [
    { id: "l1", project_id: "p1", kind: "köp", amount_sek: 149, purpose: "Domän", status: "föreslagen", created_at: today.toISOString() },
    { id: "l2", project_id: "p1", kind: "köp", amount_sek: 99, purpose: "Ikoner", status: "godkänd", created_at: today.toISOString() },
  ],
  tasks: [{ id: "t1", goal: "[TEXTLÄGE] RESEARCH …", status: "completed", cost_sek: 3.2, created_at: today.toISOString(), board_project_id: "p1", source: "board" }],
  decisions: [{ id: "d1", project_id: "p1", decision: "BUILD", votes: { PRODUCT: "BUILD", RISK: "WAIT" }, chairman: "Kör, men testa priset", changed: "Ny konkurrent", created_at: today.toISOString() }],
  phaseLog: [], ideas: [
    { id: "i1", name: "Idé A", score: 80, effort: "S", motivation: "Kan sälja sig själv", status: "tratten" },
  ],
  budget: { api_sek: 120, purchases_sek: 99, total_sek: 219, cap_sek: 2000, remaining_sek: 1781, blocked: false },
};
api.setPF(PF);

// ---- 1. verified and assumed are never mixed ----
const e1 = api.projectEconomy("p1");
assert.equal(e1.verifieradTotal, 2500, "verified total");
assert.equal(e1.antagenTotal, 90000, "assumed kept apart");
assert.equal(e1.kostnadTotal, 3.2 + 99, "cost = api cost + APPROVED purchases only");
api.renderSummary();
const nb = (t) => t.replace(/\u00a0/g, " ");
const sum = nb(nodes.pfSummary.innerHTML);
assert.ok(sum.includes("2 500 kr"), "verified shown");
assert.ok(sum.includes("90 000 kr") && sum.includes("räknas inte"), "assumed shown but excluded");
assert.ok(sum.includes("3 / 10"), "active projects out of cap");
assert.ok(sum.includes("219 kr") && sum.includes("2 000 kr"), "budget meter");

// ---- 2. traffic light ----
assert.equal(api.trafficLight(projects[0]).dot, "🟢");
assert.equal(api.trafficLight(projects[1]).dot, "🔴");
assert.ok(api.trafficLight(projects[1]).text.includes("döda eller motivera"));
assert.equal(api.trafficLight(projects[2]).dot, "⚪");
assert.ok(api.trafficLight(projects[2]).text.includes("Inget mål satt"));
const soon = { ...projects[0], goal_deadline: iso(new Date(+today + 3 * day)) };
assert.equal(api.trafficLight(soon).dot, "🟡");

// ---- 3. queue: urgency first, then value; overdue flagged ----
const ranked = [...PF.requests].sort((a, b) => { const [d1, v1] = api.queueRank(a), [d2, v2] = api.queueRank(b); return d1 - d2 || v1 - v2; });
assert.deepEqual(ranked.map(r => r.id), ["r2", "r1", "r3"], "overdue first, then deadline, then value");
api.renderQueue();
const q = nb(nodes.pfQueue.innerHTML);
assert.ok(q.includes("FÖRSENAD"), "overdue marked");
assert.ok(q.includes("STÖD — behöver något från dig") && q.includes("BESLUT — du måste välja"), "support vs decision distinguished");
assert.ok(q.includes("Om du inte svarar"), "consequence always shown");
assert.ok(q.includes("föreslagen, inte betald"), "purchase is a proposal");
assert.ok(q.includes("Godkänn") && q.includes("Avslå") && q.includes("Fråga styrelsen"), "three buttons");

// ---- 4. project cards ----
api.renderProjects();
const cards = nb(nodes.pfProjects.innerHTML);
assert.ok(cards.includes("Validering</b> i 5 dagar"), "days in phase");
assert.ok(cards.includes("VERIFIERAD"), "revenue labelled");
assert.ok(cards.includes("Lever vidare trots missat mål: Två piloter"), "keep-alive justification on the card");
assert.ok(cards.includes("väntar på dig"), "waiting flag");
assert.ok(cards.includes("Ingen tes angiven"), "empty is empty, not invented");

// ---- 5. funnel respects the cap ----
api.renderFunnel();
assert.ok(nodes.pfFunnel.innerHTML.includes("7 ledig"), "free slots counted");
api.setPF({ ...PF, projects: Array.from({ length: 10 }, (_, i) => ({ ...projects[0], id: "x" + i, name: "P" + i })) });
api.renderFunnel();
assert.ok(nodes.pfFunnel.innerHTML.includes("Alla 10 platser är upptagna"), "funnel cannot start past the cap");
api.setPF(PF);

// ---- 6. accuracy is honest about thin data ----
api.renderAccuracy();
assert.ok(nodes.pfAccuracy.innerHTML.includes("För lite data"), "refuses to grade on nothing");

api.setPF({
  ...PF,
  projects: [
    { ...projects[0], id: "a", phase: "Intäkt", goal_deadline: iso(new Date(+today + 5 * day)) },
    { ...projects[0], id: "b", status: "dödad", phase: "Avvecklat", goal_deadline: iso(new Date(+today - 9 * day)) },
    { ...projects[0], id: "c", phase: "Bygge", goal_deadline: iso(new Date(+today - 3 * day)) },
  ],
  decisions: [
    { project_id: "a", decision: "BUILD", votes: { PRODUCT: "BUILD", RISK: "KILL" }, created_at: today.toISOString() },
    { project_id: "b", decision: "BUILD", votes: { PRODUCT: "BUILD", RISK: "KILL" }, created_at: today.toISOString() },
  ],
  phaseLog: [
    { project_id: "a", to_phase: "Intäkt", forecast_revenue_sek: 10000, created_at: new Date(+today - 30 * day).toISOString() },
    { project_id: "b", to_phase: "Bygge", forecast_revenue_sek: 20000, created_at: new Date(+today - 30 * day).toISOString() },
    { project_id: "c", to_phase: "Bygge", forecast_revenue_sek: 5000, created_at: new Date(+today - 30 * day).toISOString() },
  ],
  revenue: [{ project_id: "a", amount_sek: 2500, kind: "verifierad", source: "Stripe", created_at: today.toISOString(), occurred_on: iso(today) }],
});
api.renderAccuracy();
const acc = nb(nodes.pfAccuracy.innerHTML);
assert.ok(acc.includes("1</b> nådda") && acc.includes("2</b> missade"), "goals met/missed counted");
assert.ok(acc.includes("%") && acc.includes("lovade för mycket"), "forecast deviation shown, negative explained");
assert.ok(acc.includes("RISK: 1/2") && acc.includes("PRODUCT: 1/2"), "seat hit rate");
assert.ok(acc.includes("heuristiskt"), "labelled as a heuristic, not a verdict");

console.log("OK — dashboard renderar stubbad data korrekt (6 grupper)");
