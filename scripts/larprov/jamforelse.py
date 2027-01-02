"""Jämförelsebygget (#1243, steg 4): samma del byggs en gång till utan lärdomen, och resultatet kastas.

Versionen med lärdom går genom Zeus vanliga kedja. Den här byggs vid sidan om, med samma byggare (cloud/projektbygge.bygg),
samma order, verktyg och filer. Lärdomarna är utbytta mot neutral text med lika många tecken. Verktyget betallank svarar med en
påhittad länk, för den riktiga skapar något i Stripe: en del som använder det (betallank i svaret) är inte jämförbar.
Importerade repon stöds inte.

'klar' är byggarens klar efter samma kontroll av ändringarna som i vanliga kedjan, inte slutdomen. CI, låsta kravprov, K1 och
granskaren återstår, och röda prov står i 'prov_rott'. I fas 2 måste båda versionerna dömas på samma sätt.

Isoleringen sitter i gränssnittet: funktionen får varken databas, GitHub-nyckel eller repots adress. Den arbetar i en kopia utan
fjärrepo i en tillfällig mapp, och lämnar bara tillbaka ett svar i minnet. Därför finns inget att publicera, ingen rad i kön
och inget försök som kan bli en lärdom. Inget anropar modulen i drift: det hör till fas 2, som kräver ägarens ja.

Klienten får inte ange ett uppdrag, för då bokförs anropen på det riktiga bygget. Dödas processen hårt (SIGKILL) kan kopian ligga
kvar i den tillfälliga mappen.
"""
import copy
import os
from pathlib import Path
import shutil
import tempfile

from cloud import projektbygge as pb, projektpr as pp, skydd as sk
from scripts.larprov import kor

LANK = 'betallänk: https://buy.stripe.com/test_00000000000000\nLänka köpknappen till den. Skriv den inte någon annanstans.'
MAX_LAS = 5_000_000
# Byggaren i vanliga kedjan ser inte heller .git, och installerar beroendena själv.
UTELAMNA = shutil.ignore_patterns('.git', 'node_modules')


def utan_lardom(order, lardom, tidigare=None):
    """Ordern med lärdomarna utbytta. De ska stå exakt en gång i målet och inte i resten av uppdraget. Projektets filer och
    journal prövas inte: de är lika för båda versionerna."""
    if not isinstance(lardom, str) or not lardom.strip():
        raise pb.ByggFel('jämförelsen kräver en order som har en lärdom')
    if order['mal'].count(lardom) != 1:
        raise pb.ByggFel('lärdomen ska stå exakt en gång i orderns mål')
    ut = copy.deepcopy(order)
    ut['mal'] = order['mal'].replace(lardom, kor.neutral(len(lardom)))
    laser = pb.order_md(ut) + pb.brief_md(ut.get('brief')) + str(tidigare or '')
    # En kort rad, till exempel en ensam klammer ur en felutskrift, säger inget om lärdomen.
    if any(len(rad.strip()) >= 10 and rad.strip() in laser for rad in lardom.split('\n')):
        raise pb.ByggFel('lärdomen står även på ett annat ställe i uppdraget')
    return ut


def _filer(wt, entries):
    """{sökväg: text} för det byggaren lämnade: None är en borttagen fil, bytes en som inte är text. Symlänkar är redan nekade."""
    ut = {}
    for status, _, path in entries:
        if path == pb.ORDERFIL:
            continue
        if status == 'D':
            ut[path] = None
            continue
        with os.fdopen(os.open(Path(wt) / path, os.O_RDONLY | os.O_NOFOLLOW), 'rb') as f:
            data = f.read(MAX_LAS + 1)
        if len(data) > MAX_LAS:
            raise pb.ByggFel(f'{path}: för stor för jämförelsen')
        try:
            ut[path] = data.decode('utf-8')
        except UnicodeDecodeError:
            ut[path] = data
    return ut


