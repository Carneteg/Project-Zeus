#!/usr/bin/env python3
"""Provkör en hel byggplan mot Zeus spärrar innan något byggs (docs/zeus/PROVKORNING.md).

Verktyget rapporterar bara. Det är ingen spärr, skriver inget i G0 eller i projektrepot och gör inga modellanrop.

    python3 -m scripts.provkor_plan --sql-plan <plan-id>        SELECT-satsen som hämtar underlaget för en sparad plan
    python3 -m scripts.provkor_plan --sql-uppdrag <uppdrag-id>  samma för ett planförslag, även ett som nekats
    python3 -m scripts.provkor_plan --underlag u.json --repo <projektrepo> [--klara 1,2] [--json ut.json]

Databasens regler körs av databasen själv (SELECT mot rena funktioner). K1 (scripts/publiceringsgrind.py) och de låsta
kravproven körs på riktigt mot projektrepots filer. Resten är regler ur stopp som redan har inträffat.

Nivåer: stopp = en spärr eller byggaren säger nej; slut = delen kan byggas men projektet blir inte klart eller sidan
fungerar inte; risk = har stoppat förut eller går inte att avgöra i förväg; info = bör vara känt.
"""
import argparse
import fnmatch
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROT = Path(__file__).resolve().parents[1]
if str(ROT) not in sys.path:
    sys.path.insert(0, str(ROT))

from cloud import kravprov as kpm  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402
from scripts import publiceringsgrind as k1  # noqa: E402

NIVAER = ('stopp', 'slut', 'risk', 'info')
UUID = re.compile(r'[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}')

# Bara SELECT mot funktioner som är stable eller immutable. kallhinder prövas bara för en sparad plan, eftersom den
# läser planens rad. Ett förslag prövas mot repots filer här i stället.
SQL = """with kalla as (
{kalla}
), krav as (
  select f.krav from zeus_produktforslag f, kalla k where f.project_id = k.project_id and f.status = 'godkand'
   order by f.version desc limit 1
)
select jsonb_build_object(
  'plan', jsonb_build_object('id', k.id, 'version', k.version, 'status', k.status, 'delar', k.delar),
  'projekt', jsonb_build_object('slug', i.slug, 'repo', i.repo, 'k1', zeus_projektslut_krav_466(k.project_id)),
  'krav', coalesce((select krav from krav), '[]'::jsonb),
  'installningar', jsonb_build_object('kravprov', zeus_installning('kravprov.aktiv'),
    'byggbarhet', zeus_installning('byggbarhet.aktiv'), 'flodesprov', zeus_installning('flodesprov.aktiv')),
  'vercelignore_ok', zeus_byggorder_sokvag_ok('.vercelignore'),
  'klara', coalesce((select jsonb_agg(distinct o.del_nr) from zeus_byggorder o
                      where o.plan_id = k.id and o.status = 'godkand'), '[]'::jsonb),
  'db', (select jsonb_agg(jsonb_build_object('nr', d -> 'nr',
      'ogiltiga', (select coalesce(jsonb_agg(distinct v), '[]'::jsonb)
                     from unnest(array['sokvagar', 'nya', 'antaganden']) f,
                          jsonb_array_elements_text(case when jsonb_typeof(d -> f) = 'array' then d -> f
                                                         else '[]'::jsonb end) v
                    where not zeus_byggorder_sokvag_ok(v) and not (f = 'antaganden' and v ~ '\\s')),
      'kallhinder', {kallhinder},
      'obyggbar', zeus_byggdel_obyggbar_regler_436(d || jsonb_build_object('nya', (
         -- som i zeus_byggdel_kallhinder: tidigare delars nya filer räknas också
         select coalesce(jsonb_agg(v), '[]'::jsonb) from jsonb_array_elements(k.delar) with ordinality y(e, m),
                jsonb_array_elements_text(case when jsonb_typeof(e -> 'nya') = 'array' then e -> 'nya'
                                               else '[]'::jsonb end) v where m <= n))),
      'i_ordern', zeus_kravprov_regler_435((select krav from krav), d -> 'klart_nar') -> 'i_ordern',
      'flode', zeus_flodesprov_regler_437(array(select jsonb_array_elements_text(
                 case when jsonb_typeof(d -> 'klart_nar') = 'array' then d -> 'klart_nar' else '[]'::jsonb end))))
      order by n) from jsonb_array_elements(k.delar) with ordinality x(d, n))
) as underlag
from kalla k left join zeus_projekt_infra i on i.project_id = k.project_id"""
KALLA_PLAN = """  select id, project_id, version, status, delar from zeus_byggplaner where id = '{id}'"""
KALLA_UPPDRAG = """  select null::uuid as id, null::int as version, t.status,
         substring(t.goal from 'BYGGPLAN ([0-9a-f-]{{36}})')::uuid as project_id,
         substring(t.result from '```json\\s*(\\{{.*\\}})\\s*```')::jsonb -> 'delar' as delar
    from agent_tasks t where t.id = '{id}'"""


def sql(plan=None, uppdrag=None):
    if not UUID.fullmatch(plan or uppdrag or ''):
        raise ValueError('id ska vara ett uuid')
    if plan:
        return SQL.format(kalla=KALLA_PLAN.format(id=plan), kallhinder='zeus_byggdel_kallhinder(k.id, d)')
    return SQL.format(kalla=KALLA_UPPDRAG.format(id=uppdrag), kallhinder='null')


