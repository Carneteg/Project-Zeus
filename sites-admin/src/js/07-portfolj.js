// ---------- 📊 Portfölj (Board OS dashboard) ----------
// Everything here is read from the control plane and shown as it is.
// Empty is empty: no placeholder projects, no invented figures, and
// assumed revenue is never added to verified revenue.

const MONTH_START = () => { const d = new Date(); return new Date(d.getFullYear(), d.getMonth(), 1); };

function kr(n) {
  const v = Math.round(Number(n) || 0);
  return v.toLocaleString("sv-SE") + " kr";
}
function daysBetween(a, b) { return Math.floor((b - a) / 86400000); }

// The clock is measured by the system; whether the GOAL is met is the
// board's call. We never pretend to grade a free-text goal.
function trafficLight(p) {
  if (p.status !== "aktiv") return { cls: "muted", dot: "⚪", text: p.phase };
  if (!p.goal_deadline) return { cls: "muted", dot: "⚪", text: "Inget mål satt — du kan sätta ett" };
  const left = daysBetween(new Date(), new Date(p.goal_deadline + "T23:59:59"));
  if (left < 0) return { cls: "red", dot: "🔴", text: `Deadline passerad för ${-left} dagar sedan — du behöver stoppa eller motivera` };
  if (left <= 7) return { cls: "amber", dot: "🟡", text: `${left} dagar kvar till deadline` };
  return { cls: "green", dot: "🟢", text: `${left} dagar kvar till deadline` };
}

// Senaste läsfelet, eller null efter en lyckad läsning. PF behåller då förra lyckade datan.
let pfFel = null;
let PF = { projects: [], requests: [], revenue: [], ledger: [], tasks: [], decisions: [], phaseLog: [], ideas: [], budget: null, ladder: null, slotCap: 3, ladderForecast: null };

async function loadPortfolio() {
  const [projects, requests, revenue, ledger, tasks, decisions, phaseLog, ideas, budget, ladder, slotCap, ladderFc] = await Promise.all([
    sb.from("board_projects").select("*").order("created_at", { ascending: false }),
    sb.from("board_requests").select("*").order("created_at", { ascending: false }).limit(60),
    sb.from("board_revenue").select("*").limit(500),
    sb.from("board_ledger").select("*").limit(500),
    sb.from("agent_tasks").select("id, goal, status, cost_sek, created_at, board_project_id, source, projekt_typ").not("board_project_id", "is", null).order("created_at", { ascending: false }).limit(200),
    sb.from("board_decisions").select("*").order("created_at", { ascending: false }).limit(100),
    sb.from("board_phase_log").select("*").order("created_at", { ascending: false }).limit(200),
    sb.from("board_ideas").select("*").order("score", { ascending: false }).limit(50),
    sb.rpc("board_budget_status"),
    sb.rpc("board_ladder_status"),
    sb.rpc("board_slot_cap"),
    sb.from("board_ladder_forecast").select("*").order("created_at", { ascending: false }).limit(5),
  ]);
  const failed = [projects, requests, revenue, ledger, tasks, decisions, phaseLog, ideas, budget, ladder, slotCap, ladderFc].find(r => r.error);
  if (failed) { pfFel = failed.error.message || "okänt fel"; $("pfSummary").textContent = "Kunde inte hämta portföljen. " + pfFel; return false; }
  pfFel = null;
  PF = {
    loaded: true,
    projects: projects.data || [], requests: requests.data || [],
    revenue: revenue.data || [], ledger: ledger.data || [],
    tasks: tasks.data || [], decisions: decisions.data || [],
    phaseLog: phaseLog.data || [], ideas: ideas.data || [],
    budget: (budget.data && budget.data[0]) || null,
    ladder: (ladder.data && ladder.data[0]) || null,
    slotCap: typeof slotCap.data === "number" ? slotCap.data : 3,
    ladderForecast: (ladderFc.data && ladderFc.data[0]) || null,
  };
  renderSummary(); renderQueue(); renderProjects(); renderFunnel(); renderAccuracy();
  return true;
}

