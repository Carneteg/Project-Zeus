// Produktprov från Styrelsens frysta utlåtande. Samma regler används av båda idévyerna.
const IDE_ADMINISTRATIVA_STANDARDKRAV = new Set([
  'Kostnaden överstiger aldrig den godkända budgeten',
  'Inga siffror eller prestandapåståenden publiceras utan källa eller mätning',
  'Resultatet redovisas med källor eller mätningar före nästa beslut',
].map(rad => rad.toLowerCase()));

// Matcha databasens jämförelse av standardfraser utan att ändra det inskickade kravet.
function ideStandardfras(text) {
  return text.replace(/\s+/g, ' ').trim().replace(/[.;]+$/, '').toLowerCase();
}

// Äldre klienter lade till exakt dessa rader från Styrelsens separata stoppvillkor.
function ideUteslutnaMandatrader(utlatande) {
  const undantag = new Set(IDE_ADMINISTRATIVA_STANDARDKRAV);
  function korta(text) {
    const ren = text.replace(/\s+/g, ' ').trim().replace(/[.;]+$/, '');
    if (ren.length <= 300) return ren;
    const slut = ren.slice(0, 300).lastIndexOf('. ');
    return slut >= 60 ? ren.slice(0, slut) : ren.slice(0, 297).trimEnd() + '…';
  }
  for (const rad of String(utlatande || '').split(/\r?\n/)) {
    const match = rad.trim().match(/^stoppvillkor[^:]*:\s*(.+)$/i);
    if (!match) continue;
    for (const del of match[1].split(/;\s*/)) {
      const villkor = korta(del);
      if (villkor.length >= 10) undantag.add(korta('Stoppa om ' + villkor.charAt(0).toLowerCase() + villkor.slice(1)).toLowerCase());
    }
  }
  return undantag;
}

function ideProduktprov(utlatande) {
  const undantag = ideUteslutnaMandatrader(utlatande);
  const kriterier = [];
  const sedda = new Set();
  for (const rad of String(utlatande || '').split(/\r?\n/)) {
    const match = rad.trim().match(/^Produktprov:[ \t]*(.+)$/i);
    if (!match) continue;
    const krav = match[1].trim();
    const nyckel = krav.toLowerCase();
    const langd = Array.from(krav).length;
    if (langd < 10 || langd > 300 ||
        undantag.has(ideStandardfras(krav)) || sedda.has(nyckel)) continue;
    kriterier.push(krav);
    sedda.add(nyckel);
  }
  return kriterier;
}

// Ägaren kan lämna egna produktkrav på samma villkor som de föreslagna.
function ideLasProduktprov(text, utlatande) {
  const undantag = ideUteslutnaMandatrader(utlatande);
  const rader = String(text || '').split(/\r?\n/).map(rad => rad.trim()).filter(Boolean);
  if (rader.length < 3 || rader.length > 5) return null;
  const nycklar = rader.map(rad => rad.toLowerCase());
  if (new Set(nycklar).size !== rader.length ||
      rader.some(rad => undantag.has(ideStandardfras(rad)))) return null;
  for (const rad of rader) {
    const langd = Array.from(rad).length;
    if (langd < 10 || langd > 300) return null;
  }
  return rader;
}
