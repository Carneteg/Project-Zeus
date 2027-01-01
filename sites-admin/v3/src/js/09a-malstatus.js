// Gemensam läsmodell för v3. Inga anrop eller ändringar av underlaget.
// Anroparen skiljer läsfel från tomma svar och levererar verifierade källor.
// ID:n och revisioner är exakta strängar. Tider är Unix-millisekunder från
// källan, aldrig sidans omladdningstid. Ingen status här ger behörighet.
function kbMalstatus(data, nu = Date.now()) {
  const d = data ?? {};
  const id = v => typeof v === 'string' && v.trim() !== '';
  const tid = t => Number.isSafeInteger(nu) && Number.isSafeInteger(t) && t > 0 && t <= nu;
  const samma = (a, b, falt) => falt.every(k => id(a?.[k]) && a[k] === b?.[k]);
  const tillhor = rad => samma(d, rad, ['projektId']);
  const giltig = rad => tillhor(rad) && id(rad.bevisId) && tid(rad.kalltid);
  const a = d.arbete;
  const k = d.korning;
  const l = d.leverans;
  const m = d.mal;
  const b = d.malbevis;

  // Arbete avser aktuellt uppdrag. Varken native Goal, projektets puls
  // eller en budgetreservation identifierar en arbetande agent.
  function arbetslage() {
    if (!tillhor(a) || !tid(a.kalltid)) return 'okant';
    if (['planerat', 'vantande', 'blockerat', 'pausat'].includes(a.lage)) return a.lage;
    if (a.lage === 'reserverad') return nu - a.kalltid < LIVSSIGNAL_MAX_S * 1000 ? 'reserverad' : 'okant';
    if (a.lage !== 'pagaende' || !giltig(k) || k.status !== 'kor'
        || !samma(a, k, ['uppdragId', 'korningId', 'agentId'])
        || nu - k.kalltid >= LIVSSIGNAL_MAX_S * 1000) return 'okant';
    return 'pagaende';
  }

  // Ett klart projektkvitto är historik även efter byte av mål eller källa.
  const levererad = giltig(l) && l.status === 'klar' && id(l.orderId)
    && typeof l.mergeSha === 'string' && /^[a-f0-9]{40}$/.test(l.mergeSha);

  // Separat, oberoende mätbevis för exakt den leverans och det frysta
  // mål som avses. En tidsstämpel får aldrig fylla i en saknad revision.
  function malutfall() {
    if (!levererad || !tillhor(m) || !tid(m.godkantVid) || m.godkantVid > l.kalltid
        || !giltig(b) || b.kalltid < l.kalltid || b.oberoende !== true
        || b.bevisId === l.bevisId || !samma(l, b, ['orderId', 'mergeSha'])) return 'okant';
    const bindning = ['malId', 'revision', 'kalla', 'planSha', 'kravhash'];
    if (![m.planSha, m.kravhash].every(v => id(v) && /^[a-f0-9]{64}$/.test(v))) return 'okant';
    if (!samma(m, l, bindning) || !samma(m, b, bindning)) return 'okant';
    return ['uppfyllt', 'ej_uppfyllt'].includes(b.utfall) ? b.utfall : 'okant';
  }

  const arbete = arbetslage();
  return {
    arbete,
    aktivitet: arbete === 'pagaende' ? k.bevisId : null,
    leverans: levererad ? l.bevisId : null,
    mal: malutfall()
  };
}