function projectEconomy(id) {
  const m = MONTH_START();
  const rev = PF.revenue.filter(r => r.project_id === id);
  const sum = (rows, f) => rows.reduce((a, r) => a + Number(r.amount_sek || 0), 0);
  const inMonth = (r) => new Date(r.occurred_on || r.created_at) >= m;
  const costRows = PF.tasks.filter(t => t.board_project_id === id);
  const buys = PF.ledger.filter(l => l.project_id === id && ["godkänd", "bokförd"].includes(l.status));
  return {
    verifieradTotal: sum(rev.filter(r => r.kind === "verifierad")),
    verifieradManad: sum(rev.filter(r => r.kind === "verifierad" && inMonth(r))),
    antagenTotal: sum(rev.filter(r => r.kind === "antagen")),
    kostnadTotal: costRows.reduce((a, t) => a + Number(t.cost_sek || 0), 0) + sum(buys),
    kostnadManad: costRows.filter(t => new Date(t.created_at) >= m).reduce((a, t) => a + Number(t.cost_sek || 0), 0)
      + sum(buys.filter(inMonth)),
  };
}

// What this project puts into the ladder THIS month: verified revenue
// minus what is not ours, minus the cost it caused.
function ladderContribution(id) {
  const m = MONTH_START();
  const rev = PF.revenue.filter(r => r.project_id === id && r.kind === "verifierad"
    && new Date(r.occurred_on || r.created_at) >= m);
  const gross = rev.reduce((a, r) => a + Number(r.amount_sek || 0), 0);
  const notOurs = rev.reduce((a, r) => a + Number(r.fees_sek || 0) + Number(r.vat_sek || 0), 0);
  const e = projectEconomy(id);
  return gross - notOurs - e.kostnadManad;
}

function renderLadder() {
  const l = PF.ladder;
  if (!l) return "";
  const steps = [1, 2, 3, 4];
  const step = Number(l.step);
  const next = Number(l.next_step);
  const hasStep = steps.includes(step);
  const hasNext = steps.includes(next);
  const net = l.net_this_month == null ? NaN : Number(l.net_this_month);
  const fc = PF.ladderForecast;
  const threshold = Number(l.next_threshold);
  const distance = l.distance_sek == null ? NaN : Number(l.distance_sek);
  const nextText = next === 1 ? "Nästa steg: <b>första verifierade kronan</b> — klockan startar när betalkontot är inkopplat."
    : hasNext && Number.isFinite(threshold) && threshold > 0 && Number.isFinite(distance) && distance >= 0
      ? `Kvar till steg ${next}: <b>${kr(distance)}</b> (tröskel ${kr(threshold)}/mån)` : "";
  const quarter = step >= 5 ? "Styrelsen får föreslå kvartalsmål. Ägaren godkänner."
    : next === 5 ? "Board OS-steg 5 gäller styrelsens rätt att föreslå kvartalsmål." : "";
  return `<div style="border:1px solid var(--border); border-radius:10px; padding:12px; margin-bottom:14px">
    <div class="row" style="justify-content:space-between; align-items:baseline; flex-wrap:wrap">
      <div><b style="font-size:16px">Äldre portföljmått</b>
        ${hasStep ? `<span class="muted" style="font-size:12px">· steg ${step}${l.step_since ? " sedan " + esc(l.step_since) : ""}</span>` : l.step === 0 ? '<span class="muted" style="font-size:12px">(inget steg nått än)</span>' : ""}</div>
      <div class="muted" style="font-size:13px">Verifierad nettovinst denna månad: <b>${Number.isFinite(net) ? kr(net) : "okänt"}</b> <span title="Moms och avgifter dras först när Stripe är inkopplat">(före momsjustering)</span></div>
    </div>
    ${nextText ? `<div style="font-size:13px; margin-top:6px">${nextText}</div>` : ""}
    ${hasNext && l.unlocks ? `<div class="muted" style="font-size:13px; margin-top:2px">Låser upp: ${esc(l.unlocks)}</div>` : ""}
    ${quarter ? `<div class="muted" style="font-size:13px; margin-top:2px">${quarter}</div>` : ""}
    ${fc && steps.includes(Number(fc.target_step)) ? `<div class="muted" style="font-size:13px; margin-top:4px">Äldre prognos: steg ${Number(fc.target_step)}${fc.eta_month ? " till " + esc(fc.eta_month) : ""}${fc.carrying ? " · bärs av " + esc(fc.carrying) : ""}${fc.expected_cost_sek != null ? " · kostnad " + kr(fc.expected_cost_sek) : ""}</div>` : ""}
    ${hasStep && step > 1 && l.below_since ? `<div style="color:var(--warn); font-size:13px; margin-top:4px">⚠ Historiskt mått under steget sedan ${esc(l.below_since)} — en månad till och nivån ändras.</div>` : ""}
    <div class="muted" style="font-size:12px; margin-top:6px">Board OS-stegen gäller styrelsens förslag. Mandat och budget ändras bara av dig.</div>
  </div>`;
}