class Rapport:
    def __init__(self):
        self.fynd = []

    def lagg(self, niva, delar, grind, text):
        """delar är delarnas nummer; en tom lista gäller hela planen."""
        assert niva in NIVAER
        rad = {'niva': niva, 'delar': sorted(delar), 'grind': grind, 'text': text}
        if rad not in self.fynd:
            self.fynd.append(rad)


def lista(d, falt):
    v = d.get(falt)
    return [x for x in v if isinstance(x, str)] if isinstance(v, list) else []


# En order som görs om bär förra försökets fel sist i målet (229, 251). Det är en lärdom till byggaren, inget krav.
RATTNING = re.compile(r'\n\nRättning \d+ av \d+\. .*', re.S)


def text(d):
    return '\n'.join([str(d.get('titel') or ''), RATTNING.sub('', str(d.get('mal') or '')), *lista(d, 'klart_nar')])


# ------------------------------------------------------------------ databasens regler

def planform(r, delar):
    """Samma gränser som zeus_byggplan_kontroll, men alla fel på en gång i stället för det första."""
    if not 1 <= len(delar) <= 20:
        r.lagg('stopp', [], 'planspärren', 'en byggplan har 1–20 delar')
    for n, d in enumerate(delar, 1):
        fel = []
        if d.get('nr') != n:
            fel.append(f'har nummer {d.get("nr")} men ska ha {n}')
        if not 3 <= len(str(d.get('titel') or '').strip()) <= 200:
            fel.append('saknar titel')
        if not 10 <= len(str(d.get('mal') or '').strip()) <= 4000:
            fel.append('saknar mål')
        if not 1 <= len(lista(d, 'klart_nar')) <= 10:
            fel.append('ska ha 1–10 klart-när')
        if not 1 <= len(lista(d, 'sokvagar')) <= 20:
            fel.append('ska ha 1–20 sökvägar')
        kr = d.get('uppskattad_sek')
        if isinstance(kr, bool) or not isinstance(kr, (int, float)) or kr <= 0:
            fel.append('saknar uppskattad kostnad')
        if fel:
            r.lagg('stopp', [n], 'planspärren', '; '.join(fel))


def databas(r, u, kvar):
    aktiv = u.get('installningar') or {}
    for x in u.get('db') or []:
        nr = x.get('nr')
        if nr not in kvar:
            continue
        if x.get('ogiltiga'):
            r.lagg('stopp', [nr], 'planspärren', 'otillåten sökväg: ' + ', '.join(x['ogiltiga']))
        if x.get('kallhinder') and not x.get('ogiltiga'):
            r.lagg('stopp', [nr], 'källkontrollen', x['kallhinder'])
        if x.get('obyggbar') and x['obyggbar'] != x.get('kallhinder'):
            r.lagg('stopp' if aktiv.get('byggbarhet') is True else 'risk', [nr], 'byggbarhet (436)', x['obyggbar'])
        if aktiv.get('flodesprov') is True and any(
                isinstance(f, dict) and f.get('typ') == 'flode_ogiltig' for f in x.get('flode') or []):
            r.lagg('stopp', [nr], 'flödesprov (437)', 'delens FLÖDE-rader är ogiltiga; leveranskvittot blir ofullständigt')


def sokvag_finns(filer, s):
    """Som zeus_sokvag_finns: filen själv, en mapp med innehåll eller ett mönster som träffar."""
    if '*' in s:
        return any(fnmatch.fnmatchcase(f, s) for f in filer)
    return s in filer or any(f.startswith(s.rstrip('/') + '/') for f in filer)


def filer_finns(r, delar, kvar, repofiler):
    """Sökvägar i ett förslag som varken finns i repot eller står i nya (databasen prövar det för en sparad plan)."""
    skapade = set()
    for d in delar:
        skapade |= set(lista(d, 'nya'))
        # Samma prövning som zeus_byggdel_kallhinder. Ett antagande med blanksteg är fritext (429).
        saknas = [s for s in lista(d, 'sokvagar') + [a for a in lista(d, 'antaganden') if not re.search(r'\s', a)]
                  if s not in skapade and not sokvag_finns(repofiler | skapade, s)]
        if saknas and d['nr'] in kvar:
            r.lagg('stopp', [d['nr']], 'källkontrollen',
                   'finns inte i repot och står inte i nya: ' + ', '.join(saknas))


# ------------------------------------------------------------------ låsta kravprov

