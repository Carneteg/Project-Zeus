// Läsmodell för Byggplan. Indata kommer från en granskad registerrevision.
// Inga privata texter, hämtningar eller behörighetsbeslut i klienten.
// En länk är en hänvisning. Själva granskningen sker vid källan.
function kbKravregister(data) {
  const sha = x => typeof x === 'string' && /^[a-f0-9]{40}$/.test(x);
  const lank = x => typeof x === 'string' &&
    /^https:\/\/github\.com\/Carneteg\/(?:Project-Zeus|Zeus-private)\/(?:blob\/[a-f0-9]{40}\/[A-Za-z0-9_./-]+(?:#L\d+(?:-L\d+)?)?|issues\/\d+#issuecomment-\d+|actions\/runs\/\d+\/job\/\d+)$/.test(x)
    && !x.includes('..');
  if (typeof data?.version !== 'string' || !/^R[1-9]\d*$/.test(data.version)
      || !sha(data.dokument) || !Array.isArray(data.rader)) return null;

  const bas = 'https://github.com/Carneteg/Zeus-private/blob/' + data.dokument
    + '/docs/zeus/kravregister/ZEUS-' + data.version + '.md';
  const f = data.faststallande;
  const rader = [];
  const antal = {verifierat:0, delprov:0, aterstar:0, okant:0, undantag:0, separat:0};
  const idn = new Set();
  const nycklar = new Set();
  let konflikt = false;

  for (const rad of data.rader) {
    if (typeof rad?.id !== 'string' || !/^Z[0-9]{3,}$/.test(rad.id)
        || idn.has(rad.id) || !Number.isSafeInteger(rad.revision) || rad.revision < 1) return null;
    idn.add(rad.id);
    let status = rad.status;
    let belagg = null;
    // Separata mål ska aldrig påverka den tekniska nämnaren.
    if (data.version === 'R2' && rad.id === 'Z046' && status !== 'separat') return null;
    if (status === 'separat' && !lank(rad.beslut)) return null;
    if ((status === 'undantag' || status === 'separat') && lank(rad.beslut)) {
      belagg = rad.beslut;
    } else if (status === 'verifierat' || status === 'undantag') {
      const k = rad.kvitto;
      if (status === 'verifierat' && k?.id === rad.id && k.revision === rad.revision
          && k.register === data.version && k.dokument === data.dokument
          && k.oberoende === true && lank(k.lank)) {
        belagg = k.lank;
      } else {
        status = 'okant';
        konflikt = true;
      }
    } else if (!['delprov', 'aterstar', 'okant'].includes(status)) {
      status = 'okant';
      konflikt = true;
    }
    // Beslutad mängd inkluderar även undantag så att en rad inte tyst kan försvinna.
    nycklar.add(rad.id + '@' + rad.revision + (['undantag', 'separat'].includes(status) ? ':' + status : ''));
    antal[status]++;
    rader.push({id:rad.id, revision:rad.revision, status, belagg,
      detalj:bas + '#' + rad.id.toLowerCase()});
  }

  const faststalld = !konflikt && f?.dokument === data.dokument && f.version === data.version
    && lank(f.beslut) && Array.isArray(f.nycklar) && f.nycklar.length === nycklar.size
    && new Set(f.nycklar).size === nycklar.size && f.nycklar.every(k => nycklar.has(k));
  const tillampliga = rader.length - antal.undantag - antal.separat;
  const tackning = faststalld && tillampliga > 0 && antal.okant === 0
    ? antal.verifierat + ' av ' + tillampliga : null;
  return {version:data.version, bas, rader, antal, tackning, beslut:faststalld ? f.beslut : null};
}

// Anropas bara i befintlig behörig vy. Privata detaljer öppnas via GitHub.
function kbKravregisterHtml(data) {
  const v = kbKravregister(data);
  if (!v) return '<p role="status">Kravregistret kunde inte läsas. Täckning okänd.</p>';
  if (!v.rader.length) return '<p role="status">Inga registrerade krav. Täckning okänd.</p>';
  const namn = {verifierat:'Verifierat', delprov:'Delbevis', aterstar:'Återstår',
    okant:'Okänt', undantag:'Ej tillämpligt', separat:'Separat mål'};
  const a = v.antal;
  const lista = v.rader.map(r => '<tr><th scope="row"><a href="' + r.detalj + '">'
    + r.id + '</a></th><td>' + r.revision + '</td><td>' + namn[r.status]
    + (r.belagg ? ' · <a href="' + r.belagg + '">' + (r.status === 'verifierat' ? 'Kvitto' : 'Beslut') + '</a>' : '')
    + '</td></tr>').join('');
  return '<section aria-label="Kravregister"><h2>Kravregister ' + v.version + '</h2>'
    + '<p>Täckning: ' + (v.tackning || 'okänd') + '. '
    + (v.beslut ? '<a href="' + v.beslut + '">Fastställd lista</a>' : 'Kravmängden är inte säkerställd.') + '</p>'
    + '<p>Verifierade: ' + a.verifierat + ' · Återstår: ' + (a.aterstar + a.delprov)
    + ' (varav delbevis: ' + a.delprov + ') · Okända: ' + a.okant + ' · Ej tillämpliga: ' + a.undantag + ' · Separata mål: ' + a.separat + '</p>'
    + '<p><a href="' + v.bas + '">Öppna hela underlaget</a>. Välj krav-ID för källa, ansvar, beroenden, klarkrav och bevis. Privat åtkomst krävs.</p>'
    + '<details><summary>Visa ' + v.rader.length + ' rader</summary><table><caption>Krav och bevisläge</caption>'
    + '<thead><tr><th scope="col">Krav</th><th scope="col">Rev.</th><th scope="col">Status</th></tr></thead>'
    + '<tbody>' + lista + '</tbody></table></details></section>';
}