function renderSummary() {
  const el = $("pfSummary");
  const active = PF.projects.filter(p => p.status === "aktiv").length;
  let vT = 0, aT = 0, cT = 0;
  PF.projects.forEach(p => { const e = projectEconomy(p.id); vT += e.verifieradTotal; aT += e.antagenTotal; cT += e.kostnadTotal; });
  const b = PF.budget;
  if(typeof renderDeliveryProgress==='function')renderDeliveryProgress();
  $('overviewBudget').textContent=b && b.cap_sek != null ? kr(b.total_sek)+' / '+kr(b.cap_sek)+' · hela Zeus' : 'Budgetdata saknas';
  updateCommandOverview();
  const used = b ? Number(b.total_sek || 0) : 0;
  const cap = b && b.cap_sek != null && Number.isFinite(Number(b.cap_sek)) ? Number(b.cap_sek) : null;
  const pct = cap === null ? 0 : cap > 0 ? Math.min(100, Math.round(100 * used / cap)) : 100;
  const net = vT - cT;
  const slotCap = PF.slotCap || 3;
  el.innerHTML = `
    <div class="row" style="gap:18px; flex-wrap:wrap; align-items:flex-start">
      <div><div class="muted" style="font-size:12px">Verifierad intäkt</div><b style="font-size:18px">${kr(vT)}</b>
        <div class="muted" style="font-size:12px">antagen: ${kr(aT)} (räknas inte)</div></div>
      <div><div class="muted" style="font-size:12px">Kostnad</div><b style="font-size:18px">${kr(cT)}</b></div>
      <div><div class="muted" style="font-size:12px">Netto</div><b style="font-size:18px; color:${net >= 0 ? "var(--ok)" : "var(--bad)"}">${kr(net)}</b></div>
      <div><div class="muted" style="font-size:12px">Aktiva projekt</div><b style="font-size:18px">${active} / ${slotCap}</b>
        <div class="muted" style="font-size:12px">${slotCap < 10 ? `${10 - slotCap} platser låsta — en öppnas per projekt med första verifierade intäkten` : "alla 10 platser öppna"}</div></div>
    </div>
    <div style="margin-top:12px">
      <div class="muted" style="font-size:12px">Budget hela Zeus denna månad: ${cap === null ? "Budgetdata saknas" : `${kr(used)} av ${kr(cap)}`}${b && b.blocked ? " — <b style='color:var(--bad)'>TAKET NÅTT, allt stoppat till nästa månad</b>" : ""}</div>
      <div style="height:8px; background:var(--background); border:1px solid var(--border); border-radius:99px; margin-top:4px; overflow:hidden">
        <div style="height:100%; width:${pct}%; background:${pct >= 100 ? "var(--bad)" : pct >= 75 ? "var(--warn)" : "var(--primary)"}"></div>
      </div>
      ${b ? `<div class="muted" style="font-size:12px; margin-top:3px">API-kostnad ${kr(b.api_sek)} · godkända köp ${kr(b.purchases_sek)}</div>` : ""}
    </div>` + (PF.ladder ? `<details class="legacy-history"><summary>Historik · äldre portföljmått</summary>${renderLadder()}</details>` : "");
}

// Sorted by urgency first (a deadline you can still act on), then value.
function queueRank(r) {
  const d = r.deadline ? daysBetween(new Date(), new Date(r.deadline + "T23:59:59")) : 999;
  return [d, -(Number(r.value_sek) || 0)];
}

