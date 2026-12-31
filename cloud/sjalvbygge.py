"""211: självbygget. Zeus bygger en liten ändring i sin egen kod som en PR (docs/plan/SJALVBYGGE.md).

Körs av .github/workflows/zeus-sjalvbygge.yml med en molnkörning vars order hör till Zeus egen cell
(zeus_moln_workflow, migration 211). Samma flöde som projektvägen (cloud/projektpr.run_order), med fyra skillnader:

  repo       exakt Carneteg/Project-Zeus (validate_order). Projektvägen nekar fortfarande Carneteg.
  nycklar    github_app.installation_token_sjalv: bara det repot, Contents och Pull requests som mest,
             aldrig Administration eller Workflows.
  spärr      cloud/sjalvvakt.py prövar orderns sökvägar, varje fil byggaren skriver, ändringarna före commit
             och den slutliga diffen före push. ORDER.md hamnar aldrig i PR:en.
  merge      aldrig. Granskarens ja blir zeus_sjalv_granskad: ordern står kvar som granskas och ägaren får en
             fråga merge_pr i beslutskön. scripts/agarbeslut_verkstall.py mergar efter ägarens ja och grön CI
             och rapporterar med zeus_sjalv_mergad.

Grenen heter zeus/s-<orderns första 8 tecken>-<run_id> och PR:en går mot main. Koden körs i
självbyggets sandlåda (cloud/sandlada-sjalv.Dockerfile) utan nät. Inställningen sjalvbygge.pa måste vara på.
"""
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud import github_app  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402
from cloud import projektpr as pp  # noqa: E402
from cloud import sjalvvakt as sv  # noqa: E402

REPO = github_app.SJALV_OWNER + '/' + github_app.SJALV_REPO   # Carneteg/Project-Zeus
SLUG = 'project-zeus'
VERSION = 'zeus_sjalvbygge_v1'
MAX_TID_MIN = 15            # byggarens tak; arbetsflödet har 40 minuter för bygge, prov, CI och granskning
CI_VANTA_S = 15 * 60        # Kontrakt-CI på Project-Zeus tar längre tid än ett projekts CI
DOCKERFILE = Path(__file__).resolve().parent / 'sandlada-sjalv.Dockerfile'
PROV_TID_S = 600
# Provet före commit, i sandlådan utan nät. Kommandobryggans prov bara när sites-admin/ ändras.
PROV_MOLN = ('python3', '-m', 'unittest', 'discover', '-s', 'cloud')
# 224: sidan byggs om ur src/ före --check, så att den genererade index.html alltid följer källan.
PROV_BYGG = ('node', 'sites-admin/build.mjs')
PROV_SIDA = ('node', 'sites-admin/build.mjs', '--check')


# ---------------------------------------------------------------- ordern

def validate_order(order):
    """Ordern från zeus_moln_bygge_start, prövad innan något byggs: exakt Zeus repo och bara tillåtna sökvägar."""
    if not isinstance(order, dict):
        raise pb.ByggFel('ordern saknas')
    if order.get('repo') != REPO or order.get('slug') != SLUG:
        raise pb.ByggFel('självbygget bygger bara i Carneteg/Project-Zeus')
    pb.validate_fields(order)
    fel = [p for p in order['sokvagar'] if not sv.monster_ok(p)]
    if fel:
        raise pb.ByggFel('orderns sökvägar är inte tillåtna i självbygget: ' + ', '.join(map(str, fel[:5])))
    return order


def branch(order, run_id):
    if type(run_id) is not int or run_id <= 0:
        raise pb.ByggFel('ogiltigt run_id')
    return f"zeus/s-{order['order_id'][:8]}-{run_id}"


class Arbetskatalog(pb.Arbetskatalog):
    """Projektets arbetskatalog med självbyggets spärr på varje skrivning och borttagning."""

    def write(self, rel, text):
        self._vakt(rel)
        return super().write(rel, text)

    def delete(self, rel):
        self._vakt(rel)
        return super().delete(rel)

    def _vakt(self, rel):
        p = self.rel(self._path(rel))
        o = sv.orsak(p)
        if o:
            raise pb.ByggFel(f'{p}: {o}')