# Provfilen körs oförändrad. Förladdningen noterar vilka filer som läses och låter varje underkänd kontroll passera,
# så att alla kontroller syns och inte bara den första. Källan till en kontroll är de lästa filer vars innehåll ingår
# i texten som prövas; går det inte att avgöra räknas alla lästa filer.
SPANA = r"""
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert';
import {syncBuiltinESMExports} from 'node:module';
import {fileURLToPath} from 'node:url';
const lasta = new Map(), fel = [];
const rel = p => path.relative(process.cwd(), p instanceof URL ? fileURLToPath(p) : path.resolve(String(p)));
for (const [obj, namn] of [[fs, 'readFileSync'], [fs, 'existsSync'], [fs, 'statSync'], [fs.promises, 'readFile']]) {
  const las = obj[namn];
  obj[namn] = function (p, ...rest) {
    const r = rel(p);
    if (!lasta.has(r)) lasta.set(r, '');
    const ut = las.call(this, p, ...rest);
    const spara = v => { if (typeof v === 'string' || Buffer.isBuffer(v)) lasta.set(r, String(v)); return v; };
    return ut instanceof Promise ? ut.then(spara) : spara(ut);
  };
}
const kallor = v => typeof v !== 'string' ? [] : [...lasta].filter(([, t]) => t.trim() &&
  (v.includes(t.trim()) || v.toLowerCase().includes(t.trim().toLowerCase()))).map(([f]) => f);
for (const a of [assert, assert.strict]) for (const namn of ['ok', 'match', 'doesNotMatch', 'equal', 'strictEqual',
    'notEqual', 'notStrictEqual', 'deepEqual', 'deepStrictEqual']) {
  const prova = a[namn];
  a[namn] = function (...args) {
    try { return prova.apply(a, args); } catch (e) {
      const vad = args[1] instanceof RegExp ? String(args[1]) : String(e.message).split('\n')[0];
      fel.push({vad: vad.slice(0, 160), kallor: kallor(args[0])});
    }
  };
}
for (const [obj, namn] of [[fs, 'readdirSync'], [fs, 'readdir'], [fs, 'opendirSync'], [fs.promises, 'readdir']]) {
  const las = obj[namn];
  obj[namn] = function (p, ...rest) {
    lasta.set((rel(p) || '.') + '/', '');
    return las.call(this, p, ...rest);
  };
}
syncBuiltinESMExports();
process.on('exit', () => {
  fs.writeSync(1, '\nPROVKOR ' + JSON.stringify({lasta: [...lasta.keys()], fel}) + '\n');
});
"""


# Provet får inget nät. Modulerna kan det inte importera (kpm.tillatet), så bara de globala vägarna återstår.
UTAN_NAT = "for (const namn of ['fetch', 'WebSocket', 'EventSource']) delete globalThis[namn];\n"


def lankar_ut(repo):
    """Sant när repot har en symlänk som pekar ut ur repot. Nodes läsrätt följer länken."""
    for mapp, mappar, filer in os.walk(repo):
        for namn in mappar + filer:
            p = Path(mapp) / namn
            if p.is_symlink() and not p.resolve().is_relative_to(repo):
                return True
    return False


def kor_kravprov(repo, kid):
    """{'rott', 'fangar', 'lasta', 'saknas', 'fel': [{'vad', 'kallor'}]}, eller None när provet inte får eller kan köras.

    Första körningen ger domen, med kedjans egen regel (kpm.gron) och läsobservation (kpm.LASPROV). Ett rött prov körs
    en gång till med SPANA, som bara förklarar vad som är rött och aldrig ändrar domen."""
    repo = Path(repo).resolve()
    fil = kpm.fil(kid)
    p = repo / fil
    if lankar_ut(repo) or not p.is_file() or not kpm.tillatet(p.read_text(encoding='utf-8')):
        return None

    def kor(forladdning):
        with tempfile.TemporaryDirectory(prefix='provkor-') as mapp:
            modul = Path(mapp).resolve() / 'forladdning.mjs'
            modul.write_text(UTAN_NAT + forladdning, encoding='utf-8')
            return subprocess.run(
                ['node', '--permission', f'--allow-fs-read={repo}', f'--allow-fs-read={modul.parent}',
                 '--import', str(modul), *(x for x in kpm.NODE[1:] if x != '--test'), fil],  # --test startar en process
                cwd=repo, env={'PATH': os.environ.get('PATH', ''), 'LANG': 'C.UTF-8'},
                capture_output=True, text=True, timeout=60)
    try:
        dom = kor(kpm.LASPROV)
        svar = {'rott': not kpm.gron(kid, dom.returncode, dom.stdout), 'lasta': [], 'fel': [],
                'saknas': '\n'.join('# ' + rad for rad in dom.stdout.split('\n') if rad.startswith('ZEUS474 '))}
        rader = re.findall(r'^PROVKOR (\{.*\})$', kor(SPANA).stdout, re.MULTILINE)
    except (OSError, subprocess.TimeoutExpired):
        return None
    svar['fangar'] = bool(re.search(r'\b(try|catch|throws|doesNotThrow|rejects|doesNotReject)\b',
                                    p.read_text(encoding='utf-8')))
    if 'ZEUS474 start' not in svar['saknas']:  # node kom aldrig i gång med provet
        return None
    if len(rader) == 1:
        spanat = json.loads(rader[0])
        svar['lasta'] = [f for f in spanat['lasta'] if f != fil and not f.startswith('..')]
        svar['fel'] = spanat['fel'] if svar['rott'] else []
    if svar['rott'] and not svar['fel']:
        svar['fel'] = [{'vad': 'provet avbröts, hoppades över eller har inga test', 'kallor': []}]
    return svar


def far_andra(fil, sokvagar):
    """Kan delen ändra det som lästes? En läst mapp (slutar på /) räcker det att skriva en fil i."""
    if fil.endswith('/'):
        return fil == './' or any(s.startswith(fil) for s in sokvagar)
    return pb.path_allowed(fil, sokvagar)