function renderQueue() {
  if (typeof renderNastaAtgarder === 'function') setTimeout(renderNastaAtgarder, 0);
  const el = $("pfQueue");
  const open = PF.requests.filter(r => r.status === "öppen" || r.status === "frågad");
  if (!open.length) { el.innerHTML = `<span class="muted">Inga projektbeslut väntar just nu.</span>`; return; }
  open.sort((a, b) => { const [d1, v1] = queueRank(a), [d2, v2] = queueRank(b); return d1 - d2 || v1 - v2; });
  notifyNewRequests(open);
  const byId = Object.fromEntries(PF.projects.map(p => [p.id, p]));
  el.innerHTML = open.map(r => {
    const proj = r.project_id ? byId[r.project_id] : null;
    const overdue = r.deadline && daysBetween(new Date(), new Date(r.deadline + "T23:59:59")) < 0;
    const kindChip = r.kind === "stöd"
      ? `<span class="chip st-waiting_approval">STÖD — behöver något från dig</span>`
      : `<span class="chip st-pending">BESLUT — du måste välja</span>`;
    const led = r.ledger_id ? PF.ledger.find(l => l.id === r.ledger_id) : null;
    return `<div class="card" style="margin:0 0 10px; background:var(--background); ${overdue ? "border-color:var(--bad)" : ""}">
      <div class="row" style="justify-content:space-between; align-items:flex-start; gap:10px">
        <div style="min-width:0">
          ${kindChip} ${proj ? `<span class="muted" style="font-size:12px">${esc(proj.name)}</span>` : ""}
          <div style="margin-top:4px"><b>${esc(r.title)}</b></div>
        </div>
        <div style="flex:0 0 auto; text-align:right">
          ${r.deadline ? `<span class="muted" style="font-size:12px; ${overdue ? "color:var(--bad)" : ""}">${overdue ? "FÖRSENAD sedan " : "senast "}${esc(r.deadline)}</span>` : ""}
          ${r.value_sek != null ? `<div class="muted" style="font-size:12px">värde ${kr(r.value_sek)}</div>` : ""}
        </div>
      </div>
      ${r.recommendation ? `<div style="margin-top:6px; font-size:14px"><b>${r.kind === "stöd" ? "Så här gör du:" : "Styrelsen rekommenderar:"}</b>
        <div style="white-space:pre-wrap; margin-top:4px">${esc(r.recommendation)}</div></div>` : ""}
      ${r.motivation ? `<div class="muted" style="margin-top:4px; font-size:13px; white-space:pre-wrap">${esc(r.motivation)}</div>` : ""}
      ${led ? `<div class="muted" style="margin-top:4px; font-size:13px">Utgift: ${kr(led.amount_sek)}${led.vendor ? " · " + esc(led.vendor) : ""} — <b>föreslagen, inte betald</b></div>` : ""}
      <div style="margin-top:6px; font-size:13px; white-space:pre-wrap">⏳ <b>Om du inte svarar:</b> ${esc(r.consequence || "—")}</div>
      ${r.status === "frågad" ? `<div class="muted" style="margin-top:4px; font-size:13px">Du har skickat en fråga till styrelsen — svaret kommer i nästa cykel.</div>` : ""}
      <div class="row" style="margin-top:8px; flex-wrap:wrap">
        <button data-reqok="${r.id}" class="primary">Godkänn</button>
        <button data-reqno="${r.id}">Avslå</button>
        <button data-reqask="${r.id}">Be om förtydligande</button>
      </div>
    </div>`;
  }).join("");

  const answer = async (id, status, note) => {
    const patch = { status, answered_at: new Date().toISOString() };
    if (note !== undefined) patch.answer = note;
    const { error } = await sb.from("board_requests").update(patch).eq("id", id);
    if (error) { toast("Fel: " + error.message); return; }
    // Approving a proposed purchase is what actually books it — and the
    // ledger's own cap decides whether it fits this month.
    const req = PF.requests.find(x => x.id === id);
    if (status === "godkänd" && req && req.ledger_id) {
      const { error: lerr } = await sb.from("board_ledger")
        .update({ status: "godkänd", decided_at: new Date().toISOString() })
        .eq("id", req.ledger_id);
      if (lerr) toast("Godkänt, men liggaren nekade: " + lerr.message);
    }
    if (status === "avslagen" && req && req.ledger_id) {
      await sb.from("board_ledger").update({ status: "nekad", decided_at: new Date().toISOString() }).eq("id", req.ledger_id);
    }
    if (req && req.project_id) {
      const stillOpen = PF.requests.some(x => x.project_id === req.project_id && x.id !== id && x.status === "öppen");
      if (!stillOpen) await sb.from("board_projects").update({ waiting_on_owner: false }).eq("id", req.project_id);
    }
    toast(status === "godkänd" ? "Godkänt." : status === "avslagen" ? "Avslaget." : "Frågan skickad till styrelsen.");
    loadPortfolio();
  };
  el.querySelectorAll("button[data-reqok]").forEach(b => b.onclick = () => answer(b.dataset.reqok, "godkänd"));
  el.querySelectorAll("button[data-reqno]").forEach(b => b.onclick = () => {
    const why = prompt("Varför avslår du? (hjälper styrelsen kalibrera)") || "";
    answer(b.dataset.reqno, "avslagen", why);
  });
  el.querySelectorAll("button[data-reqask]").forEach(b => b.onclick = () => {
    const q = (prompt("Vad vill du veta innan du bestämmer dig?") || "").trim();
    if (!q) return;
    answer(b.dataset.reqask, "frågad", q);
  });
}

