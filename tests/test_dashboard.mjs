// Stubbed data through the REAL dashboard code extracted from an admin page.
// Usage: node tests/test_dashboard.mjs [admin/index.html | sites-admin/index.html]
import { readFileSync } from "fs";
import assert from "assert";

const page = process.argv[2] || "admin/index.html";
const html = readFileSync(new URL("../" + page, import.meta.url), "utf8");
const start = html.indexOf("// ---------- 📊 Portfölj (Board OS dashboard) ----------");
const end = html.indexOf("// ---------- Live-cockpit");
assert.ok(start > 0 && end > start, "portfolio block found");
const block = html.slice(start, end);

const nodes = {};
const $ = (id) => (nodes[id] = nodes[id] || { innerHTML: "", textContent: "",
  classList: { add() {}, remove() {} }, querySelectorAll: () => [], querySelector: () => null,
  set onclick(f) {} });
const esc = (s) => (s ?? "").toString().replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const stClass = (s) => "st-" + (s || "").replace(/[^a-z_]/gi, "");
const toast = () => {};
const localStorage = { getItem: () => "[]", setItem: () => {} };
const sb = { from: () => ({ select: () => ({ order: () => ({ limit: () => ({ data: [] }) }) }) }) };
globalThis.localStorage = localStorage;

// Defined outside the portfolio block (Kommandobryggans översikt, PR #8); the
// portfolio rendering only notifies it, so a no-op is enough here.
const updateCommandOverview = () => {};
const api = new Function("$", "esc", "stClass", "toast", "sb", "updateCommandOverview",
  block + "\nreturn { trafficLight, projectEconomy, renderSummary, renderQueue, renderProjects, renderFunnel, renderAccuracy, renderLadder, ladderContribution, queueRank, kr, setPF: (v) => { PF = v; } };")
  ($, esc, stClass, toast, sb, updateCommandOverview);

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
  budget: { api_sek: 120, purchases_sek: 99, total_sek: 219, cap_sek: 500, remaining_sek: 281, blocked: false },
  slotCap: 4,
  ladder: { step: 1, step_since: "2026-08-01", net_this_month: 2397.8, verified_this_month: 2500,
            next_step: 2, next_threshold: 5000, distance_sek: 2602.2,
            unlocks: "Styrelsen får FÖRESLÅ mandatnivå 2 (publicera i godkända kanaler)", below_since: null },
  ladderForecast: { target_step: 2, eta_month: "2026-11-01", carrying: "Beslutsverktyg", expected_cost_sek: 800 },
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
assert.ok(sum.includes("3 / 4"), "active projects shown against OPEN slots, not the ceiling");
assert.ok(sum.includes("6 platser låsta"), "locked slots explained");

// Global cap, zero and missing budget must keep their actual meanings.
assert.ok(sum.includes("219 kr av 500 kr"), "global cap shown");
const oldBudget=PF.budget;PF.budget=null;api.renderSummary();assert.ok(nodes.pfSummary.innerHTML.includes("Budgetdata saknas"));
PF.budget={...oldBudget,cap_sek:0};api.renderSummary();assert.ok(nb(nodes.pfSummary.innerHTML).includes("219 kr av 0 kr"));
PF.budget=oldBudget;api.renderSummary();

// ---- 1b. the revenue ladder ----
const lad = nb(api.renderLadder());
assert.ok(lad.includes("steg 1"), "current step");
assert.ok(lad.includes("2 398 kr") || lad.includes("2 397 kr"), "verified net this month");
assert.ok(lad.includes("före momsjustering"), "net is labelled honestly until Stripe is wired");
assert.ok(lad.includes("Kvar till steg 2") && lad.includes("2 602 kr"), "distance to next step");
assert.ok(lad.includes("mandatnivå 2"), "what the next step unlocks");
assert.ok(lad.includes("Äldre prognos: steg 2") && lad.includes("Beslutsverktyg"), "board forecast shown");
assert.ok(lad.includes("Board OS-stegen gäller styrelsens förslag"), "ladder unlocks proposals only");

// a shortfall must be visible before it costs a step
api.setPF({ ...PF, ladder: { ...PF.ladder, step: 2, next_step: 3, net_this_month: null, below_since: "2026-08-01" },
  ladderForecast: { ...PF.ladderForecast, target_step: 3 } });
const missingNet = nb(api.renderLadder());
assert.ok(missingNet.includes("Historiskt mått under steget"), "downgrade warning");
assert.ok(missingNet.includes("Äldre prognos: steg 3") && missingNet.includes("okänt"), "board forecast is independent of observed net");

api.setPF({ ...PF, ladder: { step: 4, next_step: 5, next_threshold: "75000", distance_sek: 73766, net_this_month: 1234, unlocks: "Planens målnivå" },
  ladderForecast: { target_step: "5", carrying: "Gammalt mål" } });
const formerTarget = nb(api.renderLadder());
assert.ok(formerTarget.includes("1 234 kr") && formerTarget.includes("rätt att föreslå kvartalsmål"), "observed net and Board OS proposal information");
assert.ok(!/75 000|73 766|Planens målnivå|Gammalt mål/.test(formerTarget), "obsolete target and forecast are suppressed even when returned by the RPC");
api.setPF({ ...PF, ladder: { step: 5, next_step: 6, net_this_month: 1234, unlocks: "Målnivån är nådd" } });
const quarter = nb(api.renderLadder());
assert.ok(quarter.includes("Styrelsen får föreslå kvartalsmål. Ägaren godkänner.") && !quarter.includes("Målnivån är nådd"), "reached proposal right is kept as Board OS information");
api.setPF(PF);

// contribution = verified minus what is not ours minus this month's cost
assert.equal(Math.round(api.ladderContribution("p1")), Math.round(2500 - 0 - (3.2 + 99)));
assert.ok(sum.includes("219 kr") && sum.includes("500 kr"), "budget meter");

// ---- 2. traffic light ----
assert.equal(api.trafficLight(projects[0]).dot, "🟢");
assert.equal(api.trafficLight(projects[1]).dot, "🔴");
assert.ok(api.trafficLight(projects[1]).text.includes("stoppa eller motivera"));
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
assert.ok(q.includes("Godkänn") && q.includes("Avslå") && (q.includes("Fråga styrelsen") || q.includes("Be om förtydligande")), "three buttons");

// ---- 4. project cards ----
api.renderProjects();
const cards = nb(nodes.pfProjects.innerHTML);
assert.ok(cards.includes("Validering</b> i 5 dagar"), "days in phase");
assert.ok(cards.includes("VERIFIERAD"), "revenue labelled");
assert.ok(cards.includes("Lever vidare trots missat mål: Två piloter"), "keep-alive justification on the card");
assert.ok(cards.includes("väntar på dig"), "waiting flag");
assert.ok((cards.includes("Ingen tes angiven") || cards.includes("Projektbeskrivning saknas")), "empty is empty, not invented");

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
