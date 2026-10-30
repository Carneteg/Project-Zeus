// ---------- Accessible dialogs ----------
const dialogReturnFocus=new Map();
function openDialog(id){
 const el=$(id);dialogReturnFocus.set(id,document.activeElement);
 el.classList.remove('hidden');
 const first=el.querySelector('button:not([disabled]),a[href],input:not([disabled]),textarea:not([disabled]),select:not([disabled]),[tabindex="0"]');
 (first||el).focus();
}
function closeDialog(id){
 const el=$(id);el.classList.add('hidden');
 const previous=dialogReturnFocus.get(id);dialogReturnFocus.delete(id);
 if(previous?.isConnected&&previous.getClientRects().length)previous.focus();
}
document.addEventListener('keydown',e=>{
 const dialogs=[...document.querySelectorAll('.modal-backdrop:not(.hidden)')],el=dialogs.at(-1);
 if(!el)return;
 if(e.key==='Escape'){e.preventDefault();if(el.id==='detail')closeDetail();else closeDialog(el.id);return;}
 if(e.key!=='Tab')return;
 const focusable=[...el.querySelectorAll('button:not([disabled]),a[href],input:not([disabled]),textarea:not([disabled]),select:not([disabled]),[tabindex="0"]')].filter(n=>n.getClientRects().length);
 const first=focusable[0],last=focusable.at(-1);
 if(!first){e.preventDefault();el.focus();return;}
 if(e.shiftKey&&(document.activeElement===first||!el.contains(document.activeElement))){e.preventDefault();last.focus();}
 else if(!e.shiftKey&&(document.activeElement===last||!el.contains(document.activeElement))){e.preventDefault();first.focus();}
});
// ---------- End accessible dialogs ----------

// Full text of long timeline entries, keyed by event id (kept out of the
// DOM so nothing has to survive HTML escaping).
const LONG_TEXTS = new Map();

// Reuse the report reader for any long text, e.g. a board memo.
function openText(title, meta, body) {
  $("reportTitle").textContent = title;
  $("reportMeta").textContent = meta || "";
  $("reportBody").textContent = body;
  openDialog("reportModal");
}

$("reportClose").onclick = () => closeDialog("reportModal");
$("reportModal").onclick = (e) => { if (e.target === $("reportModal")) closeDialog("reportModal"); };

// ---- Skills (mastermind approval) ----
async function loadSchedules() {
  const generation=bootGeneration;
  const { data, error } = await sb.from("agent_schedules").select("*").order("run_at");
  if(generation!==bootGeneration)return;
  const el = $("schedules");
  renderNextSchedule(data,error);
  if (error) { el.innerHTML = `<span class="muted">${esc(error.message)}</span>`; return; }
  if (!data.length) { el.innerHTML = `<span class="muted">Inga scheman än.</span>`; return; }
  const DOW = ["söndagar","måndagar","tisdagar","onsdagar","torsdagar","fredagar","lördagar"];
  const scheduleRows=data.slice().sort((a,b)=>Number(b.enabled)-Number(a.enabled));
  const renderSchedule=s => `
    <div class="row" style="justify-content:space-between; padding:6px 0; border-bottom:1px solid var(--border)">
      <div style="min-width:0">
        <b>${esc(s.name)}</b>
        <span class="muted"> · ${esc(String(s.run_at).slice(0,5))} ${s.run_dom != null ? "den " + esc(String(s.run_dom)) + ":e varje månad" : s.run_dow == null ? "varje dag" : esc(DOW[s.run_dow] || "?")}</span><br>
        <span class="switch ${s.enabled?"on":"off"}">${s.enabled?"PÅ":"PAUSAD"}</span>
        <span class="muted" style="font-size:12px">${s.last_run_on ? " · senast köad " + esc(s.last_run_on) : " · aldrig körd än"}</span>
      </div>
      <div class="row" style="gap:6px; flex:0 0 auto">
        <button data-schtoggle="${s.id}" data-enabled="${s.enabled}">${s.enabled?"Pausa":"Aktivera"}</button>
        
      </div>
    </div>`;
  const pausedOpen=el.querySelector('details[data-paused]')?.open;
  el.innerHTML=scheduleRows.filter(s=>s.enabled).map(renderSchedule).join('')||'<p class="muted">Inga aktiva scheman.</p>';
  const paused=scheduleRows.filter(s=>!s.enabled);
  if(paused.length)el.innerHTML+='<details data-paused'+(pausedOpen?' open':'')+'><summary>Pausade scheman ('+paused.length+')</summary>'+paused.map(renderSchedule).join('')+'</details>';
  el.querySelectorAll("button[data-schtoggle]").forEach(b => b.onclick = async () => {
    const enable = b.dataset.enabled !== "true";
    const { error } = await sb.from("agent_schedules").update({ enabled: enable }).eq("id", b.dataset.schtoggle);
    toast(error ? ("Fel: " + error.message) : (enable ? "Schema aktiverat." : "Schema pausat."));
    loadSchedules();
  });
  el.querySelectorAll("button[data-schdel]").forEach(b => b.onclick = async () => {
    if (!confirm("Ta bort schemat permanent?")) return;
    const { error } = await sb.from("agent_schedules").delete().eq("id", b.dataset.schdel);
    toast(error ? ("Fel: " + error.message) : "Schema borttaget.");
    loadSchedules();
  });
}