// Browser notification when something new lands in the queue. Honest
// limitation: this only fires while the admin is open on the device.
// A push to a closed phone needs a channel the owner has not set up.
function notifyNewRequests(open) {
  try {
    const seen = new Set(JSON.parse(localStorage.getItem("pf_seen_requests") || "[]"));
    const fresh = open.filter(r => !seen.has(r.id));
    if (fresh.length && "Notification" in window && Notification.permission === "granted") {
      const overdue = open.filter(r => r.deadline && daysBetween(new Date(), new Date(r.deadline + "T23:59:59")) < 0);
      new Notification(`Zeus: ${fresh.length} nytt i beslutskön`, {
        body: fresh[0].title + (overdue.length ? ` · ${overdue.length} försenade` : ""),
      });
    }
    localStorage.setItem("pf_seen_requests", JSON.stringify(open.map(r => r.id)));
  } catch (e) { /* private mode / blocked storage — the badge still shows */ }
}

function latestDecision(pid) {
  return PF.decisions.find(d => d.project_id === pid) || null;
}

function renderProjects() {
  const el = $("pfProjects");
  if (!PF.projects.length) {
    el.innerHTML = `<div class="ux-tomt"><h4>Inga projekt ännu</h4><p>Ett projekt skapas först när du godkänner en idé med budget och mandat. Då ritar Zeus också projektets systemkarta: vad som redan finns, vad som saknas och vad som behöver göras.</p><ol class="ux-tomt-steg"><li>Lämna eller ladda upp en idé</li><li>Expertgranskningar, Domaren och Styrelsen bedömer</li><li>Du godkänner en version med budget och mandat</li><li>Projektet och systemkartan visas här</li></ol><a class="button-link primary-link" href="#ideas">Gå till Idéer</a></div>`;
    return;
  }
  const order = { aktiv: 0, pausad: 1, dödad: 2 };
  const sorted = [...PF.projects].sort((a, b) => (order[a.status] - order[b.status]) || a.name.localeCompare(b.name, "sv"));
  const historyOpen=el.querySelector('details[data-project-history]')?.open;
  const projectCard=p => {
    const e = projectEconomy(p.id);
    const light = trafficLight(p);
    const dec = latestDecision(p.id);
    const days = daysBetween(new Date(p.phase_since), new Date());
    const net = e.verifieradTotal - e.kostnadTotal;
    return `<div class="card" style="margin:0 0 10px; background:var(--background); ${p.waiting_on_owner ? "border-color:var(--primary)" : ""}">
      <div class="row" style="justify-content:space-between; align-items:flex-start; gap:10px">
        <div style="min-width:0">
          <b>${esc(p.name)}</b>
          ${p.waiting_on_owner ? `<span class="chip st-waiting_approval">väntar på dig</span>` : ""}
          <div class="muted recent-result-preview" style="font-size:13px; margin-top:2px">${esc(p.thesis || "Projektbeskrivning saknas.")}</div>
        </div>
        <button data-proj="${p.id}" style="flex:0 0 auto; font-size:13px">Öppna</button>
      </div>
      <div class="muted" style="font-size:13px; margin-top:6px">
        <b>${esc(p.phase)}</b> i ${days} ${days === 1 ? "dag" : "dagar"} · ${light.dot} ${esc(light.text)}
      </div>
      <div class="muted" style="font-size:13px; margin-top:4px">
        Kostnad ${kr(e.kostnadManad)} i mån / ${kr(e.kostnadTotal)} totalt ·
        Intäkt ${kr(e.verifieradManad)} i mån / ${kr(e.verifieradTotal)} totalt (VERIFIERAD)
        ${e.antagenTotal ? ` · antagen ${kr(e.antagenTotal)}` : ""} ·
        Netto <b style="color:${net >= 0 ? "var(--ok)" : "var(--bad)"}">${kr(net)}</b>
      </div>
      <details><summary>Mål och tidigare beslut</summary><div class="muted" style="font-size:13px">Historiskt bidrag till trappan denna månad: <b>${kr(ladderContribution(p.id))}</b></div>
      ${p.goal_metric ? `<div style="font-size:13px; margin-top:4px"><b>Mål:</b> ${esc(p.goal_metric)}${p.goal_deadline ? ` (${esc(p.goal_deadline)})` : ""}</div>` : ""}
      ${p.stop_criteria ? `<div class="muted" style="font-size:13px"><b>Stoppkriterium:</b> ${esc(p.stop_criteria)}</div>` : ""}
      ${p.keep_alive_reason ? `<div style="font-size:13px; margin-top:4px; color:var(--warn)">⚠ Lever vidare trots missat mål: ${esc(p.keep_alive_reason)}</div>` : ""}
      ${dec ? `<div class="muted" style="font-size:13px; margin-top:4px"><b>Senaste styrelsebeslut:</b> ${esc(dec.decision)}${dec.chairman ? " — " + esc(dec.chairman.slice(0, 160)) : ""}</div>` : ""}
      ${p.next_action ? `<div style="font-size:13px; margin-top:4px"><b>Nästa steg:</b> ${esc(p.next_action)}</div>` : ""}
      </details>
    </div>`;
  };
  const activeProjects=sorted.filter(p=>p.status==='aktiv'||p.status==='pausad');
  el.innerHTML=activeProjects.map(projectCard).join('')||'<p class="muted">Inga aktiva projekt.</p>';
  el.querySelectorAll("button[data-proj]").forEach(b => b.onclick = () => openProject(b.dataset.proj));
}

