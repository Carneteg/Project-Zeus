// ---------- Exact cost ledger ----------
let costGeneration=0,costLoading=false,costLoadedAt=0,costLoadedMonth='',costRequestedMonth='',costData=null;
const COST_NAMES={ai:'AI-anrop',legacy:'Äldre uppdragskostnad',module:'Modulanrop',purchase:'Köp'};
function costUnits(value){
 const text=String(value??'0');
 if(!/^\d+(\.\d{1,4})?$/.test(text))throw new Error('Invalid cost amount');
 const [whole,fraction='']=text.split('.');
 return BigInt(whole)*10000n+BigInt(fraction.padEnd(4,'0'));
}
function costMoney(units){
 return new Intl.NumberFormat('sv-SE').format(units/10000n)+','+String(units%10000n).padStart(4,'0')+' kr';
}
// UX-granskningen: översikter visas i kronor med två decimaler (avrundat till närmaste öre);
// de exakta posterna visar fortfarande registrerade fyra decimaler.
function costMoney2(units){
 const neg=units<0n,u=neg?-units:units,ore=(u+50n)/100n;
 return (neg?'−':'')+new Intl.NumberFormat('sv-SE').format(ore/100n)+','+String(ore%100n).padStart(2,'0')+' kr';
}
function costTitle(r){return r.taskId&&typeof taskTitle==='function'?taskTitle({id:r.taskId,goal:r.goal||r.label}):recentTaskTitle(r.label||r.goal);}
function costMonthBounds(month){
 if(!/^\d{4}-(0[1-9]|1[0-2])$/.test(month)||Number(month.slice(0,4))<2000)throw new Error('Invalid month');
 const [year,m]=month.split('-').map(Number);
 const start=(y,n)=>{
 const target=Date.UTC(y,n-1,1);let guess=target;
 for(let i=0;i<3;i++){
 const parts=Object.fromEntries(new Intl.DateTimeFormat('en-GB',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hourCycle:'h23'}).formatToParts(new Date(guess)).filter(p=>p.type!=='literal').map(p=>[p.type,Number(p.value)]));
 guess+=target-Date.UTC(parts.year,parts.month-1,parts.day,parts.hour,parts.minute,parts.second);
 }
 return new Date(guess).toISOString();
 };
 return {start:start(year,m),end:start(m===12?year+1:year,m===12?1:m+1)};
}
function currentCostMonth(){return new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit'}).format(new Date());}
function costInMonth(row,bounds){
 const value=Date.parse(row.created_at);
 if(!Number.isFinite(value))throw new Error('Invalid cost date');
 return value>=Date.parse(bounds.start)&&value<Date.parse(bounds.end);
}
function buildCostLedger({logs,tasks,modules,purchases,projects,workspaces},bounds){
 const unique=rows=>[...new Map(rows.map(r=>[r.id,r])).values()];
 const inMonth=r=>costInMonth(r,bounds);
 const taskMap=new Map(tasks.map(t=>[t.id,t])),projectMap=new Map(projects.map(p=>[p.id,p.name])),wsMap=new Map(workspaces.map(w=>[w.id,w.name]));
 const routed=new Set(logs.filter(v=>v.task_id).map(v=>v.task_id)),rows=[];
 const add=(kind,r,amount,status,taskId,projectId,wsId,label,model,tokens)=>{
 const task=taskMap.get(taskId),pid=projectId||task?.board_project_id;
 const units=costUnits(amount);
 rows.push({key:kind+':'+r.id,kind,id:r.id,taskId,goal:task?.goal||'',project:projectMap.get(pid)||(pid?'Projekt '+pid:'Gemensamt / utan projekt'),workspace:wsMap.get(wsId||task?.workspace_id)||'Arbetsyta saknas',label,model:model||'Ej registrerat',tokens:tokens||'',date:r.created_at,status,spent:status==='reserved'||status==='uncertain'||status==='committed'?0n:units,reserved:status==='reserved'||status==='uncertain'?units:0n,committed:status==='committed'?units:0n});
 };
 for(const v of unique(logs).filter(inMonth)){
 if(v.status==='hoppad'&&costUnits(v.kostnad_sek)!==0n)throw new Error('Skipped model has cost');
 add('ai',v,v.kostnad_sek,v.status==='reserverad'?'reserved':v.status==='osaker'?'uncertain':v.status==='hoppad'?'skipped':v.status==='fel'?'failed':'spent',v.task_id,null,v.workspace_id,v.task_id?(taskMap.get(v.task_id)?.goal||'Uppdrag '+v.task_id):'Modellanrop utan uppdrag',v.provider+' / '+v.model,(v.tokens_in??'—')+' in / '+(v.tokens_out??'—')+' ut');
 }
 for(const t of unique(tasks).filter(inMonth)){
 if(t.cost_sek==null||routed.has(t.id))continue;
 add('legacy',t,t.cost_sek,t.status==='failed'?'failed':'spent',t.id,t.board_project_id,t.workspace_id,t.goal,'Modell saknas i äldre logg',(t.tokens_in??'—')+' in / '+(t.tokens_out??'—')+' ut');
 }
 for(const m of unique(modules).filter(inMonth)){
 add('module',m,m.kostnad_sek,m.status==='startad'?'reserved':m.status==='fel'?'failed':'spent',m.task_id,m.project_id,m.workspace_id,m.modul+' · '+m.operation,m.adapter);
 }
 for(const p of unique(purchases).filter(inMonth)){
 if(p.kind!=='köp'||!['godkänd','bokförd'].includes(p.status))continue;
 add('purchase',p,p.amount_sek,p.status==='godkänd'?'committed':'spent',p.task_id,p.project_id,null,p.purpose||'Köp',p.vendor||'Leverantör saknas');
 }
 rows.sort((a,b)=>Date.parse(b.date)-Date.parse(a.date)||a.key.localeCompare(b.key));
 const totals=rows.reduce((s,r)=>({spent:s.spent+r.spent,reserved:s.reserved+r.reserved,committed:s.committed+r.committed}),{spent:0n,reserved:0n,committed:0n});
 return {rows,totals,total:totals.spent+totals.reserved+totals.committed};
}
async function readCostPages(makeQuery,generation){
 const rows=[];const pageSize=500;
 for(let offset=0;;){
 if(generation!==costGeneration)throw new Error('Stale cost load');
 const {data,error,count}=await makeQuery().range(offset,offset+pageSize-1);
 if(generation!==costGeneration)throw new Error('Stale cost load');
 if(error||!Array.isArray(data)||!Number.isInteger(count)||count<0)throw new Error('Cost read incomplete');
 rows.push(...data);offset+=data.length;
 if(offset>=count)return rows;
 if(!data.length)throw new Error('Cost read incomplete');
 }
}
async function loadCosts(force=false){
 const month=$('costMonth').value||currentCostMonth();
 if(!force&&costLoadedMonth===month&&Date.now()-costLoadedAt<60000)return;
 if(costLoading&&!force&&costRequestedMonth===month)return;
 if(costLoadedMonth!==month){costData=null;['costSummary','costBreakdown','costRows'].forEach(id=>{$(id).innerHTML='';});}
 const generation=++costGeneration;costLoading=true;costRequestedMonth=month;$('costRefresh').disabled=true;$('costStatus').textContent='Hämtar alla registrerade poster för månaden…';
 try{
 const bounds=costMonthBounds(month);
 const period=q=>q.gte('created_at',bounds.start).lt('created_at',bounds.end).order('created_at',{ascending:false}).order('id');
 const [logs,tasks,modules,purchases,projects,workspaces]=await Promise.all([
 readCostPages(()=>sb.from('zeus_vaxel_log').select('id,workspace_id,task_id,klass,provider,model,steg,status,kostnad_sek,tokens_in,tokens_out,created_at',{count:'exact'}).order('created_at',{ascending:false}).order('id'),generation),
 readCostPages(()=>period(sb.from('agent_tasks').select('id,goal,status,cost_sek,board_project_id,workspace_id,created_at,tokens_in,tokens_out',{count:'exact'})),generation),
 readCostPages(()=>period(sb.from('zeus_modul_anrop').select('id,workspace_id,modul,operation,adapter,riskklass,kostnad_sek,status,aktor,created_at,task_id,project_id',{count:'exact'})),generation),
 readCostPages(()=>period(sb.from('board_ledger').select('id,project_id,kind,amount_sek,purpose,vendor,status,task_id,created_at',{count:'exact'}).eq('kind','köp').in('status',['godkänd','bokförd'])),generation),
 readCostPages(()=>sb.from('board_projects').select('id,name',{count:'exact'}).order('id'),generation),
 readCostPages(()=>sb.from('zeus_workspaces').select('id,name',{count:'exact'}).order('id'),generation)
 ]);
 if(generation!==costGeneration)return;
 const known=new Set(tasks.map(t=>t.id));
 const missing=[...new Set(logs.filter(l=>costInMonth(l,bounds)&&l.task_id&&!known.has(l.task_id)).map(l=>l.task_id))];
 for(let i=0;i<missing.length;i+=100){
 const extra=await readCostPages(()=>sb.from('agent_tasks').select('id,goal,status,cost_sek,board_project_id,workspace_id,created_at,tokens_in,tokens_out',{count:'exact'}).in('id',missing.slice(i,i+100)).order('id'),generation);tasks.push(...extra);
 }
 if(logs.some(r=>!schemaCheck(VIEW_SCHEMAS.zeus_vaxel_log,r))||modules.some(r=>!schemaCheck(VIEW_SCHEMAS.zeus_modul_anrop,r)))throw new Error('Cost schema invalid');
 const ledger=buildCostLedger({logs,tasks,modules,purchases,projects,workspaces},bounds);
 let budget=null;
 if(month===currentCostMonth()){
 const response=await sb.rpc('board_budget_status');
 if(response.error||!Array.isArray(response.data)||!response.data[0])throw new Error('Budget read failed');
 budget=response.data[0];costUnits(budget.total_sek);costUnits(budget.cap_sek);
 }
 if(generation!==costGeneration)return;
 costData={...ledger,month,budget};costLoadedMonth=month;costLoadedAt=Date.now();
 renderCosts();$('costStatus').textContent='Alla poster hämtade '+new Date(costLoadedAt).toLocaleTimeString('sv-SE',{timeZone:'Europe/Stockholm'})+'. Period: '+month+'.';
 }catch{
 if(generation!==costGeneration)return;
 costData=null;$('costSummary').textContent='Totalen kan inte verifieras.';$('costBreakdown').innerHTML='';$('costRows').innerHTML='';$('costStatus').textContent='Kostnader kunde inte hämtas fullständigt. Uppdatera för att försöka igen. Ingen delsumma visas som total.';
 }finally{if(generation===costGeneration){costLoading=false;$('costRefresh').disabled=false;}}
}
function renderCosts(){
 if(!costData)return;
 const {rows,totals,budget,month}=costData;
 let reconciliation='';
 if(budget){
 const target=costUnits(budget.total_sek),difference=target>costData.total?target-costData.total:costData.total-target;
 reconciliation=difference===0n?'Detaljerna stämmer med Zeus budgetbelastning.':'Detaljer och budgetbelastning skiljer sig med '+costMoney(difference)+'. Uppdatera för ny kontroll.';
 }
 const cap=budget?costUnits(budget.cap_sek):null,kvar=cap===null?null:cap-costData.total;
 $('costSummary').innerHTML='<div class="overview-metrics ux-kostnad"><div><b>Förbrukat</b><span>'+costMoney2(totals.spent)+'</span></div><div><b>Reserverat eller osäkert</b><span>'+costMoney2(totals.reserved)+'</span></div><div><b>Godkända köp · åtagande</b><span>'+costMoney2(totals.committed)+'</span></div><div><b>Kvar av månadstaket</b><span>'+(kvar===null?'Okänt':costMoney2(kvar))+'</span></div></div><p>'+(budget?'Budgetbelastning '+costMoney2(costData.total)+' av '+costMoney2(cap)+' · hela Zeus. Taket ändras bara genom ett nytt godkännande.':'Registrerat för perioden '+esc(month)+': '+costMoney2(costData.total)+'. Kvar visas bara för innevarande månad.')+'</p><p class="muted">'+esc(reconciliation)+'</p>';
 const breakdown=Object.entries(COST_NAMES).map(([kind,name])=>{
 const items=rows.filter(r=>r.kind===kind),sum=items.reduce((s,r)=>s+r.spent+r.reserved+r.committed,0n);
 return [esc(name),costMoney2(sum)];
 });
 $('costBreakdown').innerHTML=thinTable(['Kostnadstyp','Budgetbelastning'],breakdown);
 const filtered=rows.filter(r=>($('costKind').value==='all'||r.kind===$('costKind').value)&&($('costZero').checked||r.spent+r.reserved+r.committed>0n));
 const statusNames={spent:'Förbrukat / bokfört',reserved:'Reserverat',uncertain:'Osäkert · väntar på ägarens avstämning',committed:'Godkänt köp',skipped:'Hoppat över · 0 kr',failed:'Fel · kostnaden kvar'};
 const detail=r=>'<tr><td>'+esc(new Date(r.date).toLocaleString('sv-SE',{timeZone:'Europe/Stockholm'}))+'</td><td>'+esc(costTitle(r))+'<br><span class="muted">'+esc(COST_NAMES[r.kind])+'</span></td><td>'+esc(r.project)+'<br><span class="muted">'+esc(r.workspace)+'</span></td><td>'+esc(r.model)+'<br><span class="muted">'+esc(r.tokens)+'</span></td><td class="cost-amount">'+costMoney(r.spent+r.reserved+r.committed)+'</td><td>'+esc(statusNames[r.status])+'</td></tr>';
 if(!filtered.length){$('costRows').innerHTML='<p class="muted">Inga poster för valt filter.</p>';return;}
 if($('costMode').value==='entries'){
 $('costRows').innerHTML='<div class="table-scroll" tabindex="0" role="region" aria-label="Tabell"><table><thead><tr><th>Tid</th><th>Vad</th><th>Projekt / arbetsyta</th><th>Modell / leverantör</th><th>Belopp</th><th>Status</th></tr></thead><tbody>'+filtered.map(detail).join('')+'</tbody></table></div>';
 }else{
 const expanded=new Set([...$('costRows').querySelectorAll('details[open]')].map(n=>n.dataset.costGroup));
 const groups=new Map();
 const perProjekt=$('costMode').value==='projects';
 // Rådsuppdrag för samma idé samlas under idén i stället för att bli många huvudposter.
 const grupp=r=>{const ide=r.taskId&&typeof taskIdea==='function'?taskIdea({id:r.taskId}):null;return ide?'Idé: '+ide.titel:r.project;};
 for(const r of filtered){const key=perProjekt?'projekt:'+grupp(r):(r.taskId||r.key);if(!groups.has(key))groups.set(key,[]);groups.get(key).push(r);}
 $('costRows').innerHTML=[...groups].map(([key,items])=>{
 const title=items[0].goal||items[0].label,sum=items.reduce((s,r)=>s+r.spent+r.reserved+r.committed,0n);
 return '<article class="task-card"><div class="recent-result-head"><b>'+esc(perProjekt?grupp(items[0]):costTitle(items[0]))+'</b><span class="cost-amount" title="Exakt: '+esc(costMoney(sum))+'">'+costMoney2(sum)+'</span></div><p class="muted">'+esc(perProjekt?items[0].workspace:items[0].project)+' · '+items.length+' kostnadsposter</p><details data-cost-group="'+esc(key)+'"'+(expanded.has(key)?' open':'')+'><summary>Visa exakta poster och hela uppdraget</summary><p class="full-text">'+esc(title)+'</p><div class="table-scroll" tabindex="0" role="region" aria-label="Tabell"><table><thead><tr><th>Tid</th><th>Vad</th><th>Projekt / arbetsyta</th><th>Modell / leverantör</th><th>Belopp</th><th>Status</th></tr></thead><tbody>'+items.map(detail).join('')+'</tbody></table></div></details></article>';
 }).join('');
 }
}
function resetCosts(){++costGeneration;costLoading=false;costLoadedAt=0;costLoadedMonth='';costRequestedMonth='';costData=null;['costSummary','costBreakdown','costRows'].forEach(id=>{$(id).innerHTML='';});$('costStatus').textContent='Väntar på inloggning.';$('costRefresh').disabled=false;}
$('costMonth').value=currentCostMonth();
$('costRefresh').onclick=()=>loadCosts(true);
$('costMonth').onchange=()=>loadCosts(true);
['costMode','costKind','costZero'].forEach(id=>{$(id).onchange=renderCosts;});
// ---------- End exact cost ledger ----------

// ---- Auth ----
async function authRequest(buttonId, request, successMessage) {
  const button = $(buttonId);
  if (button.disabled) return;
  $("signin").disabled = true;
  $("sendlink").disabled = true;
  $("loginmsg").textContent = "Ansluter…";
  try {
    const { error } = await request();
    if (error) {
      $("loginmsg").textContent = error.code === "invalid_credentials" || error.message === "Invalid login credentials"
        ? "E-post eller lösenord stämmer inte. Använd ditt Zeus-konto eller välj Skicka inloggningslänk."
        : "Inloggningen misslyckades: " + error.message;
    } else $("loginmsg").textContent = successMessage;
  } catch {
    $("loginmsg").textContent = "Kunde inte nå inloggningen. Kontrollera anslutningen och försök igen.";
  } finally {
    $("signin").disabled = false;
    $("sendlink").disabled = false;
  }
}
$("signin").onclick = async () => {
  const email = $("email").value.trim();
  const password = $("password").value;
  if (!email || !password) { $("loginmsg").textContent = "Ange e-post och lösenord."; return; }
  await authRequest("signin", () => sb.auth.signInWithPassword({ email, password }), "Inloggad — kontrollerar ägaråtkomst…");
};
$("password").addEventListener("keydown", e => { if (e.key === "Enter") $("signin").click(); });
$("sendlink").onclick = async () => {
  const email = $("email").value.trim();
  if (!email) { $("loginmsg").textContent = "Ange din e-post först."; return; }
  await authRequest("sendlink", () => sb.auth.signInWithOtp({
    email, options: { shouldCreateUser: false, emailRedirectTo: new URL("/v2/", window.location.href).href }
  }), "Om adressen hör till ditt Zeus-konto skickas en länk. Öppna den senaste länken i inkorgen.");
};
$("signout").onclick = async () => { await sb.auth.signOut(); location.reload(); };

const IDEA_SCHEMAS={"row":@contract("views/zeus_ide_status.row.schema.json"),"zeus_ide_skapa.args":@contract("rpc/zeus_ide_skapa.args.schema.json"),"zeus_ide_skapa.response":@contract("rpc/zeus_ide_skapa.response.schema.json"),"zeus_ide_godkann_kriterier.args":@contract("rpc/zeus_ide_godkann_kriterier.args.schema.json"),"zeus_ide_godkann_kriterier.response":@contract("rpc/zeus_ide_godkann_kriterier.response.schema.json"),"zeus_ide_besluta.args":@contract("rpc/zeus_ide_besluta.args.schema.json"),"zeus_ide_besluta.response":@contract("rpc/zeus_ide_besluta.response.schema.json"),"zeus_ide_board_overstyr.args":@contract("rpc/zeus_ide_board_overstyr.args.schema.json"),"zeus_ide_board_overstyr.response":@contract("rpc/zeus_ide_board_overstyr.response.schema.json"),"zeus_ide_ateruppta.args":@contract("rpc/zeus_ide_ateruppta.args.schema.json"),"zeus_ide_ateruppta.response":@contract("rpc/zeus_ide_ateruppta.response.schema.json"),"zeus_ide_radera.args":@contract("rpc/zeus_ide_radera.args.schema.json"),"zeus_ide_radera.response":@contract("rpc/zeus_ide_radera.response.schema.json")};