$("schCreate").onclick = async () => {
  const name = $("schName").value.trim();
  const time = $("schTime").value.trim();
  const goal = $("schGoal").value.trim();
  if (!name || !goal) { toast("Namn och uppdrag krävs."); return; }
  if (!/^([01]?\d|2[0-3]):[0-5]\d$/.test(time)) { toast("Tid måste vara HH:MM."); return; }
  const dowRaw = $("schDow").value;
  const run_dow = dowRaw === "" ? null : parseInt(dowRaw, 10);
  const { error } = await sb.from("agent_schedules").insert({ name, goal, enabled: false, run_at: time, run_dow, workspace_id: await zeusWorkspaceId() });
  if (error) { toast("Fel: " + error.message); return; }
  $("schName").value = ""; $("schGoal").value = "";
  toast("Schema skapat och pausat. Aktivera först efter att du granskat uppdraget."); loadSchedules();
};

// En avstängd köragent som inte är molnet är en rest (ersatt PC-worker, pensionerad Kain,
// engångsprov). Den visas hopfälld och utan startknapp: ett klick skulle annars väcka en andra
// exekverare. Molnet visas alltid med sin nödstoppsknapp.
function koragentPension(w) {
  if (!w || w.enabled || w.name === "zeus-cloud") return null;
  const version = String(w.version || "");
  if (/^retired-/.test(version)) return "Pensionerad (" + version.replace(/^retired-/, "migration ") + ")";
  if (/canary|selftest/i.test(String(w.name || ""))) return "Engångsprov, används inte";
  if (/-pc-/i.test(String(w.name || ""))) return "Ersatt av molnet (#312)";
  return "Avstängd, ersatt av molnet";
}

