"""210: ägarens återställning av ett projekts kod till en verifierad version, som en PR i projektrepot.

Databasen (supabase/migrations/210_styrkontroller.sql) godtar bara en verifierad_sha för en godkänd del i
projektet och lägger en begäran i zeus_kod_aterstallningar. Molnet tar den med zeus_kod_aterstallning_ta()
och lämnar kvittot med zeus_kod_aterstallning_klar(id, utfall).

  hämta      main och målets commit (en PR-head efter squash-merge finns kvar hos GitHub men inte på main).
  gren       zeus/aterstall-<id> från main.
  träd       målets träd i en ny commit ovanpå main (git read-tree -u --reset <mål>): historiken på main ligger
             kvar orörd, och commitens innehåll är exakt den verifierade versionen. Filer som kommit till
             efter målet tas bort i samma commit.
  publicera  grenen pushas utan force till en ny gren och en PR öppnas mot main. Aldrig direkt mot main.

Ändrar återställningen .github/ stoppas den (appens nyckel får inte ändra arbetsflöden); ägaren eller Claude
gör den då för hand. Inga nycklar skrivs till disk eller loggas; pp.git lägger dem bara i git-processens miljö.
Körs av .github/workflows/zeus-aterstall.yml var 15:e minut (main nedan): en begäran per körning. Repot prövas
mot <org>/<slug> (projekt.github_org) innan någon nyckel begärs, och appens nycklar gäller bara det repot. När
en begäran har tagits lämnas kvittot alltid, också vid nyckelfel och oväntade fel.
"""
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud import github_app  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402
from cloud import projektpr as pp  # noqa: E402

SHA = re.compile(r'^[0-9a-f]{40}$')
GREN = re.compile(r'^zeus/aterstall-[0-9]{1,18}$')
RPC = ('zeus_kod_aterstallning_ta', 'zeus_kod_aterstallning_klar')


def aterstall(begaran, *, tokens, workroot, request=pp.https_request, run=subprocess.run):
    """En återställning. Returnerar kvittot {'ok', 'pr_nummer', 'pr_url', 'bas_sha', 'ny_sha'}.
    Kastar pb.ByggFel när den inte kan göras; då pushas ingenting."""
    repo, mal, gren = begaran.get('repo'), begaran.get('mal_sha'), begaran.get('gren')
    if not isinstance(mal, str) or not SHA.match(mal):
        raise pb.ByggFel('målet är inte en sha med 40 tecken')
    if not isinstance(gren, str) or not GREN.match(gren) or gren in ('main', 'master'):
        raise pb.ByggFel('fel gren för en återställning')
    pp.GitHub(repo, 'kontroll', request)  # samma repokontroll som bygget: aldrig Carneteg, bara ett projektrepo
    url = f'https://github.com/{repo}.git'
    wt, gitdir = Path(workroot) / 'w', Path(workroot) / 'git'
    wt.mkdir(parents=True)
    las = tokens(github_app.BUILD_READ_PERMISSIONS)
    pp.git(gitdir, wt, 'init', '-q', '-b', 'main', run=run)
    pp.git(gitdir, wt, 'fetch', '-q', '--depth', '1', url, 'refs/heads/main', token=las, run=run)
    bas = pp.git(gitdir, wt, 'rev-parse', 'FETCH_HEAD', run=run).strip()
    if not SHA.match(bas):
        raise pb.ByggFel('projektrepots main kunde inte läsas')
    pp.git(gitdir, wt, 'fetch', '-q', '--depth', '1', url, mal, token=las, run=run)
    if pp.git(gitdir, wt, 'cat-file', '-t', mal, run=run).strip() != 'commit':
        raise pb.ByggFel('målet finns inte i projektrepot')
    pp.git(gitdir, wt, 'checkout', '-q', '-B', 'aterstall', bas, run=run)
    pp.git(gitdir, wt, 'read-tree', '-u', '--reset', mal, run=run)
    if pp.git(gitdir, wt, 'write-tree', run=run).strip() == pp.git(gitdir, wt, 'rev-parse', f'{bas}^{{tree}}', run=run).strip():
        raise pb.ByggFel('main har redan målets innehåll; ingenting att återställa')
    andrade = pp.git(gitdir, wt, 'diff', '--cached', '--name-only', '--no-renames', bas, run=run).split('\n')
    if any(f == '.github' or f.startswith('.github/') for f in andrade):
        raise pb.ByggFel('återställningen ändrar .github/; den görs för hand')
    meddelande = (f'Återställ till {mal[:12]} (ägarens återställning {gren.rsplit("-", 1)[1]})\n\n'
                  f'Innehållet är exakt den verifierade versionen {mal}. Historiken på main ändras inte.')
    pp.git(gitdir, wt, '-c', 'user.name=Zeus byggare', '-c', 'user.email=zeus-byggare@users.noreply.github.com',
           'commit', '-q', '--no-verify', '-m', meddelande, run=run)
    ny = pp.git(gitdir, wt, 'rev-parse', 'HEAD', run=run).strip()
    if pp.git(gitdir, wt, 'rev-parse', f'{ny}^', run=run).strip() != bas:
        raise pb.ByggFel('återställningens commit ligger inte direkt på main')
    # Ingen force: en gren som redan finns rörs aldrig (inte heller framåt), och main pushas aldrig.
    if pp.git(gitdir, wt, 'ls-remote', url, f'refs/heads/{gren}', token=las, run=run).strip():
        raise pb.ByggFel('grenen finns redan i projektrepot; ingenting pushades')
    pub = tokens(github_app.PUBLISH_PERMISSIONS)
    pp.git(gitdir, wt, 'push', '-q', url, f'{ny}:refs/heads/{gren}', token=pub, run=run)
    gh = pp.GitHub(repo, pub, request)
    orsak = str(begaran.get('orsak') or '')[:2000]
    pr, pr_url = gh.open_pr(gren, f'Återställ till {mal[:12]}',
                            f'Ägarens återställning (210) till den verifierade versionen `{mal}`.\n\nOrsak: {orsak}\n\n'
                            f'En ny commit ovanpå main med målets träd; ingen historik skrivs om.')
    return {'ok': True, 'pr_nummer': pr, 'pr_url': pr_url, 'bas_sha': bas, 'ny_sha': ny}


