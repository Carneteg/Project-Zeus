// ---------- Compact recent results ----------
function recentTaskTitle(goal){
  const text=String(goal||'').trim();
  const project=text.match(/(?:projektet|projekt)\s+["“]([^"”]+)["”]/i);
  const type=/\bRESEARCH\b/i.test(text)?'Research':null;
  const title=project?project[1]+(type?' · '+type:''):text.replace(/^\[[^\]]+\]\s*/,'').split(/\n/)[0]||'Uppdrag';
  const chars=Array.from(title);
  return chars.length>90?chars.slice(0,89).join('')+'…':title;
}
// UX-granskningen: läsbara uppdragstitlar ("AgentSync – Styrelsens bedömning") från
// markörer, roll och idéernas metadata. UUID, prompt och SHA ligger under Tekniska detaljer.
function taskIdea(t){
  if(typeof ideaRows==='undefined'||!Array.isArray(ideaRows))return null;
  return ideaRows.find(r=>r.board_uppdrag_id===t.id||(Array.isArray(r.rond_uppdrag)&&r.rond_uppdrag.some(u=>u&&u.id===t.id)))||null;
}
function taskTitle(t){
  const goal=String(t.goal||''),ide=taskIdea(t),namn=ide?ide.titel:null;
  const roll=t.rad_roll||(/\[RÅD-BOARD\]|\[STYRELSE\]/.test(goal)||(ide&&ide.board_uppdrag_id===t.id)?'board':null);
  const del={board:'Styrelsens bedömning',domare:'Domarens sammanfattning',expert:'Expertgranskning'}[roll];
  if(del)return (namn||'Idé')+' – '+del;
  if(/\[IDÉUNDERLAG\]/.test(goal)){const id=(goal.match(/\[IDÉUNDERLAG\]\s+([0-9a-f-]{36})/)||[])[1];const u=id&&typeof ideaUploadRows!=='undefined'?ideaUploadRows.find(x=>x.underlag_id===id):null;return 'Filanalys – '+(u?u.filnamn:'underlag');}
  if(/\[SYSTEMKARTA\]/.test(goal))return 'Systemkarta – projekt';
  if(/\[UTSKICK\]/.test(goal))return 'Utskick – '+recentTaskTitle(goal.replace(/\[[^\]]+\]\s*/g,''));
  return recentTaskTitle(goal.replace(/^(\[[^\]]+\]\s*)+/,''));
}
const TASK_LAGE={pending:'koad',claimed:'kors',running:'kors',waiting_approval:'vantar_dig',completed:'klar',failed:'blockerad',done_test:'klar'};
function taskSek(v){return v==null?'Kostnad saknas':Number(v).toLocaleString('sv-SE',{minimumFractionDigits:2,maximumFractionDigits:2})+' kr';}
function taskDatum(v){if(!v)return 'okänt datum';const d=new Date(v);return isNaN(d)?'okänt datum':d.toLocaleString('sv-SE',{dateStyle:'medium',timeStyle:'short'});}
function renderRecentResults(tasks,expanded=new Set()){
  if(!tasks.length)return 'Inga avslutade uppdrag bland de senaste 50. <a href="#card-tasks">Visa uppdragen</a>';
  const labels={completed:'Klart',failed:'Fastnat',aborted:'Avbrutet',cancelled:'Avbrutet'};
  return '<div class="recent-results">'+tasks.map(t=>{
    const result=String(t.result||t.error||'Inget resultat registrerat');
    const preview=t.status==='failed'?'Körningen misslyckades. Visa detaljer för felmeddelandet.':result;
    const status=labels[t.status]||'Okänd status';
    return '<article class="recent-result"><div class="recent-result-head"><b>'+esc(taskTitle(t))+'</b><span class="chip '+(t.status==='completed'?'ok':t.status==='failed'?'bad':'')+'">'+esc(status)+'</span></div><p class="recent-result-preview">'+esc(preview)+'</p><details data-task-id="'+esc(t.id)+'"'+(expanded.has(String(t.id))?' open':'')+'><summary>Tekniska detaljer</summary><div class="recent-result-detail"><h4>Uppdrag</h4><p>'+esc(t.goal)+'</p><h4>Resultat / fel</h4><p>'+esc(result)+'</p></div></details></article>';
  }).join('')+'</div>';
}
// Tre statusvärden (Klart, Pågår, Behöver dig) plus undantaget Fastnat; detaljen står inom parentes (slice 6).
function taskStatusLabel(status){return ({pending:'Pågår (i kö)',claimed:'Pågår (startar)',running:'Pågår',waiting_approval:'Behöver dig',completed:'Klart',failed:'Fastnat',aborted:'Avbrutet',cancelled:'Avbrutet',done_test:'Klart (test)'})[status]||'Okänd status';}
function renderTaskCards(tasks,expanded=new Set()){
  if(!tasks.length)return '<p class="muted">Inga uppdrag matchar filtret eller sökningen.</p>';
  return '<div class="task-cards">'+tasks.map(t=>{
    const cancelable=['pending','claimed','running','waiting_approval'].includes(t.status);
    const fel=t.status==='failed';
    const preview=fel?'Körningen misslyckades'+(t.i_felko?' och har fastnat (se Kör).':'.')+' Felmeddelandet finns under Tekniska detaljer.':String(t.result||(cancelable?'Arbete återstår.':'Inget resultat registrerat.'));
    const kort=Array.from(preview);const visa=kort.length>220?kort.slice(0,219).join('')+'…':preview;
    return '<article class="task-card" data-task-status="'+esc(t.status)+'"><div class="recent-result-head"><b>'+esc(taskTitle(t))+'</b>'+uxChip(TASK_LAGE[t.status]||'okand',taskStatusLabel(t.status))+'</div><p class="recent-result-preview">'+esc(visa)+'</p><p class="ux-diskret">'+esc(taskDatum(t.created_at))+' · '+esc(taskSek(t.cost_sek))+'</p><div class="task-actions"><button data-detail="'+esc(t.id)+'" data-goal="'+esc(t.goal)+'">Följ arbetet</button>'+(cancelable?'<button data-cancel="'+esc(t.id)+'" class="danger">Avbryt</button>':'')+'</div><details data-task-id="'+esc(t.id)+'"'+(expanded.has(String(t.id))?' open':'')+'><summary>Tekniska detaljer</summary><dl class="ux-teknik"><dt>Uppdrags-id</dt><dd><code>'+esc(t.id)+'</code></dd><dt>Instruktion till agenten</dt><dd class="full-text">'+esc(t.goal)+'</dd><dt>'+(fel?'Fel':'Resultat')+'</dt><dd class="full-text">'+esc(t.result||t.error||'–')+'</dd></dl></details></article>';
  }).join('')+'</div>';
}
// ---------- End compact recent results ----------

