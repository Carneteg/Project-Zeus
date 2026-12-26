// Kommandobryggan v3: länken "Öppna idén" i beslutskortet (Tobias 2026-11-26: "det inte händer något när man
// trycker öppna ideen"). Kortet för en idé i rutan "Behöver dig i Idéer" länkade till #ideer; på Idéer-sidan ändrar
// en sådan länk inte adressen, så klicket gjorde ingenting. Provet visar att
//  (a) länken pekar på idén (#ideer/<ide_id>, data-ide-oppna) och att adressen tolkas av tolkaHash,
//  (b) ett klick på Idéer-sidan väljer idén i rätt flik och rullar till beslutspanelen med fokus på rubriken, också
//      efter att områdessidans skal har lagts tillbaka, och att skydden (osparade fält, pågående skrivning) gäller,
//  (c) en idé som inte finns i listan, eller en trasig adress, ger ett meddelande i stället för att inget händer.
// Kör den byggda sidan i en vm med en låtsasklient, som test-v3-ideer.cjs.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const SHA = 'a'.repeat(64), T = '2026-11-01T10:00:00+00:00';
const kort = { problem: 'Burkar slängs', malgrupp: 'Föreningar', konkurrenter: 'Pantamera', intaktsmodell: 'Avgift', kostnad: '100 kr', risker: 'Ingen köper', stoppvillkor: 'Ingen kund',
  efterfragan: [{ belagg: 'Föreningar frågar', kalla: 'Forum', url: 'https://example.org/a', signal: 'kundproblem' }] };
const UTL = 'KÖR (BUILD). Säkerhet: medel.\nEFFORT: M — två veckor\nTEKNISK SVÅRIGHET: LÅG — känd teknik\nAFFÄRSPOTENTIAL: OSÄKER — oprövad\nBudget (förslag): totalt 400 kr.\nStoppvillkor: ingen kund på 8 veckor.\nNästa 3 tester: (1) Tio intervjuer (2) En landningssida';
const ide = (n, o) => ({ ide_id: U(n), titel: 'Idé ' + n, kalla: 'tobias', status: 'vantar_godkannande', kort, ronder: 1, max_ronder: 3, created_at: T, updated_at: T, domare_kod: 'KÖR', domare_utlatande: 'KÖR: rimligt', board_version: 2, board_kod: 'KÖR', board_sakerhet: 'medel', board_utlatande: UTL, board_sha: SHA, rond_uppdrag: [], ...o });
const korad = (n, o) => ({ kalla: 'ide', id: U(n), niva: 'projekt', project_id: null, projekt: null, rubrik: 'Idé ' + n, beskrivning: UTL, prioritet: 'normal', forfaller_at: null, belopp_sek: 500, skapad_at: T, svar: 'zeus_ide_besluta', ...o });
const bas = () => ({
  zeus_ide_status: [ide(1), ide(6, { titel: 'Lokal pantinsamling' }),
    ide(4, { status: 'godkand', project_id: U(50), budget_bygge_sek: 100, budget_verktyg_sek: 0, budget_annonser_sek: 0, budget_utskick_sek: 0, mandat: ['publicera'], acceptanskriterier: ['Ett', 'Två', 'Tre'] })],
  zeus_ide_underlag_status: [],
  // Kön: två idéer som finns i listan och en (99) som inte gör det, t.ex. raderad sedan kön lästes.
  zeus_beslutsko: [korad(6, { rubrik: 'Lokal pantinsamling' }), korad(1), korad(99, { rubrik: 'Försvunnen idé' })],
});