def olaslig(kid, x, sokvagar):
    """Kedjans stopp före bygget (474) när provet läser en saknad fil utanför delens sökvägar, annars None."""
    try:
        kpm.kontrollera_lasning(kid, x['saknas'], sokvagar)
    except pb.ByggFel as e:
        return str(e)


VERKLIGHET = re.compile(r'\d+ dagar|deltagare|intäkt|avstämd|betalande|i produktion|är publicerad|publicerat', re.I)


def kravprov(r, u, delar, kvar, repo):
    if (u.get('installningar') or {}).get('kravprov') is not True or not u.get('krav'):
        return
    krav = {f'K{n}': k for n, k in enumerate(u['krav'][:5], 1) if isinstance(k, dict)}
    i_del = {x['nr']: x.get('i_ordern') or [] for x in u.get('db') or []}
    for kid, k in krav.items():
        if not any(kid in ids for ids in i_del.values()):
            r.lagg('slut', [], 'kravtäckning', f'{kid} finns inte i någon del: "{str(k.get("text"))[:140]}"')
    verkliga = [kid for kid, k in krav.items() if VERKLIGHET.search(f'{k.get("text")} {k.get("matt")}')]
    if verkliga and kvar:
        r.lagg('risk', [n for n in kvar if set(verkliga) & set(i_del.get(n, []))], 'kravprov (435)',
               f'{", ".join(verkliga)} mäts i verkligheten (tid, användare, pengar eller drift). Ett prov som bara '
               'läser filer kan inte visa det: skribenten kan misslyckas, eller så prövas bara att texten finns')
    # Ett prov vars första rad hör till en annan kravtext skrivs om av molnet och säger inget om nästa bygge.
    omskrivs = set(kpm.saknade(repo, {'krav': [k | {'id': kid} for kid, k in krav.items()]}))
    utfall = {kid: kor_kravprov(repo, kid) for kid in krav if kid not in omskrivs}
    for kid, x in utfall.items():
        if x is None:
            r.lagg('risk', [], 'kravprov (435)', f'provet för {kid} kunde inte köras')
    utfall = {kid: x for kid, x in utfall.items() if x is not None}
    for d in delar:
        if d['nr'] not in kvar:
            continue
        # Ett klart-när som "Kravproven K1 och K3 går igenom" kräver proven även när regeln inte räknar dem till ordern.
        namnda = {k for rad in lista(d, 'klart_nar') if re.search(r'kravprov.*(går igenom|grön)', rad, re.I)
                  and not re.search(r'\b(ingår|går) inte\b', rad) for k in re.findall(r'\bK[1-5]\b', rad)}
        for kid in sorted(namnda | set(i_del.get(d['nr'], []))):
            x = utfall.get(kid)
            if not x:
                continue
            tidigare = [s for e in delar if e['nr'] in kvar and e['nr'] < d['nr'] for s in lista(e, 'sokvagar')]
            stopp = olaslig(kid, x, lista(d, 'sokvagar') + tidigare) if kid in i_del.get(d['nr'], []) else None
            if stopp:
                r.lagg('stopp', [d['nr']], 'kravprov (474)', stopp)
            if not x['rott']:
                continue
            hinder, senare = [], []
            for f in x['fel']:
                kallor = f['kallor'] or x['lasta']
                if not kallor or any(far_andra(k, lista(d, 'sokvagar')) for k in kallor):
                    continue
                (senare if any(far_andra(k, tidigare) for k in kallor) else hinder).append((f['vad'], kallor))
            # Fångar provet själv fel kan en underkänd kontroll vara väntad. Då går det inte att säga stopp.
            for niva, rader, slut in (('risk' if x['fangar'] else 'stopp', hinder, 'som delen inte får ändra'),
                                      ('risk', senare, 'som bara en tidigare del får ändra')):
                if rader:
                    filer = sorted({k for _, ks in rader for k in ks})
                    r.lagg(niva, [d['nr']], 'kravprov (435)',
                           f'{kid} är rött och {len(rader)} av {len(x["fel"])} kontroller läser bara '
                           f'{", ".join(filer)}, {slut}. Kontroller: ' + '; '.join(v for v, _ in rader[:6]))
            nya = [s for s in lista(d, 'nya') if s.endswith('.html') and s not in x['lasta']]
            if nya:
                r.lagg('risk', [d['nr']], 'kravprov (435)',
                       f'det låsta provet för {kid} läser {", ".join(x["lasta"])} men inte delens nya '
                       f'{", ".join(nya)}. Det som byggs där räknas inte')


# ------------------------------------------------------------------ publicering

SIDFIL = {'/om': 'om.html', '/integritet': 'integritet.html', '/kontakt': 'kontakt.html'}
K1_FIL = {'robots.txt': 'robots.txt', 'sitemap.xml': 'sitemap.xml', 'datakallor.json': 'datakallor.json',
          'källregister': 'datakallor.json', 'säkerhetsheaders': 'vercel.json', 'startsida': 'index.html',
          **{f'standardsida {stig}': fil for stig, fil in SIDFIL.items()}}
SERVERAD = re.compile(r'\.(html|css|js|mjs|svg|png|jpe?g|webp|ico|txt|xml|json|webmanifest)$')