class GitHub(pp.GitHub):
    """REST mot exakt Carneteg/Project-Zeus. Kan öppna en PR och läsa CI, men aldrig merga."""

    def __init__(self, repo, token, request):
        if repo != REPO:
            raise pb.ByggFel('fel repo för självbyggets GitHub-anrop')
        self.repo, self._token, self._req = repo, token, request

    def merge(self, number, sha, title):
        raise pb.ByggFel('självbygget mergar aldrig; ägaren mergar i beslutskön')


# ---------------------------------------------------------------- sandlådan

def image_tag():
    return 'zeus-sjalv-sandlada:' + hashlib.sha256(DOCKERFILE.read_bytes()).hexdigest()[:16]


def build_image(run=subprocess.run):
    """Betrott steg före alla nycklar: bygger sandlådans bild ur den låsta Dockerfilen. Returnerar taggen."""
    tag = image_tag()
    with tempfile.TemporaryDirectory(prefix='zeus-sjalv-bild-') as ctx:
        shutil.copy2(DOCKERFILE, Path(ctx) / 'Dockerfile')
        run(['docker', 'build', '-q', '-t', tag, ctx], check=True, timeout=1200, capture_output=True)
    return tag


def sandbox(workdir, command, *, network=False, timeout=pb.KOMMANDO_TID, run=subprocess.run):
    """Självbyggets kommandon: alltid utan nät (även install), alltid i självbyggets bild."""
    return pb.run_in_sandbox(workdir, command, network=False, timeout=timeout, run=run, image=image_tag())


def sidprov(wt):
    """Kommandobryggans node-prov, samma lista som CI kör (kontrakt.yml, som självbygget aldrig får ändra)."""
    try:
        src = (Path(wt) / '.github' / 'workflows' / 'kontrakt.yml').read_text(encoding='utf-8')
    except OSError:
        return []
    return list(dict.fromkeys(re.findall(r'^\s*node (sites-admin/test-[a-z0-9-]+\.cjs)\s*$', src, re.M)))


def prov(wt, paths, *, sandbox=sandbox):
    """Zeus egna prov i sandlådan innan något committas: molnets prov alltid, Kommandobryggans när den ändras.
    224: när sites-admin/ ändras byggs sidorna först om (PROV_BYGG); run_order tar med den ombyggda filen."""
    kommandon = [PROV_MOLN]
    if any(p.startswith('sites-admin/') for p in paths):
        kommandon += [PROV_BYGG, PROV_SIDA]
        kommandon += [('node', f) for f in sidprov(wt)]
    for cmd in kommandon:
        code, out = sandbox(wt, list(cmd), timeout=PROV_TID_S)
        if code != 0:
            raise pb.ByggFel(f"provet {' '.join(cmd)} gick inte igenom (slutkod {code}): {out[-400:]}")
    return True


# ---------------------------------------------------------------- körningen

def forbered(order, db, env):
    """Självbyggets villkor innan någon nyckel begärs, och run_order:s tillval för självbygget."""
    if db.installning('sjalvbygge.pa') is not True:
        raise pb.ByggFel('självbygget är avstängt (sjalvbygge.pa)')
    validate_order(order)
    app_id, key = env.get('ZEUS_BYGGARE_APP_ID', ''), env.get('ZEUS_BYGGARE_APP_KEY', '')
    run_id = int(env.get('GITHUB_RUN_ID', '0') or 0)

    def tokens(perms):
        return github_app.installation_token_sjalv(app_id, key, permissions=perms)
    return {'tokens': tokens, 'automerge': False, 'branch': branch(order, run_id), 'github': GitHub,
            'vakt': sv.provad, 'orderfil_i_pr': False, 'ws_factory': Arbetskatalog, 'tak_max_min': MAX_TID_MIN,
            'ci_timeout': CI_VANTA_S, 'sandbox': sandbox, 'bevis': None, 'prov': prov}


def main(env=None, *, make_client=None):
    return pp.kor_korning(env, make_client=make_client, forbered=forbered, version=VERSION)


if __name__ == '__main__':
    raise SystemExit(pp.kor_publikt(main))