async function loadWorkers() {
  const generation=bootGeneration;
  const { data, error } = await sb.from("agent_workers").select("*").order("name");
  if(generation!==bootGeneration)return;
  const el = $("workers");
  const active=(data||[]).filter(w=>w.enabled);
  $("overviewRun").textContent=error?"Status kunde inte hämtas":!(data||[]).length?"Ingen köragent registrerad":!active.length?"Nödstopp aktiverat":active.some(w=>w.last_seen_at&&(Date.now()-new Date(w.last_seen_at).getTime())<90000)?"Köragent online":"Köragent offline";
  updateCommandOverview();if(typeof renderDriftSignaler==="function")renderDriftSignaler();
  if (error) { el.innerHTML = `<span class="muted">Åtkomst nekad eller fel: ${esc(error.message)}</span>`; return; }
  if (!data.length) { el.innerHTML = `<span class="muted">Inga köragenter registrerade än.</span>`; return; }
  const cloud = data.find(w => w.name === "zeus-cloud");
  $("cloudState").textContent = !cloud
    ? "Inte aktiverad"
    : `${cloud.enabled ? "Aktiverad" : "Stoppad"} · senaste kontakt ${cloud.last_seen_at ? new Date(cloud.last_seen_at).toLocaleString() : "saknas"} · kod ${cloud.version || "okänd"}. Se workerstatus nedan; heartbeat är inte bevis på ett slutfört uppdrag.`;
  if(typeof renderBlockers==="function")renderBlockers();
  $("updateState").textContent = data.filter(w => w.name !== "zeus-cloud").some(w => (w.capabilities || []).includes("auto_update")) ? "Automatisk kodkontroll aktiverad. Kontrollerar main var femte minut mellan uppdrag; startar om vid kompatibel uppdatering." : "Väntar på första aktiveringen. Starta om via start-worker.bat en gång efter att arbetet är klart.";
  const updateLog = await sb.from("agent_events").select("event_type,data,created_at").in("event_type", ["code_update_blocked", "code_update_applied"]).order("created_at", {ascending:false}).limit(1);
  const update = updateLog.data?.[0];
  if (update) {
    const reasons = {local_changes:"Lokala kodändringar behöver hanteras", dependencies_changed:"Nya beroenden kräver uppdatering via start-worker.bat", wrong_repository_or_branch:"Kontrollera Zeus-repo och main-gren", validation_or_git_failed:"Git-kontroll misslyckades; försöker igen"};
    $("updateState").textContent += " Senaste händelse: " + (update.event_type === "code_update_applied" ? "Uppdaterad till " + update.data.to : reasons[update.data.reason] || "Uppdateringen stoppades") + " (" + new Date(update.created_at).toLocaleString("sv-SE") + ").";
  }
  const pensionerade = data.filter(w => koragentPension(w));
  const kvar = data.filter(w => !koragentPension(w));
  el.innerHTML = kvar.map(w => {
    const last = w.last_seen_at ? new Date(w.last_seen_at) : null;
    const secs = last ? Math.round((Date.now() - last.getTime())/1000) : null;
    const alive = secs !== null && secs < 90;
    return `<div class="row" style="justify-content:space-between; padding:6px 0">
      <div>
        <b>${esc(w.name)}</b>
        <span class="muted"> · ${alive ? "🟢 online" : "⚪ offline"}${secs!==null?` (${secs}s sedan)`:""}${w.version ? ` · kod <code>${esc(w.version)}</code>` : ""}</span><br>
        <span class="switch ${w.enabled?"on":"off"}">${w.enabled?"AKTIV":"NÖDSTOPPAD"}</span>
      </div>
      <button data-worker="${w.id}" data-enabled="${w.enabled}" class="${w.enabled?"danger":"primary"}">
        ${w.enabled ? "Nödstopp: stoppa köragenten" : "Starta köragenten igen"}
      </button>
    </div>`;
  }).join("") + (pensionerade.length ? `<details class="koragent-pension" data-koragent-pension="${pensionerade.length}">
      <summary>Pensionerade köragenter (${pensionerade.length})</summary>
      <p class="muted">De kör inte och kan inte startas härifrån. Raderna ligger kvar eftersom gamla uppdrag pekar på dem.</p>
      ${pensionerade.map(w => `<div class="koragent-rest" style="padding:4px 0"><b>${esc(w.name)}</b> <span class="muted">· ${esc(koragentPension(w))}</span></div>`).join("")}
    </details>` : "");
  el.querySelectorAll("button[data-worker]").forEach(b => b.onclick = async () => {
    const enable = b.dataset.enabled !== "true";
    const { error } = await sb.from("agent_workers").update({ enabled: enable }).eq("id", b.dataset.worker);
    toast(error ? ("Fel: " + error.message) : (enable ? "Köragenten aktiverad." : "Nödstopp aktiverat."));
    loadWorkers();
  });
}

async function loadApprovals() {
  const { data, error } = await sb.from("agent_approvals")
    .select("*").eq("status", "pending").order("created_at");
  const el = $("approvals");
  if (error) { el.innerHTML = `<span class="muted">${esc(error.message)}</span>`; return; }
  if (!data.length) { el.innerHTML = `<span class="muted">Inga väntande godkännanden.</span>`; return; }
  el.innerHTML = data.map(a => `
    <div class="card" style="margin:0 0 10px; background:var(--background)">
      <div><b>${esc(a.action)}</b></div>
      <div class="muted" style="margin:6px 0">${esc(a.description)}</div>
      <div class="row">
        <button data-approve="${a.id}" class="primary">Godkänn</button>
        <button data-reject="${a.id}" class="danger">Avslå</button>
      </div>
    </div>`).join("");
  const decide = async (id, status) => {
    const { error } = await sb.from("agent_approvals")
      .update({ status, decided_at: new Date().toISOString() }).eq("id", id);
    toast(error ? ("Fel: " + error.message) : (status === "approved" ? "Godkänt." : "Avslaget."));
    loadApprovals();
  };
  el.querySelectorAll("button[data-approve]").forEach(b => b.onclick = () => decide(b.dataset.approve, "approved"));
  el.querySelectorAll("button[data-reject]").forEach(b => b.onclick = () => decide(b.dataset.reject, "rejected"));
}

// ---- Task templates (quick starts). Each fills the goal box; edit before köa.
// The safety hard-lines (never send/post/publish/commit without approval) are
// baked into the wording so a queued task carries them.
// Styrelsen dispatches work to the agent now, so the owner's manual
// commissioning templates are gone. What is left is the one thing only he
// can start: a board meeting on a question he brings.
const TEMPLATES = [];