def serveras(fil):
    """Sant för en fil som besökaren eller Vercel behöver få."""
    return (fil.startswith('api/') or bool(SERVERAD.search(fil))) and not re.match(
        r'(tests|docs|scripts|\..*)/|(vercel|package|package-lock|tsconfig|ZEUS-PROJECT)\.json$', fil)


def utesluts(repo, filer):
    """Filerna som .vercelignore håller borta från sajten. Git tolkar reglerna, som har samma syntax."""
    regler = Path(repo) / '.vercelignore'
    if not regler.is_file() or not filer:
        return []
    with tempfile.TemporaryDirectory(prefix='provkor-') as mapp:
        env = {'PATH': os.environ.get('PATH', ''), 'HOME': mapp, 'GIT_CONFIG_NOSYSTEM': '1'}
        subprocess.run(['git', 'init', '-q', mapp], check=True, env=env)
        (Path(mapp) / '.git/info').mkdir(exist_ok=True)
        (Path(mapp) / '.git/info/exclude').write_bytes(regler.read_bytes())
        ut = subprocess.run(['git', 'check-ignore', '--no-index', '--stdin'], cwd=mapp, env=env, text=True,
                            input='\n'.join(filer), capture_output=True)
        if ut.returncode not in (0, 1):
            raise RuntimeError('.vercelignore kunde inte tolkas')
    return sorted(ut.stdout.split('\n')[:-1])


def publicering(r, u, delar, kvar, repo, repofiler):
    kvarvarande = [d for d in delar if d['nr'] in kvar]
    skrivbart = [s for d in kvarvarande for s in lista(d, 'sokvagar')]
    borta = utesluts(repo, sorted({f for f in repofiler if serveras(f)}
                                  | {f for d in kvarvarande for f in lista(d, 'nya') if serveras(f)}))
    if borta and '.vercelignore' not in skrivbart:
        per_del = [d['nr'] for d in kvarvarande if set(lista(d, 'nya')) & set(borta)]
        orsak = ('Ingen del får ändra .vercelignore' + (
            ', och planspärren nekar sökvägen, så ingen ny plan kan rätta det' if u.get('vercelignore_ok') is False else ''))
        r.lagg('slut', per_del, 'publicering', f'svarar 404 på sajten eftersom .vercelignore utesluter dem: '
               f'{", ".join(borta)}. {orsak}')
    try:
        konfig = json.loads((Path(repo) / 'vercel.json').read_text(encoding='utf-8'))
    except (OSError, ValueError):
        konfig = {}
    konfig = konfig if isinstance(konfig, dict) else {}
    if not (konfig.get('cleanUrls') or konfig.get('rewrites') or konfig.get('routes')):
        for d in kvarvarande:
            sidor = [stig for stig, fil in SIDFIL.items() if fil in lista(d, 'sokvagar')]
            if sidor and 'vercel.json' not in lista(d, 'sokvagar'):
                r.lagg('slut', [d['nr']], 'publicering', f'{", ".join(sidor)} svarar 404: sidorna heter .html, '
                       'vercel.json saknar cleanUrls och delen får inte ändra den')
    return borta


AVSANDARE = re.compile(r'\bavs[äa]ndar(?!adress)', re.I)
# Nekandet måste gälla avsändaren: "visar avsändaren utan postadress" och "ingen avsändare hittas på" är inget förbud.
FORBJUDEN = re.compile(r'\b(ingen|inga|inget|inte|ej|utan|aldrig)\s+((?!sakna)\S+\s+){0,3}avs[äa]ndar(?!.*\bhitta)'
                       r'|\bavs[äa]ndar\S*\s+(\S+\s+){0,2}(inte|ej|aldrig)\b(?!.*\bhitta)', re.I)


def nya_sidor(r, delar, kvar, repofiler):
    """K1 prövar även sidor som delen själv skapar. De fanns inte före, så inget av deras fel tålas (K1_TALS), och
    avsändaren i sidfoten krävs på var och en."""
    skapade = set(repofiler)
    for d in delar:
        sidor = [stig for stig, fil in SIDFIL.items() if fil in lista(d, 'sokvagar') and fil not in skapade]
        skapade |= {SIDFIL[stig] for stig in sidor}
        if not sidor or d['nr'] not in kvar:
            continue
        leder = [led for led in re.split(r'[\n,;]', text(d)) if AVSANDARE.search(led)]
        nej = [led for led in leder if FORBJUDEN.search(led)]
        krav = f'K1 kräver ägarens avsändare i sidfoten (footer [data-avsandare]) på varje ny sida ({", ".join(sidor)})'
        if nej and len(nej) == len(leder):
            r.lagg('stopp', [d['nr']], 'publiceringsgrinden (K1)', f'{krav}, men delen säger nej till den: '
                   f'"{nej[-1].strip()[:160]}"')
        else:
            r.lagg('risk', [d['nr']], 'publiceringsgrinden (K1)', f'{krav}. Texten ska vara exakt värdet i '
                   'ZEUS_AVSANDARE, som inte läses här' + ('' if leder else '. Delen nämner inte avsändaren'))


