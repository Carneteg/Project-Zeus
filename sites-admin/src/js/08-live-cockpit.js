// ---------- Live-cockpit: se och styr en pågående körning ----------
// The card only exists while something runs. Only the dynamic parts are
// re-rendered so a half-typed steering message survives the refresh.
let liveTaskId = null;

async function loadLive() {
  const card = $("card-live");
  const { data, error } = await sb.from("agent_tasks")
    .select("id, goal, status, created_at")
    .in("status", ["claimed", "running", "waiting_approval"])
    .order("created_at", { ascending: false }).limit(1);
  if (error || !data || !data.length) {
    card.classList.add("hidden");
    liveTaskId = null;
    return;
  }
  const task = data[0];
  liveTaskId = task.id;
  card.classList.remove("hidden");

  const { data: evs } = await sb.from("agent_events")
    .select("*").eq("task_id", task.id)
    .order("created_at", { ascending: false }).limit(14);
  const events = (evs || []).slice().reverse();

  const lastStep = [...events].reverse()
    .find(e => (e.data || {}).step != null);
  const stepNo = lastStep ? (lastStep.data.step) : null;
  const waiting = task.status === "waiting_approval";
  $("liveStatus").innerHTML = `
    <div><b>${esc((task.goal || "").slice(0, 160))}${(task.goal || "").length > 160 ? "…" : ""}</b></div>
    <div class="muted" style="font-size:13px; margin-top:4px">
      ${waiting ? `<span class="chip st-waiting_approval">väntar på ditt godkännande</span>` : `<span class="chip st-running">kör</span>`}
      ${stepNo ? ` · steg ${stepNo}/32` : ""} · startad ${new Date(task.created_at).toLocaleTimeString()}
    </div>`;

  $("liveEvents").innerHTML = events.map(ev => {
    const { t, pre } = evText(ev);
    const ico = EV_ICON[ev.event_type] || "•";
    return `<div class="ev">
      <div class="ev-ico">${ico}</div>
      <div class="ev-body">
        <div class="t">${esc(t)}</div>
        ${pre ? `<pre>${esc(pre)}</pre>` : ""}
      </div>
      <div class="ev-time">${esc(new Date(ev.created_at).toLocaleTimeString())}</div>
    </div>`;
  }).join("") || `<span class="muted">Inga steg loggade än — körningen startar.</span>`;
}

$("liveSend").onclick = async () => {
  const box = $("liveNudge");
  const text = (box.value || "").trim();
  if (!text) { toast("Skriv din styrning först."); return; }
  if (!liveTaskId) { toast("Inget kör just nu."); return; }
  const { error } = await sb.from("agent_nudges")
    .insert({ task_id: liveTaskId, text });
  if (error) { toast("Fel: " + error.message); return; }
  box.value = "";
  toast("Skickat — Zeus läser det vid nästa steg.");
  loadLive();
};

$("liveNudge").addEventListener("keydown", e => {
  if ((e.ctrlKey || e.metaKey) && e.key === "Enter") $("liveSend").click();
});

$("liveStop").onclick = async () => {
  if (!liveTaskId) return;
  const { error } = await sb.from("agent_tasks")
    .update({ status: "cancelled", completed_at: new Date().toISOString() })
    .eq("id", liveTaskId);
  toast(error ? ("Fel: " + error.message) : "Stoppar — körningen avbryts vid nästa steg.");
  loadLive(); loadTasks();
};

