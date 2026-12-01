// ---------- v3: Zeus · systemet → Så funkar Zeus ----------
// Statisk förklaring, flyttad från nuvarande sidas <section id="view-flow"> (src/layout.html).
// Ingen databas läses och inget kan ändras här.
const FLODE_STEG=[
 {nar:'1 · Varje måndag 06:00',rubrik:'Bevakning',text:'Zeus letar 3–5 idéer och lägger ett idékort per idé. Tobias kan också lägga egna.',not:'Idékortet: problem · målgrupp · belagd efterfrågan med källor · konkurrenter · intäktsmodell · kostnad · risker · stoppvillkor'},
 {nar:'2 · Alltid',rubrik:'Rådets skills',text:'Alla aktiva expertskills analyserar idén var för sig. Verifierat skiljs från antaget.',taggar:['Aktiva skills i rådets katalog']},
 {nar:'3 · När experterna är klara',rubrik:'Domaren',text:'Väger experternas slutsatser och ger ett utlåtande.',domar:[['KÖR','projekt'],['ÄNDRA','zeus'],['VÄNTA','hog'],['STOPPA','fel']]},
 {nar:'4 · Sist, alltid',rubrik:'Styrelsen',text:'Tobias Board OS: sex roller analyserar, debatterar och röstar. Chairman väger. Memo med budgetförslag och stoppvillkor.',taggar:['PRODUCT','CUSTOMER','MONETIZATION','STRATEGY','CAPITAL','RISK']},
 {nar:'5 · Kommandobryggan',rubrik:'Tobias beslutar',text:'Godkänn Styrelsens senaste version, avslå eller begär mer research.',not:'Godkänn = budget per post (bygge · verktyg · annonser · utskick) + mandat. Låses vid godkännandet; mandattillägg och budgethöjning godkänns separat.',agare:true}
];
const FLODE_KOR=[['Bygga','Produkten, testad'],['Publicera','Sajt och produkt'],['Organiskt','SEO, inlägg, nyhetsbrev'],['Annonser','Inom annonsbudget'],['Sälja','Betalning och kundsvar']];
function vySaFunkar(){
 const steg=s=>'<article class="flode-kort'+(s.agare?' agare':'')+'"><b class="flode-nar">'+esc(s.nar)+'</b><h3>'+esc(s.rubrik)+'</h3><p>'+esc(s.text)+'</p>'
  +(s.taggar?'<div class="rad flode-taggar">'+s.taggar.map(t=>'<span class="chip">'+esc(t)+'</span>').join('')+'</div>':'')
  +(s.domar?'<div class="rad flode-taggar">'+s.domar.map(([t,k])=>'<span class="chip '+k+'">'+esc(t)+'</span>').join('')+'</div>':'')
  +(s.not?'<p class="dampad flode-not">'+esc(s.not)+'</p>':'')+'</article>';
 $('vy').innerHTML='<section class="kort flode-huvud"><p class="flode-etikett">Project Zeus · uppdrag v2.0</p><h2>Från idé till försäljning</h2>'
  +'<p>Zeus hittar idéer. Varje idé analyseras alltid av rådets expertgranskningar, Domaren och Styrelsen. Tobias beslutar. Sedan bygger, marknadsför och säljer Zeus — inom budget och mandat.</p>'
  +'<div class="rad flode-forklaring"><span><i class="flode-prick zeus" aria-hidden="true"></i>Zeus gör</span><span><i class="flode-prick agare" aria-hidden="true"></i>Tobias beslutar</span></div></section>'
  +'<section class="flode-steg" aria-label="Från idé till beslut">'+FLODE_STEG.map(steg).join('')+'</section>'
  +'<section class="flode-nere"><article class="kort flode-kor"><div class="rad flode-kor-huvud"><h2>6 · Zeus kör — inom mandatet</h2><span class="chip">Nödstopp och budgettak i databasen</span></div>'
  +'<div class="flode-kor-rader">'+FLODE_KOR.map(([a,b])=>'<div><strong>'+esc(a)+'</strong><small class="dampad">'+esc(b)+'</small></div>').join('')+'</div></article>'
  +'<article class="kort flode-vecka"><h2>7 · Varje vecka</h2><p>Rapport mot budget och stoppvillkor. Når projektet inte målet föreslår Zeus att stoppa — Tobias bekräftar.</p><p class="dampad">Intäkter tillhör Tobias. Zeus flyttar aldrig pengar.</p></article></section>';
}