def kor_k1(u, repo):
    """K1:s fel för repots filer som de är nu, med samma kod som grinden. None när webbläsare eller adress saknas, och
    felet självt när K1 inte kan läsa filerna."""
    slug = (u.get('projekt') or {}).get('slug')
    if not slug:
        return None
    from cloud import projektpr as pr
    # Källänkarna finns i koden. Projektets sparade betallänkar ligger i databasen och läses inte här (PROVKORNING.md).
    krav = {'avsandare': '', 'namn': slug} | ((u['projekt'].get('k1')) or {}) | {'kallankar': k1.KALLANKAR.get(slug, {})}
    with tempfile.TemporaryDirectory(prefix='provkor-k1-') as mapp:
        try:
            krav['godkanda_loften'] = k1.godkanda_loften(slug)
            svar = k1.granska(pr.produktionsadress(slug), krav, mapp, rot=repo)
        except Exception as fel:
            # Bara ett startfel betyder att webbläsaren saknas. Ett fel på sidan stoppar även i kedjan.
            return None if 'BrowserType.launch' in str(fel) else fel
    return None if svar['fel'] == ['Playwright kunde inte importeras'] else pr.k1_id(svar)


def k1fynd(r, u, delar, kvar, fel, borta, repofiler=()):
    from cloud import projektpr as pr
    if fel is None:
        r.lagg('info', [], 'publiceringsgrinden (K1)', 'K1 kördes inte: Playwright, google-chrome eller projektets '
               'namn (slug) saknas')
        return
    if isinstance(fel, Exception):
        r.lagg('stopp', kvar, 'publiceringsgrinden (K1)', f'K1 kan inte pröva projektets filer ({type(fel).__name__}). '
               'I kedjan blir det "K1 kunde inte verifiera bygget" för varje del tills det är rättat')
        return
    # Den publika sidan antas ha samma fel som repots main, så kedjans tålda fel räknas bort här också.
    hard = pr.k1_nya_fel(fel, list(fel), (u.get('projekt') or {}).get('k1'))
    kvarvarande = [d for d in delar if d['nr'] in kvar]
    # Felet finns redan i koden, så varje del ärver det tills en del rättar det.
    sidfiler = {'index.html', 'stil.css', *SIDFIL.values(), *(f for f in repofiler if f.endswith(('.html', '.css')))}
    andrar_sidan = {d['nr'] for d in kvarvarande if any(
        s.endswith(('.html', '.css')) or any(pb.path_allowed(f, [s]) for f in sidfiler) for s in lista(d, 'sokvagar'))}
    for f in hard:
        rattar = [d['nr'] for d in kvarvarande if f.split(' ')[0].lower() in text(d).lower()]
        drabbade = [n for n in kvar if not rattar or n < min(rattar)]
        # En del som får ändra sidan kan rätta felet själv: lärdomen når byggaren, så det är en risk och inget stopp.
        for niva, nr in (('stopp', [n for n in drabbade if n not in andrar_sidan]),
                         ('risk', [n for n in drabbade if n in andrar_sidan])):
            if not nr:
                continue
            r.lagg(niva, nr, 'publiceringsgrinden (K1)', f'"{f}" finns redan i koden och stoppar varje del '
                   'tills det är rättat; ' + ('ingen del nämner det' if not rattar else f'del {min(rattar)} nämner det'))
    skrivbart = [s for d in kvarvarande for s in lista(d, 'sokvagar')]
    utan = sorted(f for f in {x.rsplit(' /', 1)[0] if x.split(' /')[0] == 'säkerhetsheaders' else x for x in fel}
                  if f in K1_FIL and not pb.path_allowed(K1_FIL[f], skrivbart) and K1_FIL[f] not in borta)
    if utan:
        r.lagg('slut', [], 'publiceringsgrinden (K1)', 'krävs när projektet ska bli klart, men ingen del får ändra '
               'filen: ' + ', '.join(f'{f} ({K1_FIL[f]})' if f != K1_FIL[f] else f for f in utan))
    slut = [f for f in fel if f in pr.K1_SLUTFEL]
    if slut:
        r.lagg('slut', [], 'publiceringsgrinden (K1)', 'prövas mot ägarens lista när projektet ska bli klart (listan är '
               'hemlig och läses inte här): ' + ', '.join(slut))


# ------------------------------------------------------------------ underlag som bara ägaren har

UPPGIFTER = {
    # Avsändaren kommer ur ZEUS_AVSANDARE och prövas i nya_sidor.
    'företagsnamn': (r'företagsnamn|bolagsnamn', r'\b[A-ZÅÄÖ][\wåäöÅÄÖ-]+ AB\b'),
    'postadress': (r'(?<![\w-])postadress', r'\b\d{3} ?\d{2} [A-ZÅÄÖ][a-zåäö]+'),
    'organisationsnummer': (r'organisationsnummer|org\.?nr', r'\b\d{6}-\d{4}\b'),
    'kontaktväg': (r'kontakt\.html|/kontakt\b|kontaktadress|kontaktmejl', r'[\w.+-]+@[\w-]+\.[a-z]{2,}'),
}
# "Ingen postadress hittas på", "utan avsändare" och "avsändaren via miljövariabel" är inget krav på uppgiften i repot.
NEKAD = re.compile(r'\b(ingen|inga|inget|inte|utan|aldrig|miljövariabeln?|öppen fråga)\b', re.I)
MILJO = re.compile(r'\b[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+\b')