def jamforelsebygg(order, lardom, underlag, klient, *, tak, skyddsregler, tidigare=None, provkontroll=None,
                   sandbox=pb.run_in_sandbox):
    """Bygger ordern utan lärdomen och returnerar {'klar', 'orsak', 'varv', 'kostnad_sek', 'prov_rott', 'prov_nekad', 'betallank',
    'filer'}.
    Ett tekniskt fel (växeln svarade inte) kastas som ByggFel: det är inget utfall. Kostnaden står då i klient.total_sek.

    order: som byggaren fick den i vanliga kedjan, med brief, plandelar och kravprov. underlag: en mapp med samma filer som det
    bygget började med; den läses bara. tak: {'sek', 'min', 'steg'}, samma som det riktiga bygget. skyddsregler: samma regler;
    brott loggas inte. provkontroll(mapp): samma prov som i vanliga kedjan, annars npm test."""
    if getattr(klient, 'task_id', None) is not None:
        raise pb.ByggFel('klienten är knuten till ett riktigt uppdrag')
    order = utan_lardom(order, lardom, tidigare)
    skydd = sk.Skydd(skyddsregler, lambda brott: None)
    r = skydd.kontrollera('input', pb.order_md(order), 'ordern')
    if r is not None:
        raise pb.ByggFel(f'Skyddsregeln {r.namn} blockerade ordern innan något byggdes.')
    lankar = []

    def betallank(args):
        lankar.append(args)
        return LANK
    journal = pb.journal_path(order)
    with tempfile.TemporaryDirectory(prefix='zeus-jamforelse-') as tmp:
        wt, gitdir = Path(tmp) / 'w', Path(tmp) / 'git'
        shutil.copytree(underlag, wt, symlinks=True, ignore=UTELAMNA)
        pp.git(gitdir, wt, 'init', '-q', '-b', 'main')
        pp.git(gitdir, wt, 'add', '-A', '-f')
        pp.git(gitdir, wt, '-c', 'user.name=jamforelse', '-c', 'user.email=jamforelse@example.invalid',
               'commit', '-q', '--no-verify', '--allow-empty', '-m', 'underlag')
        bas = pp.git(gitdir, wt, 'rev-parse', 'HEAD').strip()
        # En ORDER.md i underlaget kan vara en symlänk ut ur kopian. Den tas bort, aldrig följs.
        (wt / pb.ORDERFIL).unlink(missing_ok=True)
        with open(wt / pb.ORDERFIL, 'x', encoding='utf-8') as f:
            f.write(pb.order_md(order))
        sokvagar = [*order['sokvagar'], journal]
        utfall = pb.bygg(order, klient, pb.Arbetskatalog(wt, sokvagar), sandbox=sandbox, tak=tak, tidigare=tidigare,
                         skydd=skydd, brief=order.get('brief'), journal=journal,
                         betallank=betallank, provkontroll=lambda: provkontroll(wt) if provkontroll else pb.npm_prov(wt, sandbox))
        svar = {'klar': utfall['klar'], 'orsak': utfall['orsak'], 'varv': utfall['varv'],
                'kostnad_sek': utfall['kostnad_sek'], 'prov_rott': utfall.get('prov_rott'),
                'prov_nekad': utfall.get('prov_nekad', 0), 'betallank': len(lankar), 'filer': {}}
        try:
            entries = pp.changed_entries(gitdir, wt, bas)
            pb.check_changes(entries, sokvagar)
            svar['filer'] = _filer(wt, entries)
            diff = pp.git(gitdir, wt, 'diff', '--cached', '--no-color', '--no-ext-diff', bas, '--', '.', f':(exclude){pb.ORDERFIL}')
            r = skydd.kontrollera('output', diff + '\n' + (utfall['sammanfattning'] or ''), 'leveransen')
            if r is not None:
                raise pb.ByggFel(f'Skyddsregeln {r.namn} blockerade leveransen')
        except (pb.ByggFel, OSError, UnicodeDecodeError) as e:
            # Samma dom som i vanliga kedjan: en ändring utanför ordern fäller bygget. Kostnaden ska ändå redovisas.
            return svar | {'klar': False, 'orsak': utfall['orsak'] or str(e)[:500]}
        if svar['klar'] and not set(svar['filer']) - {journal}:
            return svar | {'klar': False, 'orsak': 'byggaren ändrade inga filer'}
        return svar