let taskRader=null; // senaste hämtningen, för Uppdragsvyns nyckeltal (26-uppdrag-v2.js)
async function loadTasks() {
  const generation=bootGeneration;
  const { data, error } = await sb.from("agent_tasks")
    .select("*").order("created_at", { ascending: false }).limit(50);
  if(generation!==bootGeneration)return;
  const el = $("tasks");
  const completed=(data||[]).filter(t=>["completed","failed"].includes(t.status)).slice(0,3);
  const resultsEl=$("overviewResults");
  commandActiveTasks=error?null:(data||[]).filter(t=>['pending','claimed','running'].includes(t.status)).length;updateCommandOverview();if(typeof renderDriftSignaler==='function')renderDriftSignaler();
  const expanded=new Set([...resultsEl.querySelectorAll('details[open]')].map(d=>d.dataset.taskId));
  resultsEl.innerHTML=error?"Resultat kunde inte hämtas.":renderRecentResults(completed,expanded);
  taskRader=error?null:(data||[]);
  if (error) { el.innerHTML = `<span class="muted">${esc(error.message)}</span>`; return; }
  $("tasksmeta").textContent = `${data.filter(t=>!["aborted","cancelled"].includes(t.status)).length} bland de 50 senaste · avbrutna finns i Arkiv`;
  if (!data.length) { el.innerHTML = `<span class="muted">Inga uppdrag än.</span>`; return; }
  const filter=$("taskFilter").value||'all';
  const sok=String($("taskSearch")?.value||'').trim().toLowerCase();
  const filtered=data.filter(t=>!['aborted','cancelled'].includes(t.status)&&(filter==='all'||filter==='active'&&['pending','claimed','running'].includes(t.status)||t.status===filter)&&(!sok||(taskTitle(t)+' '+String(t.goal||'')).toLowerCase().includes(sok)));
  const expandedTasks=new Set([...el.querySelectorAll('details[open]')].map(d=>d.dataset.taskId));
  el.innerHTML=renderTaskCards(filtered,expandedTasks);
  el.querySelectorAll("button[data-cancel]").forEach(b => b.onclick = async () => {
    const { error } = await sb.from("agent_tasks")
      .update({ status: "cancelled", completed_at: new Date().toISOString() }).eq("id", b.dataset.cancel);
    toast(error ? ("Fel: " + error.message) : "Uppdrag avbrutet och flyttat till Arkiv."); loadTasks();
  });
  el.querySelectorAll("button[data-detail]").forEach(b => b.onclick = () => openDetail(b.dataset.detail, b.dataset.goal));
}

// ---- Task detail: live step-by-step timeline from agent_events ----
let detailTaskId = null;
let detailTimer = null;

const EV_ICON = {
  task_started: "🚀", task_finished: "🏁", task_failed: "❌",
  approval_requested: "⏸️", approval_granted: "✅", approval_denied: "⛔",
  approval_expired: "⌛", worker_stopped: "🛑",
  agent_decision: "▸", agent_completed: "✅", agent_no_action: "…",
  agent_bad_arguments: "⚠️", agent_aborted: "🛑",
  agent_verification_failed: "↻", agent_verification_exhausted: "🚧",
  agent_result: "↳", owner_nudge: "🎯",
};