function setup(data, { confirmSvar = true } = {}) {
  const noder = new Map(), anrop = [], fragor = [], lyssnare = [], rullat = [], fokus = [], adresser = [];
  const nod = (id) => {
    if (!noder.has(id)) {
      const n = { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() { fokus.push('#' + id); }, setAttribute() {}, removeAttribute() {},
        querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } };
      if (id === 'vy') {
        n.insertAdjacentHTML = (position, html) => {
          if (position === 'afterbegin') n.innerHTML = html + n.innerHTML;
          else if (position === 'beforeend') n.innerHTML += html;
          else assert.fail(position);
        };
        // Vyn är en sträng i provet. Det som länken behöver hitta (idékortet, beslutspanelen, meddelandet) läses ur
        // strängen, och rullning och fokus antecknas.
        const mal = (namn, idId) => ({ scrollIntoView(o) { rullat.push([namn, idId, o]); }, setAttribute() {}, focus(o) { fokus.push([namn, idId, o]); } });
        n.querySelectorAll = (sel) => {
          if (sel !== '[data-ide-kort]') return [];
          return [...n.innerHTML.matchAll(/<article class="kort ide-kort" data-ide-kort="([^"]+)"[\s\S]*?<\/article>/g)].map((m) => {
            const panel = m[0].includes('data-ide-beslutspanel');
            const rubrik = mal(panel ? 'panelrubrik' : 'kortrubrik', m[1]);
            const p = { ...mal('panel', m[1]), querySelector: () => rubrik };
            return { dataset: { ideKort: m[1] }, ...mal('kort', m[1]), querySelector: (s) => s === '[data-ide-beslutspanel]' ? (panel ? p : null) : rubrik };
          });
        };
        n.querySelector = (sel) => {
          if (sel === '.of-skal') return n.innerHTML.includes('class="of-skal"') ? {} : null;
          return sel === '#ideLankStatus' && n.innerHTML.includes('id="ideLankStatus"') ? mal('meddelande', null) : null;
        };
      }
      noder.set(id, n);
    }
    return noder.get(id);
  };
  const fraga = (tabell) => {
    const q = { filter: [], range: null };
    const k = {
      select() { return k; }, order() { return k; }, limit() { return k; }, in() { return k; },
      neq(c, v) { q.filter.push(['neq', c, v]); return k; },
      range(a, b) { q.range = [a, b]; return k; },
      eq(c, v) { q.filter.push(['eq', c, v]); return k; },
      like() { return k; },
      then(f, r) {
        anrop.push(['las', tabell]);
        let rader = (data[tabell] || []).filter((x) => q.filter.every(([op, c, v]) => op === 'neq' ? x[c] !== v : x[c] === v));
        const count = rader.length;
        if (q.range) rader = rader.slice(q.range[0], q.range[1] + 1);
        return Promise.resolve({ data: JSON.parse(JSON.stringify(rader)), count, error: null }).then(f, r);
      },
    };
    return k;
  };
  const sb = { auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: fraga,
    rpc: async (n, a) => { anrop.push(['rpc', n, a]); return { data: null, error: { message: 'okänt anrop' } }; } };
  const ctx = { createClient: () => sb, Blob,
    document: { getElementById: nod, addEventListener(typ, f) { lyssnare.push([typ, f]); }, hidden: false, title: '', activeElement: null },
    window: { addEventListener() {} }, location: { hash: '#ideer', href: 'https://kb.test/v3/#ideer' },
    history: { replaceState(a, b, adress) { adresser.push(adress); ctx.location.hash = adress; } },
    setInterval() {}, setTimeout() {}, clearTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }),
    URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vy=vyIdeer;this.BYGGDA=BYGGDA;this.RUTT=RUTT;this.kort=beslutKort;this.parse=tolkaHash;this.oppna=ideOppnaLank;this.visaRutt=visaRutt;this.vantarAtgard=vantarKoAtgard;'
    + 'this.tillstand=()=>({valdId:ideValdId,flik:ideFlik,lank:ideLankMeddelande,mal:ideRullaMal,redigerar:ideRedigerar});'
    + 'this.satt=(o)=>{if("rutt" in o)aktuellRutt=o.rutt;if("redigerar" in o)ideRedigerar=o.redigerar;if("upptagen" in o)ideUpptagen=o.upptagen;};', ctx);
  // Ett klick går till alla lyssnare på document, som i webbläsaren.
  const klick = (dataset, handelse = {}) => {
    const t = { dataset, hasAttribute: () => false };
    const e = { stoppad: false, preventDefault() { e.stoppad = true; }, button: 0, target: { closest: (sel) => sel.includes('[data-ide-oppna]') ? t : null }, ...handelse };
    for (const [typ, f] of lyssnare) if (typ === 'click') f(e);
    return e;
  };
  const tom = async () => { for (let i = 0; i < 40; i++) await new Promise((r) => setImmediate(r)); };
  const las = (t) => anrop.filter((a) => a[0] === 'las' && a[1] === t).length;
  return { ctx, lyssnare, nod, anrop, fragor, rullat, fokus, adresser, klick, tom, las, h: () => nod('vy').innerHTML };
}

