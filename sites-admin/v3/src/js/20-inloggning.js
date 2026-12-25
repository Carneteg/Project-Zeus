// ---------- v3: inloggning och åtkomst ----------
// Samma Zeus-konto och samma kontroll som nuvarande sida: sessionen och is_admin. Ingen nyckel utöver den publika.
let startGen=0,atkomstForsok=0,inloggadId=null;
async function inloggning(knapp,anrop,lyckat){
 const b=$(knapp);if(b.disabled)return;
 $('loggaIn').disabled=$('skickaLank').disabled=true;$('inloggningMeddelande').textContent='Ansluter…';
 try{
  const {error}=await anrop();
  $('inloggningMeddelande').textContent=!error?lyckat:(error.code==='invalid_credentials'||error.message==='Invalid login credentials'
   ?'E-post eller lösenord stämmer inte. Använd ditt Zeus-konto eller välj Skicka inloggningslänk.':'Inloggningen misslyckades: '+error.message);
 }catch{$('inloggningMeddelande').textContent='Kunde inte nå inloggningen. Kontrollera anslutningen och försök igen.';}
 finally{$('loggaIn').disabled=$('skickaLank').disabled=false;}
}
$('loggaIn').onclick=()=>{
 const email=$('epost').value.trim(),password=$('losenord').value;
 if(!email||!password){$('inloggningMeddelande').textContent='Ange e-post och lösenord.';return;}
 return inloggning('loggaIn',()=>sb.auth.signInWithPassword({email,password}),'Inloggad, kontrollerar ägaråtkomst…');
};
$('losenord').addEventListener('keydown',e=>{if(e.key==='Enter')$('loggaIn').click();});
$('skickaLank').onclick=()=>{
 const email=$('epost').value.trim();
 if(!email){$('inloggningMeddelande').textContent='Ange din e-post först.';return;}
 return inloggning('skickaLank',()=>sb.auth.signInWithOtp({email,options:{shouldCreateUser:false,emailRedirectTo:new URL('/v3/',location.href).href}}),
  'Om adressen hör till ditt Zeus-konto skickas en länk. Öppna den senaste länken i inkorgen.');
};
// Ett svar på Idag som väntar på sin ångertid sparas innan sessionen tas bort. Går det inte att spara stannar ägaren kvar.
$('loggaUt').onclick=async()=>{if(typeof idagSkickaAlla==='function'&&!await idagSkickaAlla())return;await sb.auth.signOut();location.reload();};
function visaInloggning(meddelande){
 if(typeof agarRealtimeStoppa==='function')agarRealtimeStoppa();
 inloggadId=null;$('inloggning').hidden=false;$('app').hidden=true;$('loggaUt').hidden=true;
 if(meddelande)$('inloggningMeddelande').textContent=meddelande;
}
async function starta(){
 const gen=++startGen;
 const {data:{session}}=await sb.auth.getSession();
 if(gen!==startGen)return;
 $('vem').textContent=session?.user.email||'';
 if(!session){$('synk').textContent='Inte ansluten';visaInloggning();return;}
 if(inloggadId&&inloggadId!==session.user?.id&&typeof agarRealtimeStoppa==='function')agarRealtimeStoppa();
 const atkomst=await sb.rpc('is_admin');
 if(gen!==startGen)return;
 if(atkomst.error){
  if(typeof agarRealtimeStoppa==='function')agarRealtimeStoppa();
  // Ett nätverksfel är ingen utloggning: behåll sessionen och försök igen.
  $('inloggning').hidden=true;$('synk').textContent='Kunde inte kontrollera åtkomst, försöker igen';
  if(atkomstForsok++<6)setTimeout(()=>{if(gen===startGen)starta();},5000);
  return;
 }
 atkomstForsok=0;
 if(atkomst.data!==true){visaInloggning('Kontot saknar administratörsåtkomst till Zeus.');return;}
 $('inloggning').hidden=true;$('app').hidden=false;$('loggaUt').hidden=false;$('losenord').value='';
 $('synk').textContent='Ansluten';inloggadId=session.user?.id||null;
 await visaRutt(location.hash);
}
// Inloggningsklienten säger SIGNED_IN varje gång en flik blir synlig igen, och skickar det vidare till alla öppna flikar.
// Samma inloggade ägare startar därför inte om sidan (åtkomstkontroll och hela vyn); en ny eller annan inloggning gör det.
sb.auth.onAuthStateChange((handelse,session)=>{if(handelse==='SIGNED_OUT'||handelse==='SIGNED_IN'&&(!inloggadId||session?.user?.id!==inloggadId))starta();});