function evText(ev) {
  const d = ev.data || {};
  switch (ev.event_type) {
    case "task_started": return { t: "Startade uppdraget", pre: d.goal };
    case "agent_decision": {
      const args = d.args && Object.keys(d.args).length ? JSON.stringify(d.args, null, 2) : null;
      return { t: `Steg ${d.step ?? "?"} · ${d.action ?? "?"}`, pre: args };
    }
    case "agent_result": {
      const r = d.result || {};
      const ok = r.success === true ? "✔" : r.blocked ? "⛔" : "✖";
      let body = r.message || r.text || r.error || "";
      if (!body && Object.keys(r).length) body = JSON.stringify(r, null, 2);
      return { t: `Steg ${d.step ?? "?"} · resultat ${ok}`, pre: (body || "").slice(0, 1200) };
    }
    case "owner_nudge": return { t: "Du styrde", pre: d.text };
    case "agent_completed": return { t: "Klar", pre: d.summary };
    case "agent_no_action": return { t: `Steg ${d.step ?? "?"} · inget verktyg valdes`, pre: d.text };
    case "agent_bad_arguments": return { t: `Steg ${d.step ?? "?"} · felaktiga argument`, pre: d.error };
    case "agent_aborted": return { t: `Avbruten (steg ${d.step ?? "?"})`, pre: null };
    case "agent_verification_failed": return { t: "Verifiering underkänd — försöker igen", pre: d.feedback };
    case "agent_verification_exhausted": return { t: "Verifiering gav upp", pre: JSON.stringify(d) };
    case "approval_requested": return { t: `Väntar godkännande: ${d.action ?? ""}`, pre: d.reason };
    case "approval_granted": return { t: "Godkänt", pre: null };
    case "approval_denied": return { t: `Nekat (${d.status ?? ""})`, pre: null };
    case "approval_expired": return { t: "Godkännande gick ut", pre: null };
    case "task_finished": return { t: `Avslutat: ${d.status ?? ""}`, pre: null };
    case "task_failed": return { t: "Misslyckades", pre: d.error };
    case "worker_stopped": return { t: "Köragent stoppad", pre: null };
    default: return { t: ev.event_type, pre: Object.keys(d).length ? JSON.stringify(d) : null };
  }
}

async function renderDetail() {
  if (!detailTaskId) return;
  const { data, error } = await sb.from("agent_events")
    .select("*").eq("task_id", detailTaskId).order("created_at").limit(500);
  const el = $("detailTimeline");
  if (error) { el.innerHTML = `<span class="muted">${esc(error.message)}</span>`; return; }
  if (!data.length) { el.innerHTML = `<span class="muted">Inga händelser loggade än — uppdraget kanske inte har startat.</span>`; return; }
  LONG_TEXTS.clear();
  el.innerHTML = data.map(ev => {
    const { t, pre } = evText(ev);
    const ico = EV_ICON[ev.event_type] || "•";
    const time = new Date(ev.created_at).toLocaleTimeString();
    // A board memo or any long deliverable is a document, not a log line:
    // show the opening and hand the rest to the reader view.
    let body = pre ? `<pre>${esc(pre)}</pre>` : "";
    if (pre && pre.length > 800) {
      LONG_TEXTS.set(ev.id, { title: t, text: pre });
      body = `<pre>${esc(pre.slice(0, 700))}…</pre>
        <button data-longtext="${ev.id}" class="link" style="padding:0; margin-top:6px; font-size:13px; color:var(--primary)">Läs hela texten i läsvyn →</button>`;
    }
    return `<div class="ev">
      <div class="ev-ico">${ico}</div>
      <div class="ev-body">
        <div class="t">${esc(t)}</div>
        ${body}
      </div>
      <div class="ev-time">${esc(time)}</div>
    </div>`;
  }).join("");
  el.querySelectorAll("button[data-longtext]").forEach(b => b.onclick = () => {
    const item = LONG_TEXTS.get(b.dataset.longtext);
    if (item) openText(item.title, "Levererat av uppdraget · kopiera härifrån", item.text);
  });
}

function openDetail(taskId, goal) {
  detailTaskId = taskId;
  $("detailGoal").textContent = goal || "";
  $("detailTimeline").innerHTML = `<span class="muted">Laddar…</span>`;
  openDialog("detail");
  renderDetail();
  if (detailTimer) clearInterval(detailTimer);
  detailTimer = setInterval(renderDetail, 3000); // live-follow a running task
}

function closeDetail() {
  detailTaskId = null;
  if (detailTimer) { clearInterval(detailTimer); detailTimer = null; }
  closeDialog("detail");
}

$("detailClose").onclick = closeDetail;
$("detail").onclick = (e) => { if (e.target === $("detail")) closeDetail(); };

sb.auth.onAuthStateChange((event, session) => { if (authEventNeedsBoot(event, session)) setTimeout(boot, 0); });
boot();