def agaruppgifter(r, delar, kvar, repo, repofiler):
    kallor = [f for f in repofiler if f.endswith(('.md', '.html', '.json')) and not f.startswith('tests/')
              and f not in ('package-lock.json', 'package.json')]
    repotext = '\n'.join((Path(repo) / f).read_text(encoding='utf-8', errors='replace') for f in kallor
                         if not (Path(repo) / f).is_symlink())
    for d in delar:
        if d['nr'] not in kvar:
            continue
        # "En markerad plats för säljarens namn, organisationsnummer och adress" är en lucka, inget krav på uppgiften.
        utan_luckor = re.sub(r'markerad plats för ((?!\b(?:samt|men|sidan|visar)\b)[^\n;.])*', '', text(d))
        t = '\n'.join(led for led in re.split(r'[\n,;]|\.\s', utan_luckor) if not NEKAD.search(led))
        saknas = [namn for namn, (behov, finns) in UPPGIFTER.items()
                  if re.search(behov, t, re.I) and not re.search(finns, t) and not re.search(finns, repotext)]
        for niva, namn in (('stopp', [x for x in saknas if x != 'kontaktväg']),
                           ('risk', [x for x in saknas if x == 'kontaktväg'])):
            if namn:
                r.lagg(niva, [d['nr']], 'ägaruppgifter', f'delen kräver {", ".join(namn)}, men uppgiften står varken i '
                       'ordern eller i repot. Byggaren ska inte hitta på den utan stoppa')
        miljo = sorted({m for rad in lista(d, 'klart_nar') if re.search('miljövariabel|hemlig', rad, re.I)
                        for m in MILJO.findall(rad)})
        if miljo:
            r.lagg('info', [d['nr']], 'ägaruppgifter', 'fungerar först när de här är inställda i Vercel: '
                   + ', '.join(miljo))


STRIPE = re.compile(r'https://buy\.stripe\.com/\w{8,}')
SHA40 = re.compile(r'\b[0-9a-f]{40}\b')


def kraver_commit_sha(led):
    """Ledet kräver en exakt commit-SHA. Nekandet ska stå före kravet: "exakt commit-SHA utan förkortning" är ett krav."""
    m = re.search(r'40[- ]tecken\w* (lång )?commit-SHA|exakt commit-SHA', led, re.I)
    return bool(m) and not re.search('miljövariabel', led, re.I) and not NEKAD.search(led[:m.start()].split(' och ')[-1])


def underlag_i_ordern(r, delar, kvar, repo, repofiler):
    """Uppgifter som ordern säger att den bär med sig eller som byggaren inte kan ta fram i sin miljö."""
    finns = any(STRIPE.search((Path(repo) / f).read_text(encoding='utf-8', errors='replace')) for f in repofiler
                if f.endswith(('.html', '.md', '.js', '.json')) and not (Path(repo) / f).is_symlink())
    for d in delar:
        if d['nr'] not in kvar:
            continue
        t = text(d)
        if re.search(r'betallänken\b(?:(?!\binte\b)[^\n.;])*\bordagrant i ordern', t, re.I) and not STRIPE.search(t) and not finns:
            r.lagg('stopp', [d['nr']], 'underlag', 'ordern säger att betallänken står ordagrant i den, men där finns '
                   'ingen Stripe-adress')
        elif 'verktyget betallank' in t and not finns:
            r.lagg('risk', [d['nr']], 'underlag', 'betallänken ska komma från verktyget betallank. Svarar det inte '
                   'stannar delen')
        kraver_sha = any(kraver_commit_sha(led) for led in re.split(r'[\n.;,]', t))
        if kraver_sha and not SHA40.search(t):
            r.lagg('stopp', [d['nr']], 'underlag', 'delen kräver en exakt commit-SHA som inte står i ordern. Byggmiljön '
                   'har inget git och en commit kan inte innehålla sin egen SHA')


def kod_saknas(r, delar, kvar):
    for d in delar:
        if d['nr'] not in kvar:
            continue
        skript = [s for s in lista(d, 'sokvagar') if re.search(r'\.(js|mjs|ts|tsx|jsx)$|[*/]$', s)
                  and not s.startswith('tests/')]
        rader = [k for k in lista(d, 'klart_nar') if '.json' in k and re.search(r'\b(läser|hämtar) ', k)
                 and not k.startswith('tests/')]
        if rader and not skript:
            r.lagg('risk', [d['nr']], 'sökvägar', 'kräver kod som läser en fil, men ingen skriptfil får ändras: "'
                   + rader[0][:160] + '"')


def befintliga_prov(r, delar, kvar, repo, repofiler):
    prov = {f: (Path(repo) / f).read_text(encoding='utf-8', errors='replace') for f in repofiler
            if re.match(r'tests/[^/]+\.(js|mjs|ts)$', f) and not (Path(repo) / f).is_symlink()}
    per = {}
    for d in delar:
        if d['nr'] not in kvar:
            continue
        for f, t in prov.items():
            if not pb.path_allowed(f, lista(d, 'sokvagar')):
                for s in lista(d, 'sokvagar'):
                    if s in repofiler and not s.startswith('tests/') and re.search(r'[\'"/]' + re.escape(s) + r'[\'"]', t):
                        per.setdefault(f, {}).setdefault(d['nr'], []).append(s)
    for f, x in sorted(per.items()):
        r.lagg('info', list(x), 'befintliga prov', f'{f} prövar ' + ', '.join(sorted({s for v in x.values() for s in v}))
               + ' men får inte ändras av de här delarna. Kräver delen något annat än provet stannar den')


