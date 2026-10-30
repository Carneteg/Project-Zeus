// ---------- Navigation: vyer, etiketter och menyn ----------
// Enda källan för VIEW_LABELS och VIEW_DESCRIPTIONS (docs/plan/KOMMANDOBRYGGAN-OVERTAGANDE-2026-10-28.md,
// slice 3). Menyn har fem poster. Varje vy hör till en av dem, och dess post markeras när vyn visas.
// Vyer som inte har en egen menypost nås från sin posts vy via raden "Också under …" i sidhuvudet.
const NAV_POSTER=[
 {id:'overview',etikett:'Översikt'},
 {id:'ideas',etikett:'Idéer'},
 {id:'projects',etikett:'Projekt'},
 {id:'pengar',etikett:'Pengar'},
 {id:'system',etikett:'System'}
];
const VYER={
 overview:{etikett:'Översikt',beskrivning:'Beslut, körning och nästa steg.',post:'overview'},
 tasks:{etikett:'Uppdrag',beskrivning:'Följ arbetet, besluta och lämna nya förslag.',post:'overview'},
 dialog:{etikett:'Chat / röst',beskrivning:'Förbered kontextbunden analys med text eller röst.',post:'overview'},
 ideas:{etikett:'Idéer att godkänna',beskrivning:'Läs bedömningarna och besluta om version, budget och mandat.',post:'ideas'},
 archive:{etikett:'Arkiv',beskrivning:'Stoppade projekt, avslagna idéer och avbrutet arbete med historik och kostnader.',post:'ideas'},
 projects:{etikett:'Projekt',beskrivning:'Projekt, budget och resultat.',post:'projects'},
 projekt:{etikett:'Projekt',beskrivning:'Projektets egen flik: budget, förlopp och projektets egen panel, skild från Zeus.',post:'projects'},
 byggkarta:{etikett:'Byggkarta',beskrivning:'Alla aktiva projekt och vad som byggs, i fyra lägen.',post:'projects'},
 outreach:{etikett:'Kunder',beskrivning:'Utskick till kunder: granska målgrupp och mejl, följ kampanjer, pausa utskick och hantera svar.',post:'projects'},
 pengar:{etikett:'Pengar',beskrivning:'Exakta registrerade belopp, uppdrag och modellanrop.',post:'pengar'},
 system:{etikett:'System',beskrivning:'Kopplingar och avancerade inställningar.',post:'system'},
 operations:{etikett:'Kör',beskrivning:'Körstatus, scheman, nödstopp och fel.',post:'system'},
 zeus:{etikett:'Zeus bygglogg',beskrivning:'Vad som är byggt, pågår, väntar på dig och ligger i backloggen, plus AI-arbete och systemhälsa.',post:'system'},
 flow:{etikett:'Så funkar Zeus',beskrivning:'Översikten över hur Zeus går från idé till försäljning.',post:'system'}
};
const VIEW_LABELS=Object.fromEntries(Object.entries(VYER).map(([v,d])=>[v,d.etikett]));
const VIEW_DESCRIPTIONS=Object.fromEntries(Object.entries(VYER).map(([v,d])=>[v,d.beskrivning]));
// Gamla adresser leder vidare till vyns nya namn, aldrig tillbaka till Översikt.
const GAMLA_VYER={costs:'pengar',settings:'system'};
function navPost(view){return VYER[view]?.post||'overview';}
// Raden under rubriken: de andra vyerna under samma menypost, så att alla vyer nås från menyn.
function navRelaterade(view){
 const el=$('vyRelaterade');if(!el)return;
 const post=navPost(view),syskon=Object.keys(VYER).filter(v=>v!==view&&v!=='projekt'&&VYER[v].post===post);
 if(!syskon.length){el.hidden=true;el.textContent='';return;}
 const postEtikett=NAV_POSTER.find(p=>p.id===post)?.etikett||'';
 el.innerHTML='<span>Också under '+esc(postEtikett)+':</span> '+syskon.map(v=>'<a href="#'+v+'">'+esc(VIEW_LABELS[v])+'</a>').join(' ');
 el.hidden=false;
}
installCommandOverview();showView(location.hash);
// ---------- End navigation ----------
