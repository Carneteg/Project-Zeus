// Koordinatorns puls: sammanställer PR-kön, CI-hälsa och "vad som väntar på vem"
// och uppdaterar en fast kommentar i pulsjournalen (issue "Koordinatorns puls").
// Vid meningsfulla förändringar postas dessutom en ny rad i issuen (notiser).
// Läser bara repot; skriver bara issue-kommentarer. Stoppar aldrig något.
const TOKEN = process.env.GH_TOKEN;
const REPO = process.env.GITHUB_REPOSITORY;
if (!TOKEN || !REPO) { console.error('GH_TOKEN eller GITHUB_REPOSITORY saknas'); process.exit(1); }
const [OWNER, NAME] = REPO.split('/');
const API = 'https://api.github.com';
const TITEL = 'Koordinatorns puls';
const MARKOR = '<!-- zeus-koordinatorpuls -->';
const FELSLUT = ['failure', 'cancelled', 'timed_out', 'action_required', 'stale', 'startup_failure'];

async function api(path, opts = {}) {
  const r = await fetch(`${API}${path}`, {
    ...opts,
    headers: {
      Authorization: `Bearer ${TOKEN}`,
      Accept: 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      ...(opts.headers || {}),
    },
  });
  if (!r.ok) throw new Error(`${opts.method || 'GET'} ${path} → HTTP ${r.status}`);
  return r.json();
}

// Felaktig kommentarsläsning får inte tolkas som att botkommentaren saknas.
function pulsKommentarer(svar) {
  if (!Array.isArray(svar) || svar.some(c => !c || typeof c.body !== 'string')) {
    throw new Error('Pulsjournalens kommentarer kunde inte verifieras; ingen kommentar skrivs.');
  }
  return svar;
}

// Bara den tidigare sektionen utan checkfel är notifieringshistorik.
// Äldre rubrik stöds vid införande; övriga tabeller är inga rena utfall.
function pulsTidigareUtanCheckfel(body) {
  const nummer = new Set();
  const rubriker = new Set(['### Utan fel i lästa kontroller', '### Klara att granska/merga']);
  let läser = false;
  for (const rad of body.split(/\r?\n/)) {
    if (/^#{1,6}\s/.test(rad)) {
      läser = rubriker.has(rad.trim());
      continue;
    }
    if (läser) {
      const träff = /^\| #([1-9]\d*) \|/.exec(rad);
      if (träff && Number.isSafeInteger(Number(träff[1]))) nummer.add(Number(träff[1]));
    }
  }
  return nummer;
}

function alder(iso) {
  const h = Math.round((Date.now() - Date.parse(iso)) / 3600000);
  if (h < 1) return 'nyss';
  if (h < 24) return `${h} h`;
  return `${Math.round(h / 24)} d`;
}

async function prStatus(pr) {
  const checks = await api(`/repos/${OWNER}/${NAME}/commits/${pr.head.sha}/check-runs?per_page=100`);
  const rader = (checks && Array.isArray(checks.check_runs)) ? checks.check_runs : [];
  const avslutade = rader.filter(c => c && c.status === 'completed');
  const kändaSlut = ['success', 'skipped', 'neutral', ...FELSLUT];
  // Ett tomt, trunkerat eller okänt svar bevisar aldrig grönt kontrollunderlag.
  const okänd = !checks || rader.length === 0 || checks.total_count !== rader.length
    || rader.some(c => !c || (c.status === 'completed' ? !kändaSlut.includes(c.conclusion)
      : !['queued', 'in_progress', 'waiting', 'pending', 'requested'].includes(c.status)));
  return { antal: rader.length,
    gröna: avslutade.filter(c => c.conclusion === 'success').length,
    hoppade: avslutade.filter(c => c.conclusion === 'skipped').length,
    neutrala: avslutade.filter(c => c.conclusion === 'neutral').length,
    röda: avslutade.filter(c => FELSLUT.includes(c.conclusion)).length,
    väntar: rader.filter(c => c && ['queued', 'in_progress', 'waiting', 'pending', 'requested'].includes(c.status)).length,
    okänd };
}