function renderFunnel() {
  const el = $("pfFunnel");
  const ideas = PF.ideas.filter(i => i.status === "tratten");
  const active = PF.projects.filter(p => p.status === "aktiv").length;
  if (!ideas.length) { el.innerHTML = `<span class="muted">Tratten är tom.</span>`; return; }
  el.innerHTML = `<div class="muted" style="font-size:13px; margin-bottom:8px">${active >= 10
    ? "Alla 10 platser är upptagna — inget i tratten kan starta förrän ett projekt pausas eller dödas."
    : `${10 - active} ledig(a) plats(er). Tratten startar inget själv förbi taket.`}</div>`
    + ideas.map(i => `<div style="border-top:1px solid var(--border); padding:8px 0; font-size:13px">
      <b>${esc(i.name)}</b> ${i.score != null ? `<span class="chip st-pending">${i.score}</span>` : ""}
      ${i.effort ? `<span class="muted">· effort ${esc(i.effort)}</span>` : ""}
      ${i.motivation ? `<div class="muted" style="margin-top:2px">${esc(i.motivation)}</div>` : ""}
    </div>`).join("");
}

// Did the board deserve the mandate? Forecast vs outcome, shown straight.
function renderAccuracy() {
  const el = $("pfAccuracy");
  const resolved = PF.projects.filter(p => p.status === "dödad" || ["Intäkt", "Skala"].includes(p.phase));
  const withForecast = PF.phaseLog.filter(l => l.forecast_revenue_sek != null || l.forecast_cost_sek != null);
  if (resolved.length < 3 && withForecast.length < 3) {
    el.innerHTML = `<span class="muted">För lite data för att döma styrelsen. Behövs: minst tre avgjorda projekt eller tre prognoser med utfall. Just nu ${resolved.length} avgjorda, ${withForecast.length} prognoser.</span>`;
    return;
  }
  // goals met on time
  let met = 0, missed = 0;
  PF.projects.forEach(p => {
    if (!p.goal_deadline) return;
    const reached = ["Intäkt", "Skala"].includes(p.phase);
    const past = daysBetween(new Date(), new Date(p.goal_deadline + "T23:59:59")) < 0;
    if (reached && !past) met++; else if (past && !reached) missed++;
  });
  // forecast deviation
  const devs = [];
  withForecast.forEach(l => {
    const actual = PF.revenue.filter(r => r.project_id === l.project_id && r.kind === "verifierad" && new Date(r.created_at) >= new Date(l.created_at))
      .reduce((a, r) => a + Number(r.amount_sek || 0), 0);
    const f = Number(l.forecast_revenue_sek || 0);
    if (f > 0) devs.push((actual - f) / f);
  });
  const avgDev = devs.length ? Math.round(100 * devs.reduce((a, b) => a + b, 0) / devs.length) : null;
  // seat hit rate
  const outcome = {};
  PF.projects.forEach(p => {
    if (p.status === "dödad") outcome[p.id] = "negativ";
    else if (["Intäkt", "Skala"].includes(p.phase)) outcome[p.id] = "positiv";
  });
  const seats = {};
  PF.decisions.forEach(d => {
    const o = outcome[d.project_id];
    if (!o || !d.votes) return;
    Object.entries(d.votes).forEach(([seat, vote]) => {
      const right = (o === "positiv" && ["BUILD", "CHANGE"].includes(vote)) || (o === "negativ" && ["KILL", "WAIT"].includes(vote));
      const rec = seats[seat] || (seats[seat] = { right: 0, total: 0 });
      rec.total++; if (right) rec.right++;
    });
  });
  const seatRows = Object.entries(seats).sort((a, b) => (b[1].right / b[1].total) - (a[1].right / a[1].total));
  el.innerHTML = `
    <div style="font-size:13px">Mål i tid: <b>${met}</b> nådda · <b>${missed}</b> missade.</div>
    <div style="font-size:13px; margin-top:4px">Intäktsprognos mot utfall: ${avgDev === null ? "<span class='muted'>ingen prognos med utfall än</span>" : `<b style="color:${avgDev < -25 ? "var(--bad)" : "var(--text)"}">${avgDev > 0 ? "+" : ""}${avgDev} %</b> i snitt (negativt = styrelsen lovade för mycket)`}</div>
    ${seatRows.length ? `<div style="margin-top:8px; font-size:13px"><b>Platser som oftast hade rätt</b> (heuristik: rösten mot projektets utfall)<br>${seatRows.map(([s, r]) => `${esc(s)}: ${r.right}/${r.total}`).join(" · ")}</div>` : ""}
    <div class="muted" style="font-size:12px; margin-top:8px">Underlaget är litet och heuristiskt — läs det som en riktning, inte ett betyg. Syftet är att du ska kunna avgöra om styrelsen förtjänar mer mandat.</div>`;
}

