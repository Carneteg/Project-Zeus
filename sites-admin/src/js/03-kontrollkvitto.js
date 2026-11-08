// An owner-session receipt. Download contains no auth token, goal, result or free error text.
const KVITTO_ARGS=@contract("rpc/zeus_kontrollkvitto.args.schema.json");
const KVITTO_SCHEMA=@contract("rpc/zeus_kontrollkvitto.response.schema.json");
let kvittoEpoch=0,kvittoRoot=null;
function resetKvitto(){++kvittoEpoch;if(kvittoRoot){const out=kvittoRoot.querySelector('[data-kvitto-output]'),download=kvittoRoot.querySelector('[data-kvitto-download]');if(out)out.textContent='';if(download)download.disabled=true;}}
if(sb.auth?.onAuthStateChange)sb.auth.onAuthStateChange(event=>{if(['SIGNED_OUT','SIGNED_IN','USER_UPDATED'].includes(event))resetKvitto();});
function mountKvitto(container){
 if(!container||typeof container.querySelector!=='function')return;
 resetKvitto();
 container.innerHTML='<h2>Kontrollkvitto för Zeus-uppdrag</h2><p>Läs aktuell status, modellförsök och bokföring. Uppdraget ändras inte.</p><form data-kvitto-form><label>Uppdrags-ID <input name="task" required autocomplete="off" spellcheck="false"></label> <button type="submit">Hämta kontrollkvitto</button> <button type="button" data-kvitto-download disabled>Spara kvitto</button></form><p role="status" aria-live="polite" data-kvitto-status></p><pre data-kvitto-output></pre>';
 const form=container.querySelector('[data-kvitto-form]'),download=container.querySelector('[data-kvitto-download]'),out=container.querySelector('[data-kvitto-output]'),status=container.querySelector('[data-kvitto-status]');
 if(!form?.elements?.task||!download||!out||!status)return;
 kvittoRoot=container;
 let saved=null,busy=false;
 form.onsubmit=async event=>{
  event.preventDefault();if(busy)return;const args={p_task_id:form.elements.task.value.trim()};
  saved=null;download.disabled=true;out.textContent='';
  if(!schemaCheck(KVITTO_ARGS,args)){status.textContent='Ange ett giltigt uppdrags-ID.';return;}
  const epoch=++kvittoEpoch,client=sb,controller=new AbortController();let timer,timedOut=false;busy=true;status.textContent='Läser bokföringen…';
  try{let request=client.rpc('zeus_kontrollkvitto',args);
   if(typeof request?.abortSignal==='function')request=request.abortSignal(controller.signal);
   const {data,error}=await Promise.race([request,new Promise((_,reject)=>{timer=setTimeout(()=>{timedOut=true;controller.abort();reject(new Error());},20000);})]);
   if(epoch!==kvittoEpoch||client!==sb||!container.isConnected)return;
   if(error||!schemaCheck(KVITTO_SCHEMA,data)||data.task_id!==args.p_task_id||
      !data.tasks.some(t=>t.id===args.p_task_id)||!Number.isFinite(Date.parse(data.snapshot_at))||
      Math.abs(Date.now()-Date.parse(data.snapshot_at))>300000)throw new Error();
   saved=JSON.stringify(data,null,2);out.textContent=saved;download.disabled=false;
   status.textContent=data.accounting.settled?'Kvitto hämtat. Bokföringen är avslutad vid angiven tid.':'Kvitto hämtat. Bokföringen är ännu inte slutligt avstämd.';
  }catch{if(epoch===kvittoEpoch){status.textContent=timedOut?'Läsningen tog för lång tid. Hämta ett nytt kvitto.':'Kontrollkvittot kunde inte verifieras. Kontrollera inloggning och att läsfunktionen är installerad.';saved=null;}}
  finally{clearTimeout(timer);busy=false;}
 };
 // An edited identifier invalidates the old download and any pending response.
 form.elements.task.oninput=()=>{++kvittoEpoch;saved=null;download.disabled=true;out.textContent='';status.textContent='';};
 download.onclick=()=>{if(!saved||download.disabled)return;const link=document.createElement('a'),url=URL.createObjectURL(new Blob([saved],{type:'application/json'}));link.href=url;link.download='zeus-kontrollkvitto.json';link.click();URL.revokeObjectURL(url);};
}
mountKvitto(document.getElementById('kontrollkvittoMount'));