async function main() {
  const nu = new Date();
  const prs = await api(`/repos/${OWNER}/${NAME}/pulls?state=open&per_page=50&sort=updated&direction=desc`);
  const rader = [];
  for (const pr of prs) {
    const st = await prStatus(pr);
    rader.push({ pr, st });
  }
  const körningar = await api(`/repos/${OWNER}/${NAME}/actions/runs?branch=main&per_page=10`);
  const senasteMain = körningar.workflow_runs
    .filter(r => r.event === 'push')
    .slice(0, 3)
    .map(r => ({ namn: r.name, slut: r.conclusion, tid: r.created_at }));

  const utanCheckfel = rader.filter(x => !x.st.okänd && x.st.röda === 0 && x.st.väntar === 0);
  const okända = rader.filter(x => x.st.okänd);
  const väntarCI = rader.filter(x => x.st.väntar > 0);
  const medFel = rader.filter(x => x.st.röda > 0);
  const utkast = rader.filter(x => x.pr.draft);
  const smutsiga = rader.filter(x => x.pr.mergeable_state === 'dirty');

  const tid = nu.toISOString().replace('T', ' ').slice(0, 16) + ' UTC';
  const prRad = x => `| #${x.pr.number} | ${x.pr.title.slice(0, 60)} | ${x.pr.head.ref.split('/')[0]} | ${x.st.gröna}/${x.st.antal} lyckade; ${x.st.hoppade} överhoppade; ${x.st.neutrala} neutrala${x.st.okänd ? "; underlag okänt" : ""} | ${alder(x.pr.updated_at)} |`;
  let md = `${MARKOR}\n## Koordinatorns puls · ${tid}\n\n`;
  md += `**${prs.length} öppna PR:ar i läst utsnitt** · ${utanCheckfel.length} utan fel i lästa kontroller · ${okända.length} med okänt kontrollunderlag · ${väntarCI.length} väntar på CI · ${medFel.length} med rött · ${utkast.length} utkast\n\n`;
  if (utanCheckfel.length) {
    md += `### Utan fel i lästa kontroller\n\n| PR | Titel | Gren | CI | Ålder |\n|---|---|---|---|---|\n`;
    md += utanCheckfel.map(prRad).join('\n') + '\n\n';
  }
  md += 'Kontrollöversikten bedömer inte mergeklarhet. Obligatoriska jobb, commit-statusar, säkerhetsfynd, versionsbundna kvalitetsbevis och ägarbeslut måste verifieras separat. Överhoppade och neutrala jobb är inte lyckade tester.\n\n';
  if (okända.length) {
    md += `### Okänt kontrollunderlag\n\n| PR | Titel | Gren | CI | Ålder |\n|---|---|---|---|---|\n`;
    md += okända.map(prRad).join('\n') + '\n\n';
  }
  if (medFel.length) {
    md += `### Med röda checkar\n\n| PR | Titel | Gren | CI | Ålder |\n|---|---|---|---|---|\n`;
    md += medFel.map(prRad).join('\n') + '\n\n';
  }
  if (smutsiga.length) {
    md += `### Konflikt/ej uppdaterade mot main\n\n| PR | Titel | Gren | CI | Ålder |\n|---|---|---|---|---|\n`;
    md += smutsiga.map(prRad).join('\n') + '\n\n';
  }
  if (utkast.length) {
    md += `### Utkast\n\n| PR | Titel | Gren | CI | Ålder |\n|---|---|---|---|---|\n`;
    md += utkast.map(prRad).join('\n') + '\n\n';
  }
  md += `### Main: pushkörningar bland de tio senaste körningarna\n\n` + (senasteMain.length ? senasteMain.map(r => `- ${r.slut === 'success' ? 'Lyckad' : FELSLUT.includes(r.slut) ? 'Fel eller avbruten' : 'Pågår eller okänt utfall'}: ${r.namn} (${alder(r.tid)})`).join('\n') : 'Ingen pushkörning finns i utsnittet. CI på aktuell main är inte verifierad här.');
  md += `\n\n_Passet är rent läsande och skriver bara här. Det stoppar eller ändrar inget. Schemat är timvis; nästa faktiska körning och leverans är inte verifierade här._`;

  // Hitta eller skapa pulsjournalen
  const sök = await api(`/search/issues?q=${encodeURIComponent(`repo:${OWNER}/${NAME} is:issue is:open "${TITEL}" in:title`)}`);
  let issue = sök.items.find(i => i.title === TITEL);

  // Läs förra pulskommentaren för att se om något väsentligt ändrats
  let förraUtanCheckfel = new Set();
  if (issue) {
    const kommentarer = pulsKommentarer(await api(`/repos/${OWNER}/${NAME}/issues/${issue.number}/comments?per_page=100`));
    const fast = [...kommentarer].reverse().find(c => c.body.includes(MARKOR));
    if (fast) förraUtanCheckfel = pulsTidigareUtanCheckfel(fast.body);
  }
  if (!issue) {
    issue = await api(`/repos/${OWNER}/${NAME}/issues`, {
      method: 'POST',
      body: JSON.stringify({
        title: TITEL,
        body: 'Koordinatorns timpass: PR-kö, CI-hälsa och vad som väntar på vem. Den fasta pulsraden uppdateras varje timme; nya rader postas bara vid förändringar som kräver uppmärksamhet. Passet stoppar eller ändrar aldrig något — det rapporterar bara.',
      }),
    });
  }

  // Uppdatera eller skapa den fasta pulskommentaren
  const kommentarer2 = pulsKommentarer(await api(`/repos/${OWNER}/${NAME}/issues/${issue.number}/comments?per_page=100`));
  const befintlig = [...kommentarer2].reverse().find(c => c.body.includes(MARKOR));
  if (befintlig) {
    await api(`/repos/${OWNER}/${NAME}/issues/comments/${befintlig.id}`, { method: 'PATCH', body: JSON.stringify({ body: md }) });
  } else {
    await api(`/repos/${OWNER}/${NAME}/issues/${issue.number}/comments`, { method: 'POST', body: JSON.stringify({ body: md }) });
  }

  // Notisrad bara vid meningsfull förändring
  const nyaUtanCheckfel = utanCheckfel.filter(x => !förraUtanCheckfel.has(x.pr.number));
  const mainRött = senasteMain.some(r => FELSLUT.includes(r.slut));
  const notiser = [];
  for (const x of nyaUtanCheckfel) notiser.push(`- PR #${x.pr.number} "${x.pr.title.slice(0, 60)}" har inga fel i det lästa kontrollunderlaget; mergevillkor är inte bedömda (${x.pr.head.ref.split('/')[0]}).`);
  for (const x of medFel) notiser.push(`- PR #${x.pr.number} "${x.pr.title.slice(0, 60)}" har röda checkar — rättning krävs.`);
  if (mainRött) notiser.push('- En läst pushkörning på main har fel eller är avbruten.');
  if (notiser.length) {
    await api(`/repos/${OWNER}/${NAME}/issues/${issue.number}/comments`, {
      method: 'POST',
      body: JSON.stringify({ body: `**Pulsnotis ${tid}**\n\n${notiser.join('\n')}` }),
    });
  }
  console.log(`Puls klar: ${prs.length} PR:ar, ${utanCheckfel.length} utan lästa checkfel, ${okända.length} okända, ${medFel.length} röda, notiser: ${notiser.length}`);
}

main().catch(e => { console.error(e.message); process.exit(1); });