function projectValue(p, keys) {
  for (const key of keys) if (p && p[key] !== null && p[key] !== undefined && p[key] !== "") return p[key];
  return null;
}
function projectDate(value) {
  if (!value) return "–";
  const d = new Date(value); return Number.isNaN(d.getTime()) ? "–" : d.toLocaleDateString("sv-SE");
}
function projectDetailStatus(p) {
  if (p.status === "pausad") return ["Pausat", "paused"];
  if (p.status === "dödad") return ["Stoppat", "dead"];
  return ["Aktivt", "active"];
}
// Projektsidans innehåll. iFlik: visas i projektets egen flik, utan Zeus meny och tillbakaknapp.
function projectDetailHtml(id, iFlik) {
  const p = PF.projects.find(x => x.id === id);
  if (!p) return "";
  const e = projectEconomy(id), [statusLabel, statusKlass] = projectDetailStatus(p);
  const tasks = PF.tasks.filter(t => t.board_project_id === id);
  const decs = PF.decisions.filter(d => d.project_id === id);
  const spend = PF.ledger.filter(l => l.project_id === id && ["godkänd", "bokförd"].includes(l.status));
  const buildBudget = projectValue(p, ["budget_sek", "bygge_budget_sek", "mandat_budget_sek"]);
  const toolSpend = spend.reduce((sum, row) => sum + Number(row.amount_sek || 0), 0);
  const toolBudget = projectValue(p, ["verktyg_budget_sek", "tools_budget_sek"]);
  const buildPct = buildBudget ? Math.min(100, Math.round((e.kostnadTotal / Number(buildBudget)) * 100)) : 0;
  const toolPct = toolBudget ? Math.min(100, Math.round((toolSpend / Number(toolBudget)) * 100)) : 0;
  const timeline = [
    ...tasks.map(t => ({ date: t.created_at, title: t.status === "completed" ? "Uppdrag slutfört" : "Uppdrag registrerat", text: t.goal || "Uppdrag utan beskrivning" })),
    ...decs.map(d => ({ date: d.created_at, title: "Beslut från Styrelsen", text: d.decision || "Beslut utan text" })),
    ...spend.map(s => ({ date: s.created_at, title: "Kostnad registrerad", text: `${kr(s.amount_sek)} · ${s.purpose || "Syfte saknas"}` })),
  ].sort((a, b) => new Date(b.date || 0) - new Date(a.date || 0));
  const stop = p.stop_criteria || "Stoppkriterium saknas i projektdata.";
  return `<div class="project-v2-shell${iFlik ? " i-flik" : ""}">${iFlik ? "" : `<nav class="project-v2-nav" aria-label="Kommandobryggan"><div class="project-v2-brand">Zeus</div><a href="#overview">Översikt</a><a href="#ideas">Idéer att godkänna</a><a href="#projects" aria-current="page" class="active">Projekt</a><a href="#pengar">Budget</a><a href="#system">Nycklar</a><a href="#operations">Drift</a></nav>`}<main class="project-v2-main">
    <div class="project-detail-top"><div class="project-detail-title"><div><span class="project-status status-${statusKlass}">${esc(statusLabel)}</span><p>Godkänt av Tobias · mot Styrelsens version ${esc(projectValue(p, ["board_version", "version"]) || "1")}</p><h2>${esc(p.name || "Projekt")}</h2></div></div><div class="project-detail-actions">${iFlik ? "" : `<button type="button" data-project-back>← Alla projekt</button>`}<button type="button" disabled>Pausa</button><button type="button" class="danger" disabled>Nödstopp</button></div></div>
    <div class="project-metrics">
      <article class="project-metric"><h3>Bygge</h3><strong>${buildBudget ? `${kr(e.kostnadTotal)} av ${kr(buildBudget)}` : `${kr(e.kostnadTotal)} av –`}</strong><div class="metric-bar"><span style="width:${buildPct}%"></span></div><p>${buildBudget ? `${buildPct}% av godkänd byggebudget` : "Ingen byggebudget registrerad"}</p></article>
      <article class="project-metric"><h3>Verktyg</h3><strong>${toolBudget ? `${kr(toolSpend)} av ${kr(toolBudget)}` : `${kr(toolSpend)} av –`}</strong><div class="metric-bar green"><span style="width:${toolPct}%"></span></div><p>${toolBudget ? `${toolPct}% av verktygsbudgeten` : "Ingen verktygsbudget registrerad"}</p></article>
      <article class="project-metric"><h3>Annonser</h3><strong>Ej i mandatet</strong><p>Kräver ett nytt godkännande</p></article>
      <article class="project-metric"><h3>Verifierad intäkt</h3><strong>${kr(e.verifieradTotal)}</strong><p>Från registrerade intäkter · tillhör Tobias</p></article>
    </div>
    <div class="project-detail-grid"><section class="project-panel"><h3>Vad Zeus har gjort</h3><div class="project-timeline">${timeline.length ? timeline.map(item => `<div class="project-event"><span class="project-event-dot"></span><div><strong>${esc(item.title)}</strong><p>${esc(item.text)}</p><time>${projectDate(item.date)}</time></div></div>`).join("") : `<div class="project-empty">Inga aktiviteter registrerade ännu.</div>`}</div></section>
      <aside><section class="project-panel"><h3>Mandat</h3><div class="mandate-list"><div class="mandate-row"><span>Publicera</span><span class="mandate-state no">Kräver godkännande</span></div><div class="mandate-row"><span>Organiskt</span><span class="mandate-state yes">Tillåtet inom projektet</span></div><div class="mandate-row"><span>Annonser</span><span class="mandate-state no">Ej i mandatet</span></div><div class="mandate-row"><span>Sälja</span><span class="mandate-state no">Kräver godkännande</span></div></div></section><section class="weekly-report"><h3>Veckorapport</h3><p><b>Stoppkriterium:</b> ${esc(stop)}</p><p><b>Status:</b> ${esc(p.phase || statusLabel)} · verifierad intäkt ${kr(e.verifieradTotal)}</p><button type="button" disabled>Bekräfta Zeus förslag</button><p class="muted" style="font-size:11px;margin-bottom:0">Bekräftelseflödet kopplas när projektets RPC-kontrakt finns.</p></section></aside>
    </div></main></div>`;
}
function renderProjectDetail(id) {
  const html = projectDetailHtml(id, false);
  if (!html) return;
  $("projectDetailBody").innerHTML = html;
  $("projectDetailPage").hidden = false;
  ["card-project-v2", "card-portfolio", "card-reports"].forEach(id => $(id)?.classList.add("hidden"));
  $("projectDetailBody").querySelector("[data-project-back]").onclick = closeProjectDetail;
  window.scrollTo({ top: 0, behavior: "smooth" });
}
function closeProjectDetail() {
  $("projectDetailPage").hidden = true;
  ["card-project-v2", "card-portfolio", "card-reports"].forEach(id => $(id)?.classList.remove("hidden"));
}
// Varje projekt öppnas i en egen projektflik (22-projektflikar.js), skild från Zeus vyer.
async function openProject(id) {
  if (!PF.projects.some(x => x.id === id)) return;
  location.hash = "#projekt/" + id;
}
$("projClose").onclick = () => $("projModal").classList.add("hidden");
$("projModal").onclick = (e) => { if (e.target === $("projModal")) $("projModal").classList.add("hidden"); };

