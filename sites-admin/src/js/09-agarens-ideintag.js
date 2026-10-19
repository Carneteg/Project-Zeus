// ---------- Ägarens eget idéintag ----------

async function loadReports() {
  const { data, error } = await sb.from("agent_reports")
    .select("id, path, title, updated_at")
    .order("updated_at", { ascending: false }).limit(30);
  const el = $("reports");
  if (error) { $("reportCount").textContent="Kunde inte hämtas";el.innerHTML = '<span class="muted">Rapporter kunde inte hämtas. Uppdatera projektvyn.</span>'; return; }
  $("reportCount").textContent=data.length+(data.length===30?'+':'')+' rapporter';
  if (!data.length) { el.innerHTML = `<span class="muted">Inga rapporter än — de dyker upp här efter agentens nästa körning.</span>`; return; }
  el.innerHTML = data.map(r => `
    <div class="row" style="justify-content:space-between; padding:6px 0; border-bottom:1px solid var(--border)">
      <div style="min-width:0">
        <button class="link" data-report="${r.id}" style="padding:0; font-weight:600">${esc(r.title || r.path)}</button><br>
        <span class="muted" style="font-size:12px">${esc(r.path)} · ${new Date(r.updated_at).toLocaleString()}</span>
      </div>
      
    </div>`).join("");
  el.querySelectorAll("button[data-report]").forEach(b => b.onclick = () => openReport(b.dataset.report));
}

let reportBusy=false;
async function writeDeliveryReport(){
 if(reportBusy)return;reportBusy=true;$('reportNow').disabled=true;$('reportNow').textContent='Skriver…';
 try{const {data,error}=await sb.rpc('zeus_leveransrapport_nu');if(error||!schemaCheck(RPC_SCHEMAS['zeus_leveransrapport_nu.response.schema'],data))throw new Error();toast('Leveransrapporten är skriven: '+data.path);await loadReports();}
 catch{toast('Leveransrapporten kunde inte bekräftas. Uppdatera rapportlistan innan nytt försök.');}
 finally{reportBusy=false;$('reportNow').disabled=false;$('reportNow').textContent='Skriv leveransrapport nu';}
}
$('reportNow').onclick=writeDeliveryReport;

async function openReportByPath(path) {
  const { data, error } = await sb.from("agent_reports")
    .select("id").eq("path", path).maybeSingle();
  if (error) { toast("Fel: " + error.message); return; }
  if (!data) { toast("Rapporten har inte synkats hit än — den ligger på PC:n."); return; }
  openReport(data.id);
}

async function openReport(id) {
  const { data, error } = await sb.from("agent_reports").select("*").eq("id", id).single();
  if (error) { toast("Fel: " + error.message); return; }
  $("reportTitle").textContent = data.title || data.path;
  $("reportMeta").textContent = data.path + " · uppdaterad " + new Date(data.updated_at).toLocaleString();
  $("reportBody").textContent = data.content;
  openDialog("reportModal");
}