# ------------------------------------------------------------------ körning

def provkor(u, repo, klara=None, k1_fel=kor_k1, repofiler=None):
    """Hela provkörningen: {'plan', 'klara', 'fynd', 'vantar'}. k1_fel ger K1:s fel (byts i proven). repofiler anges när
    repo är en arbetskatalog utan egen .git (molnbygget)."""
    r = Rapport()
    delar = [d for d in (u.get('plan') or {}).get('delar') or [] if isinstance(d, dict)]
    planform(r, delar)
    delar = [d for d in delar if type(d.get('nr')) is int]
    klara = sorted(u.get('klara') or [] if klara is None else klara)
    kvar = [d['nr'] for d in delar if d['nr'] not in klara]
    if repofiler is None:
        repofiler = subprocess.run(['git', '-C', str(repo), 'ls-files', '-z'], check=True, capture_output=True,
                                   text=True).stdout.split('\0')
    repofiler = {f for f in repofiler if f and (Path(repo) / f).is_file()}
    databas(r, u, kvar)
    if not (u.get('plan') or {}).get('id'):
        filer_finns(r, delar, kvar, repofiler)
    agaruppgifter(r, delar, kvar, repo, repofiler)
    underlag_i_ordern(r, delar, kvar, repo, repofiler)
    kod_saknas(r, delar, kvar)
    kravprov(r, u, delar, kvar, repo)
    borta = publicering(r, u, delar, kvar, repo, repofiler)
    k1fynd(r, u, delar, kvar, k1_fel(u, repo), borta, repofiler)
    nya_sidor(r, delar, kvar, repofiler)
    befintliga_prov(r, delar, kvar, repo, repofiler)
    stoppade = {n for f in r.fynd if f['niva'] == 'stopp' for n in f['delar']}
    vantar = {}
    for d in delar:  # delarna är numrerade i ordning och beror bara på tidigare delar
        beror = d['beror_pa'] if isinstance(d.get('beror_pa'), list) else ([d['nr'] - 1] if d['nr'] > 1 else [])
        pa = sorted(b for b in beror if b in stoppade or b in vantar)
        if d['nr'] in kvar and pa:
            vantar[d['nr']] = pa
    vantar = {n: pa for n, pa in vantar.items() if n not in stoppade}
    r.fynd.sort(key=lambda f: (NIVAER.index(f['niva']), f['delar'] or [0]))
    return {'plan': {k: (u.get('plan') or {}).get(k) for k in ('id', 'version', 'status')}, 'klara': klara,
            'delar': [{'nr': d['nr'], 'titel': d.get('titel')} for d in delar], 'fynd': r.fynd, 'vantar': vantar}


RUBRIK = {'stopp': 'Stoppar bygget', 'slut': 'Byggs, men projektet blir inte klart eller sidan fungerar inte',
          'risk': 'Risk', 'info': 'Bra att veta'}


def som_text(ut):
    rader = [f"Provkörning av plan {ut['plan']['version'] or '(förslag)'}: {len(ut['delar'])} delar, klara: "
             + (', '.join(map(str, ut['klara'])) or 'inga')]
    for niva in NIVAER:
        fynd = [f for f in ut['fynd'] if f['niva'] == niva]
        if fynd:
            rader += ['', f'## {RUBRIK[niva]} ({len(fynd)})']
            rader += [f"- {'Del ' + ', '.join(map(str, f['delar'])) if f['delar'] else 'Hela planen'} · {f['grind']}: "
                      f"{f['text']}" for f in fynd]
    if ut['vantar']:
        rader += ['', '## Kommer inte igång', *(f"- Del {n} väntar på del {', '.join(map(str, pa))}"
                                                for n, pa in ut['vantar'].items())]
    return '\n'.join(rader)


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--sql-plan')
    p.add_argument('--sql-uppdrag')
    p.add_argument('--underlag', type=Path)
    p.add_argument('--repo', type=Path)
    p.add_argument('--klara', help='delar som räknas som klara, till exempel 1,2 (annars databasens)')
    p.add_argument('--json', type=Path)
    a = p.parse_args(argv)
    if a.sql_plan or a.sql_uppdrag:
        print(sql(a.sql_plan, a.sql_uppdrag))
        return 0
    if not a.underlag or not a.repo:
        p.error('ange --underlag och --repo, eller --sql-plan/--sql-uppdrag')
    u = json.loads(a.underlag.read_text(encoding='utf-8'))
    if isinstance(u, list):  # svaret från databasen: en rad med kolumnen underlag
        if not u:
            p.error('underlaget är tomt: planen eller uppdraget finns inte')
        u = u[0]['underlag']
    ut = provkor(u, a.repo, None if a.klara is None else [int(x) for x in a.klara.split(',') if x.strip()])
    if a.json:
        a.json.write_text(json.dumps(ut, ensure_ascii=False, indent=1), encoding='utf-8')
    print(som_text(ut))
    return 0  # rapporten är ingen grind


if __name__ == '__main__':
    sys.exit(main())