(async () => {
  // ---- (a) länken pekar på idén ----
  let s = setup(bas());
  const k = s.ctx.kort(korad(6, { rubrik: 'Lokal pantinsamling' }));
  assert(k.includes('<a href="#ideer/' + U(6) + '" data-ide-oppna="' + U(6) + '">Öppna idén →</a>'), 'länken bär idéns id: ' + k.slice(k.indexOf('<a href')).slice(0, 160));
  assert(!k.includes('href="#ideer"'), 'länken är inte längre en ren #ideer');
  // Ett id som inte är ett UUID skrivs aldrig i adressen eller i data-attributet; länken går då till Idéer.
  const elak = s.ctx.kort(korad(6, { id: 'x"><script>alert(1)</script>' }));
  assert(elak.includes('<a href="#ideer">Öppna idén →</a>') && !elak.includes('data-ide-oppna') && !elak.includes('<script>'), 'ogiltigt id: ingen adress med id, inget skript');
  // Andra köer är oförändrade.
  assert(s.ctx.kort(korad(6, { kalla: 'budget', svar: 'zeus_budget_besluta' })).includes('href="/v2/#pengar"'), 'budgetkortet länkar som förut');
  assert(!s.ctx.kort(korad(6, { kalla: 'budget', svar: 'zeus_budget_besluta' })).includes('data-ide-oppna'), 'bara idékort bär idéns id');
  assert.equal(s.ctx.vantarAtgard(korad(6)).lankar[0].url, '#ideer/' + U(6), 'Väntar på dig länkar till samma idé');
  // Adressen tolkas: Idéer med idén, och en ren #ideer är som förut.
  let t = s.ctx.parse('#ideer/' + U(6));
  assert.equal(t.rutt.id, 'ideer'); assert.equal(t.ide, U(6)); assert.equal(t.projekt, null);
  t = s.ctx.parse('#ideer');
  assert.equal(t.rutt.id, 'ideer'); assert.equal(t.ide, undefined, 'utan id öppnas ingen idé');
  assert.equal(s.ctx.parse('#ideer/skrap').rutt.id, 'ideer', 'en trasig idéadress hamnar på Idéer (med meddelande), inte tyst på Hem');
  assert.equal(s.ctx.parse('#nonsens').rutt.id, 'idag', 'övriga okända adresser hamnar på Idag');

  // ---- (b) klick på Idéer-sidan ----
  s.ctx.satt({ rutt: s.ctx.RUTT.ideer });
  await s.ctx.BYGGDA.ideer(); await s.tom();
  let h = s.h();
  // Fas 2+3 (Tobias 2026-12-07): Idéer nås under Projekt och har ingen egen flikrad; "Behöver dig i X" är borttagen.
  // Idéformuläret står före områdets sammanfattning (Läget i dag).
  const ny = h.indexOf('>Ny idé</summary>'), oversikt = h.indexOf('<h2>Läget i dag</h2>');
  assert(ny >= 0 && oversikt > ny, 'idéformuläret före områdets sammanfattning');
  assert(!h.includes('<nav class="of-flikar"') && !h.includes('Behöver dig i'), 'ingen flikrad och ingen "Behöver dig i" på Idéer');
  // Kortet med "Öppna idén" står inte längre i en ruta på Idéer (fas 2+3); samma kort ritas i Beslutskön och på Idag.
  assert(s.ctx.kort(korad(6, { rubrik: 'Lokal pantinsamling' })).includes('<a href="#ideer/' + U(6) + '" data-ide-oppna="' + U(6) + '">Öppna idén →</a>'), 'beslutskortet länkar till idén');
  assert.equal(s.ctx.tillstand().valdId, U(1), 'först visas den första väntande idén');
  assert(h.includes('<section class="ide-panel" data-ide-beslutspanel aria-label="Ditt beslut"><h3 tabindex="-1">Ditt beslut</h3>'), 'beslutspanelen går att rulla till och rubriken kan få fokus');
  assert(h.includes('data-ide-godkann-knapp') && h.includes('data-ide-atgard="avsla" data-ide-id="' + U(1) + '"'), 'beslutsknapparna finns i panelen');
  assert.equal(s.rullat.length, 0, 'ingen rullning utan klick');

  let e = s.klick({ ideOppna: U(6) });
  assert.equal(e.stoppad, true, 'på Idéer-sidan tar klicket hand om länken (adressen skulle inte ändras av sig själv)');
  await s.tom();
  assert.equal(s.ctx.tillstand().valdId, U(6), 'idén är vald');
  assert.equal(s.ctx.tillstand().flik, 'vantar', 'i rätt flik');
  h = s.h();
  assert(h.includes('data-ide-kort="' + U(6) + '"') && h.includes('data-ide-atgard="avsla" data-ide-id="' + U(6) + '"') && h.includes('data-ide-form="godkann" data-ide-id="' + U(6) + '"'), 'idén visas med Godkänn och Avslå');
  assert(h.includes('<h2>Läget i dag</h2>') && !h.includes('Behöver dig i'), 'områdessidan ligger kvar efter valet');
  const paneler = s.rullat.filter((r) => r[0] === 'panel' && r[1] === U(6));
  assert(paneler.length >= 2, 'rullar till beslutspanelen direkt och en gång till när skalet lagts tillbaka: ' + JSON.stringify(s.rullat));
  assert.equal(paneler[0][2].block, 'start');
  assert(s.fokus.some((f) => f[0] === 'panelrubrik' && f[1] === U(6) && f[2]?.preventScroll === true), 'fokus på panelens rubrik: ' + JSON.stringify(s.fokus));
  assert.equal(s.ctx.tillstand().mal, null, 'målet släpps när rullningen är gjord, så att nästa omritning inte rullar');
  assert.deepEqual(s.adresser, ['#ideer/' + U(6)], 'adressen pekar på idén utan sidbyte');

  // Samma idé igen: ingen omläsning och ingen omritning (osparade fält står kvar), men klicket syns ändå.
  let lasta = s.anrop.length, fore = s.rullat.length;
  s.ctx.satt({ redigerar: true });
  e = s.klick({ ideOppna: U(6) }); await s.tom();
  assert.equal(e.stoppad, true);
  assert.equal(s.anrop.length, lasta, 'redan vald idé läses inte om');
  assert.equal(s.fragor.length, 0, 'ingen fråga om osparade fält när idén inte byts');
  assert.equal(s.ctx.tillstand().redigerar, true, 'osparade beslutsfält står kvar');
  assert(s.rullat.length > fore && s.rullat.at(-1)[0] === 'panel' && s.rullat.at(-1)[1] === U(6), 'klicket rullar till panelen också när idén redan visas');

  // Skydd 1: osparade beslutsfält. Nej på frågan byter inte idé.
  s = setup(bas(), { confirmSvar: false });
  s.ctx.satt({ rutt: s.ctx.RUTT.ideer });
  await s.ctx.BYGGDA.ideer(); await s.tom();
  s.ctx.satt({ redigerar: true });
  s.klick({ ideOppna: U(6) }); await s.tom();
  assert.deepEqual(s.fragor, ['Byt idé och kasta osparade beslutsfält?'], 'samma fråga som vid val i listan');
  assert.equal(s.ctx.tillstand().valdId, U(1), 'nej: idén byts inte');
  assert.equal(s.ctx.tillstand().redigerar, true);
  assert.equal(s.rullat.length, 0);
  // Skydd 2: en pågående skrivning. Valet ändras inte, och ägaren får veta varför.
  s.ctx.satt({ redigerar: false, upptagen: true });
  s.klick({ ideOppna: U(6) }); await s.tom();
  assert.equal(s.ctx.tillstand().valdId, U(1), 'ideUpptagen: idén byts inte');
  assert(s.h().includes('id="ideLankStatus"') && s.h().includes('En åtgärd pågår.'), 'pågående skrivning: meddelande');
  assert(s.rullat.some((r) => r[0] === 'meddelande'), 'vyn rullar till meddelandet');
  s.ctx.satt({ upptagen: false });

  // En idé i en annan flik (godkänd): fliken byts och vyn rullar till idékortet.
  s = setup(bas());
  s.ctx.satt({ rutt: s.ctx.RUTT.ideer });
  await s.ctx.BYGGDA.ideer(); await s.tom();
  s.klick({ ideOppna: U(4) }); await s.tom();
  assert.equal(s.ctx.tillstand().valdId, U(4)); assert.equal(s.ctx.tillstand().flik, 'godkand', 'rätt flik för idén');
  assert(s.rullat.some((r) => r[0] === 'kort' && r[1] === U(4)) && s.fokus.some((f) => f[0] === 'kortrubrik' && f[1] === U(4)), 'utan beslutspanel: idékortet och dess rubrik');

  // På en annan sida, och vid klick som öppnar en ny flik, gäller länkens adress.
  s = setup(bas());
  s.ctx.satt({ rutt: s.ctx.RUTT.beslut });
  e = s.klick({ ideOppna: U(6) }); await s.tom();
  assert.equal(e.stoppad, false, 'från en annan sida navigerar länken själv till #ideer/<id>');
  assert.equal(s.las('zeus_ide_status'), 0);
  s.ctx.satt({ rutt: s.ctx.RUTT.ideer });
  e = s.klick({ ideOppna: U(6) }, { ctrlKey: true }); await s.tom();
  assert.equal(e.stoppad, false, 'ctrl-klick öppnar adressen i en ny flik');

  // Från en annan sida: adressen #ideer/<id> ritar Idéer och öppnar idén.
  s = setup(bas());
  s.ctx.location.hash = '#ideer/' + U(6);
  await s.ctx.visaRutt('#ideer/' + U(6), true); await s.tom();
  assert.equal(s.ctx.tillstand().valdId, U(6), 'adressen väljer idén');
  assert(s.h().includes('data-ide-form="godkann" data-ide-id="' + U(6) + '"') && s.h().includes('<h2>Läget i dag</h2>'), 'idén visas med beslutsformuläret under områdessidan');
  assert(s.rullat.some((r) => r[0] === 'panel' && r[1] === U(6)), 'och vyn rullar till beslutspanelen');
  assert(s.fokus.findLastIndex((f) => f[0] === 'panelrubrik') > s.fokus.lastIndexOf('#innehall'), 'fokus hamnar på panelens rubrik, inte på sidans innehåll');
  assert.deepEqual(s.adresser, [], 'adressen var redan idéns');

  // ---- (c) okänd idé ----
  s = setup(bas());
  s.ctx.satt({ rutt: s.ctx.RUTT.ideer });
  await s.ctx.BYGGDA.ideer(); await s.tom();
  lasta = s.las('zeus_ide_status');
  e = s.klick({ ideOppna: U(99) }); await s.tom();
  assert.equal(e.stoppad, true);
  h = s.h();
  assert(/<p class="ide-fel" role="alert" id="ideLankStatus" tabindex="-1">Idén finns inte i idélistan\. Den kan vara raderad eller redan avgjord\./.test(h), 'okänd idé: tydligt meddelande');
  assert.equal(s.las('zeus_ide_status'), lasta + 1, 'listan läses om en gång innan idén sägs saknas');
  assert.equal(s.ctx.tillstand().valdId, U(1), 'den visade idén är kvar');
  assert(s.rullat.some((r) => r[0] === 'meddelande') && s.fokus.some((f) => f[0] === 'meddelande'), 'vyn rullar till meddelandet och ger det fokus');
  assert.deepEqual(s.adresser, [], 'adressen ändras inte för en idé som inte finns');
  // Meddelandet försvinner när en idé som finns öppnas.
  s.klick({ ideOppna: U(6) }); await s.tom();
  assert(!s.h().includes('id="ideLankStatus"') && s.ctx.tillstand().valdId === U(6), 'meddelandet tas bort när en idé öppnas');
  // En trasig adress ger också ett meddelande, och texten escapas inte in i sidan.
  s = setup(bas());
  await s.ctx.visaRutt('#ideer/<img src=x onerror=alert(1)>', true); await s.tom();
  assert(s.h().includes('Länken pekar inte på en idé.') && !s.h().includes('<img src=x'), 'trasig adress: meddelande, inget av adressen i sidan');
  assert.equal(s.ctx.tillstand().valdId, U(1));

  // ---- (d) fel i områdesskalet avbryter inte ritningen ----
  // ofAterlaggOmrade kan kasta synkront; Promise.resolve(f()) hade låtit felet avbryta ideRita() efter att vyn skrivits.
  s = setup(bas());
  s.ctx.satt({ rutt: s.ctx.RUTT.ideer });
  await s.ctx.BYGGDA.ideer(); await s.tom();
  vm.runInContext('ofAterlaggOmrade=function(){throw new Error("synkront fel")}', s.ctx);
  assert.equal(vm.runInContext('typeof ofAterlaggOmrade', s.ctx), 'function');
  const rad = await s.ctx.oppna(U(6)).then((r) => ['ok', r], (er) => ['kastade', er.message]); await s.tom();
  assert.deepEqual(rad, ['ok', true], 'synkront fel i ofAterlaggOmrade avbryter inte öppnandet: ' + JSON.stringify(rad));
  assert.equal(s.ctx.tillstand().valdId, U(6));
  assert.equal(s.ctx.tillstand().mal, null, 'ideRita fullföljs: målet släpps efter den sista rullningen');
  assert(s.rullat.some((r) => r[0] === 'panel' && r[1] === U(6)), 'och vyn rullar till panelen');

  // ---- (e) adressen följer valet ----
  s = setup(bas());
  s.ctx.satt({ rutt: s.ctx.RUTT.ideer });
  await s.ctx.BYGGDA.ideer(); await s.tom();
  s.klick({ ideOppna: U(6) }); await s.tom();
  assert.equal(s.ctx.location.hash, '#ideer/' + U(6));
  const dataset = (d) => ({ dataset: d, hasAttribute: () => false });
  const klickaLista = (sel, d) => { const t = dataset(d), e = { preventDefault() {}, button: 0, target: { closest: (x) => x.includes(sel) ? t : null } }; for (const [typ, f] of s.lyssnare) if (typ === 'click') f(e); };
  const lyssnare0 = s.adresser.length, ruttanrop = s.anrop.length;
  // Väljer en annan idé i listan.
  klickaLista('[data-ide-valj]', { ideValj: U(1) }); await s.tom();
  assert.equal(s.ctx.tillstand().valdId, U(1));
  assert.equal(s.ctx.location.hash, '#ideer/' + U(1), 'adressen följer en annan vald idé');
  assert.deepEqual(s.adresser.slice(lyssnare0), ['#ideer/' + U(1)], 'replaceState, ingen ny ruttning');
  // Byter flik: ingen idé vald, adressen är #ideer.
  klickaLista('[data-ide-flik]', { ideFlik: 'godkand' }); await s.tom();
  assert.equal(s.ctx.tillstand().flik, 'godkand');
  assert.equal(s.ctx.location.hash, '#ideer', 'flikbyte utan vald idé: adressen är #ideer');
  // Omladdning med den adressen öppnar ingen gammal idé.
  assert.equal(s.ctx.parse(s.ctx.location.hash).ide, undefined);
  // Ingen ny ruttning: replaceState är det enda som rör adressen (ingen hashchange i provet, och inga skrivande anrop).
  assert(!s.anrop.slice(ruttanrop).some((a) => a[0] === 'rpc'), 'inga skrivande anrop');
  // På en annan sida rörs adressen inte.
  s = setup(bas());
  s.ctx.satt({ rutt: s.ctx.RUTT.ideer });
  await s.ctx.BYGGDA.ideer(); await s.tom();
  s.ctx.location.hash = '#gammal/beslut';
  const fore2 = s.adresser.length;
  vm.runInContext('ideValj("' + U(6) + '")', s.ctx); await s.tom();
  assert.equal(s.adresser.length, fore2, 'utanför #ideer ändras inte adressen');
  assert.equal(s.ctx.location.hash, '#gammal/beslut');

  // ---- (f) tom adress #ideer/ ----
  s = setup(bas());
  s.ctx.location.hash = '#ideer/';
  await s.ctx.visaRutt('#ideer/', true); await s.tom();
  h = s.h();
  assert(!h.includes('Länken pekar inte på en idé') && !h.includes('id="ideLankStatus"'), 'tom adress: inget länkmeddelande');
  assert(h.includes('<h2>Läget i dag</h2>') && h.includes('data-ide-flik'), 'tom adress visar vanliga Idéer');
  assert.equal(s.ctx.tillstand().valdId, U(1), 'som #ideer: första väntande idén');
  assert.equal(s.ctx.tillstand().lank, '');

  console.log('test-v3-ide-oppna-lank: ok');
})().catch((e) => { console.error(e); process.exit(1); });
