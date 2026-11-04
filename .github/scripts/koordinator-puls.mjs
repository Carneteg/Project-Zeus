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

function alder(iso) {
  const h = Math.round((Date.now() - Date.parse(iso)) / 3600000);
  if (h < 1) return 'nyss';
  if (h < 24) return `${h} h`;
  return `${Math.round(h / 24)} d`;
}

async function prStatus(pr) {
  const checks = await api(`/repos/${OWNER}/${NAME}/commits/${pr.head.sha}/check-runs?per_page=100`);
  const kör = checkRuns => {
    const antal = checks.check_runs.length;
    const gröna = checks.check_runs.filter(c => c.conclusion === 'success').length;
    const röda = checks.check_runs.filter(c => ['failure', 'cancelled', 'timed_out'].includes(c.conclusion)).length;
    const väntar = checks.check_runs.filter(c => c.status !== 'completed').length;
    return { antal, gröna, röda, väntar };
  };
  return kör(checks);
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

  const klaraAttMerga = rader.filter(x => !x.pr.draft && x.st.röda === 0 && x.st.väntar === 0 && x.pr.mergeable_state !== 'dirty');
  const väntarCI = rader.filter(x => x.st.väntar > 0);
  const medFel = rader.filter(x => x.st.röda > 0);
  const utkast = rader.filter(x => x.pr.draft);
  const smutsiga = rader.filter(x => x.pr.mergeable_state === 'dirty');

  const tid = nu.toISOString().replace('T', ' ').slice(0, 16) + ' UTC';
  const prRad = x => `| #${x.pr.number} | ${x.pr.title.slice(0, 60)} | ${x.pr.head.ref.split('/')[0]} | ${x.st.gröna}/${x.st.antal} gröna | ${alder(x.pr.updated_at)} |`;
  let md = `${MARKOR}\n## Koordinatorns puls · ${tid}\n\n`;
  md += `**${prs.length} öppna PR:ar** · ${klaraAttMerga.length} klara att merga · ${väntarCI.length} väntar på CI · ${medFel.length} med rött · ${utkast.length} utkast\n\n`;
  if (klaraAttMerga.length) {
    md += `### Klara att granska/merga\n\n| PR | Titel | Gren | CI | Ålder |\n|---|---|---|---|---|\n`;
    md += klaraAttMerga.map(prRad).join('\n') + '\n\n';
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
  md += `### CI på main (senaste pusharna)\n\n` + senasteMain.map(r => `- ${r.slut === 'success' ? '✅' : '❌'} ${r.namn} (${alder(r.tid)})`).join('\n');
  md += `\n\n_Passet är rent läsande och skriver bara här. Det stoppar eller ändrar inget. Nästa puls om en timme._`;

  // Hitta eller skapa pulsjournalen
  const sök = await api(`/search/issues?q=${encodeURIComponent(`repo:${OWNER}/${NAME} is:issue is:open "${TITEL}" in:title`)}`);
  let issue = sök.items.find(i => i.title === TITEL);

  // Läs förra pulskommentaren för att se om något väsentligt ändrats
  let förraKlara = new Set();
  if (issue) {
    const kommentarer = await api(`/repos/${OWNER}/${NAME}/issues/${issue.number}/comments?per_page=100`);
    const fast = [...kommentarer].reverse().find(c => c.body.includes(MARKOR));
    if (fast) {
      for (const m of fast.body.matchAll(/\| #(\d+) \|/g)) förraKlara.add(Number(m[1]));
    }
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
  const kommentarer2 = await api(`/repos/${OWNER}/${NAME}/issues/${issue.number}/comments?per_page=100`);
  const befintlig = [...kommentarer2].reverse().find(c => c.body.includes(MARKOR));
  if (befintlig) {
    await api(`/repos/${OWNER}/${NAME}/issues/comments/${befintlig.id}`, { method: 'PATCH', body: JSON.stringify({ body: md }) });
  } else {
    await api(`/repos/${OWNER}/${NAME}/issues/${issue.number}/comments`, { method: 'POST', body: JSON.stringify({ body: md }) });
  }

  // Notisrad bara vid meningsfull förändring
  const nyaKlara = klaraAttMerga.filter(x => !förraKlara.has(x.pr.number));
  const mainRött = senasteMain.some(r => r.slut !== 'success');
  const notiser = [];
  for (const x of nyaKlara) notiser.push(`- PR #${x.pr.number} "${x.pr.title.slice(0, 60)}" är grön och klar att granska/merga (${x.pr.head.ref.split('/')[0]}).`);
  for (const x of medFel) notiser.push(`- PR #${x.pr.number} "${x.pr.title.slice(0, 60)}" har röda checkar — rättning krävs.`);
  if (mainRött) notiser.push('- CI på main är röd på minst en av de tre senaste pusharna.');
  if (notiser.length) {
    await api(`/repos/${OWNER}/${NAME}/issues/${issue.number}/comments`, {
      method: 'POST',
      body: JSON.stringify({ body: `**Pulsnotis ${tid}**\n\n${notiser.join('\n')}` }),
    });
  }
  console.log(`Puls klar: ${prs.length} PR:ar, ${klaraAttMerga.length} klara, ${medFel.length} röda, notiser: ${notiser.length}`);
}

main().catch(e => { console.error(e.message); process.exit(1); });
