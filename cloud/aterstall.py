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
Körs inte av något arbetsflöde ännu.
"""
from pathlib import Path
import re
import subprocess
import sys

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


def kor(db, *, tokens, workroot, request=pp.https_request, run=subprocess.run):
    """Tar nästa begäran, gör den och lämnar kvittot. Returnerar kvittot eller None när inget väntar."""
    begaran = db.rpc('zeus_kod_aterstallning_ta', {})
    if not begaran:
        return None
    try:
        utfall = aterstall(begaran, tokens=tokens, workroot=workroot, request=request, run=run)
    except pb.ByggFel as e:
        utfall = {'ok': False, 'fel': str(e)[:500]}
    db.rpc('zeus_kod_aterstallning_klar', {'p_id': begaran['id'], 'p_utfall': utfall})
    return utfall
