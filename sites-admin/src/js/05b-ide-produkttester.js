// Förslag hämtas ur en uttryckligt numrerad testlista i den frysta styrelsetexten.
const IDE_STANDARDKRITERIER = [
  'Kostnaden överstiger aldrig den godkända budgeten',
  'Inga siffror eller prestandapåståenden publiceras utan källa eller mätning',
  'Resultatet redovisas med källor eller mätningar före nästa beslut',
].map(t => t.toLocaleLowerCase('sv-SE'));
function ideProdukttester(text) {
  const krav = [], sedda = new Set(IDE_STANDARDKRITERIER);
  for (const rad of String(text || '').split(/\r?\n/)) {
    const lista = rad.trim().match(/^nästa\s+(?:\d+\s+)?tester\s*:\s*(\(\d+\).+)$/i);
    if (!lista) continue;
    for (const del of lista[1].split(/\s*\(\d+\)\s*/).slice(1)) {
      const kriterium = del.replace(/\s+/g, ' ').trim().replace(/[.;]+$/, '');
      const nyckel = kriterium.toLocaleLowerCase('sv-SE');
      if (kriterium.length < 10 || kriterium.length > 300 || sedda.has(nyckel)) continue;
      krav.push(kriterium);
      sedda.add(nyckel);
    }
  }
  return krav.slice(0, 5);
}