def projektrepo(repo, org):
    """Slug när repo är exakt <org>/<slug> med samma mönster som pb.validate_order; annars pb.ByggFel."""
    if not isinstance(org, str) or not pb.ORG.fullmatch(org) or org.lower() == 'carneteg':
        raise pb.ByggFel('projektens organisation är inte satt eller är otillåten')
    slug = repo.split('/', 1)[1] if isinstance(repo, str) and '/' in repo else None
    if not isinstance(slug, str) or not pb.SLUG.fullmatch(slug) or repo != f'{org}/{slug}':
        raise pb.ByggFel('repot är inte projektets eget repo <org>/<slug>')
    return slug


def kor(db, *, tokens, workroot, request=pp.https_request, run=subprocess.run, org=None):
    """Tar nästa begäran, gör den och lämnar kvittot. Returnerar kvittot eller None när inget väntar.

    Med org prövas repot mot <org>/<slug> innan något hämtas, och tokens anropas som tokens(perms, slug).
    När en begäran har tagits lämnas kvittot alltid, också vid nyckelfel och oväntade fel."""
    begaran = db.rpc('zeus_kod_aterstallning_ta', {})
    if not begaran:
        return None
    try:
        nycklar = tokens
        if org is not None:
            slug = projektrepo(begaran.get('repo'), org)
            nycklar = lambda perms: tokens(perms, slug)  # noqa: E731
        utfall = aterstall(begaran, tokens=nycklar, workroot=workroot, request=request, run=run)
    except pb.ByggFel as e:
        utfall = {'ok': False, 'fel': str(e)[:500]}
    except github_app.AppTokenError as e:  # koden ('installation', 'key' …), aldrig nyckeln
        utfall = {'ok': False, 'fel': f'appens nyckel kunde inte hämtas ({str(e)[:40]})'}
    except Exception as e:  # noqa: BLE001  en tagen begäran får aldrig bli kvar som pågående
        utfall = {'ok': False, 'fel': f'oväntat fel i återställningen: {type(e).__name__}'}
    db.rpc('zeus_kod_aterstallning_klar', {'p_id': begaran['id'], 'p_utfall': utfall})
    return utfall


class Databas(pp.Databas):
    """Samma klient och inställningsläsning som bygget, men bara återställningens två anrop."""

    def __init__(self, client):
        super().__init__(client, None)

    def rpc(self, name, args):
        if name not in RPC:
            raise pb.ByggFel('anropet är inte tillåtet')
        return self._c.rpc(name, args).execute().data


class Avbruten(Exception):
    """GitHub avbröt jobbet (SIGTERM, till exempel vid timeout); kor lämnar då ett kvitto med fel."""


def main(env=None, *, make_client=None, request=pp.https_request, run=subprocess.run):
    env = os.environ if env is None else env
    if make_client is None:
        from supabase import create_client
        make_client = lambda: create_client(env['SUPABASE_URL'].strip(), env['SUPABASE_SERVICE_ROLE_KEY'].strip())  # noqa: E731
    db = Databas(make_client())
    varde = db.installning('projekt.github_org')  # jsonb-text, till exempel "zeus-projekt"
    org = varde if isinstance(varde, str) else ''
    if not pb.ORG.fullmatch(org) or org.lower() == 'carneteg':
        print('Projektens organisation är inte satt eller är otillåten; ingen återställning togs', file=sys.stderr)
        return 1
    app_id, key = env.get('ZEUS_BYGGARE_APP_ID', ''), env.get('ZEUS_BYGGARE_APP_KEY', '')

    def tokens(perms, slug):
        return github_app.installation_token(org, app_id, key, permissions=perms, repositories=[slug])

    def _cancel(signum, frame):
        raise Avbruten()
    forra = signal.signal(signal.SIGTERM, _cancel)
    try:
        with tempfile.TemporaryDirectory(prefix='zeus-aterstall-') as tmp:
            kvitto = kor(db, tokens=tokens, workroot=tmp, request=request, run=run, org=org)
    except Exception as e:  # noqa: BLE001  databasen svarade inte; inga detaljer som kan bära nycklar
        print(f'Återställningen kunde inte köras ({type(e).__name__})', file=sys.stderr)
        return 1
    finally:
        signal.signal(signal.SIGTERM, forra)
    if kvitto is None:
        print('Ingen återställning väntar')
        return 0
    if kvitto.get('ok'):
        print(f"Återställningens PR #{kvitto['pr_nummer']} är öppnad: {kvitto.get('pr_url') or '-'}")
        return 0
    print(f"Återställningen stoppades: {kvitto.get('fel')}", file=sys.stderr)
    return 1


if __name__ == '__main__':
    raise SystemExit(main())
