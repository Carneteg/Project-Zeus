"""Step 3 of the separated cloud build (docs/cloud/MOLNBYGGE.md and
MOLNBYGGE-KONTRAKT.md): the agent job's half. After the agent is done, the
build is committed, reviewed (one call through växeln, the diff as data),
packed as a git bundle and parked in the database (migration 134). Nothing
here runs the build's code, and nothing here pushes: the tests run in the
isolated test job (cloud/sandlada*.py) and the trusted publish job pushes
after zeus_moln_bygge_kontrollera.

Identity comes from trusted sources only: task and run from the claim and
GitHub's own run variables, type and project folder from the database row
the worker built its worktree from. The manifest is a locator for the next
jobs, never an authority (the publish job reads everything from
zeus_moln_bygge_hamta).
"""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sandlada  # noqa: E402

SCHEMA = 1
BUNDLE = 'bygge.bundle'
MANIFEST = 'bygge.json'
PARK_MINUTES = 90
SLUG = re.compile(r'^[a-z0-9-]{3,30}$')
UUID = re.compile(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
SHA = re.compile(r'^[0-9a-f]{40}$')
# Placeholder for the review: the tests have not run yet (they run in the
# isolated test job). The reviewer sees this instead of a result.
TESTER_EJ_KORDA = {'ok': None, 'antal': 0, 'misslyckade': 0,
                   'kommando': 'körs i det isolerade testjobbet efter parkeringen'}


class MolnbyggeFel(RuntimeError):
    """The build cannot be parked; the task fails with this reason."""


def run_identity(env=None):
    """(run_id, run_attempt) from GitHub's own variables for this run."""
    env = os.environ if env is None else env
    rid, att = str(env.get('GITHUB_RUN_ID', '')), str(env.get('GITHUB_RUN_ATTEMPT', ''))
    if not (rid.isdigit() and att.isdigit()) or int(rid) <= 0 or not 1 <= int(att) <= 100:
        raise MolnbyggeFel('körningens run_id eller run_attempt saknas eller är ogiltig')
    return int(rid), int(att)


def _git(cwd, *args):
    # No hooks and no background gc: only trusted git, never anything from the worktree.
    env = {'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'GIT_TERMINAL_PROMPT': '0',
           'HOME': os.environ.get('HOME', '/tmp'), **sandlada.GIT_NO_AUTO}
    return subprocess.run(['git', '-c', 'core.hooksPath=' + os.devnull, '-C', str(cwd), *args],
                          capture_output=True, text=True, check=True, timeout=120, env=env).stdout.strip()


def _sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(65536), b''):
            h.update(chunk)
    return h.hexdigest()


def pack(lev, sha, ut):
    """git bundle base..sha in ut/bygge.bundle. Returns (path, sha256)."""
    if not (SHA.match(str(lev.base or '')) and SHA.match(str(sha or ''))):
        raise MolnbyggeFel('bas eller commit saknas')
    if sha == lev.base:
        raise MolnbyggeFel('bygget har ingen ny commit')
    _git(lev.dir, 'merge-base', '--is-ancestor', lev.base, sha)
    ut = Path(ut)
    ut.mkdir(parents=True, exist_ok=True)
    path = ut / BUNDLE
    # A temporary ref names exactly the commit; the bundle advertises only that ref.
    ref = 'refs/zeus-moln/bygge'
    _git(lev.dir, 'update-ref', ref, sha)
    try:
        _git(lev.dir, 'bundle', 'create', str(path), f'{lev.base}..{ref}')
    finally:
        try:
            _git(lev.dir, 'update-ref', '-d', ref)
        except subprocess.CalledProcessError:
            pass
    if path.stat().st_size > sandlada.MAX_BUNDLE_BYTES:
        path.unlink()
        raise MolnbyggeFel('paketet är större än gränsen för testjobbet')
    return path, _sha256(path)


def manifest(task_id, run_id, run_attempt, base, sha, digest, typ, slug=None):
    if not UUID.match(str(task_id)) or typ not in ('zeus', 'projekt'):
        raise MolnbyggeFel('uppdragets identitet eller typ är ogiltig')
    data = {'schema': SCHEMA, 'task_id': str(task_id), 'run_id': run_id, 'run_attempt': run_attempt,
            'bas_sha': base, 'commit_sha': sha, 'paket_sha256': digest, 'typ': typ}
    if typ == 'projekt':
        if not SLUG.match(str(slug or '')):
            raise MolnbyggeFel('projektets mapp är ogiltig')
        data['projekt_slug'] = slug
    return data


def granskning_godkand(gr):
    # The database's own verdict (zeus_granskning_spara / _for), not the model's text.
    return isinstance(gr, dict) and gr.get('godkand') is True


def parkera(client, task, worker_id, lev, granskare, ut, env=None, kravs_granskning=True):
    """Commit, review, pack and park. Returns the parking response and the
    manifest. Raises MolnbyggeFel (nothing parked, nothing written) otherwise."""
    run_id, run_attempt = run_identity(env)
    task_id = str(task['id'])
    commit = lev.commit()
    if commit is None and hasattr(lev, 'huvud'):
        commit = lev.huvud()
    if commit is None:
        raise MolnbyggeFel('bygget ändrade inga filer; inget parkerades')
    sha, files = commit
    slug = getattr(lev, 'slug', None)
    typ = 'projekt' if slug else 'zeus'
    if typ == 'projekt' and hasattr(lev, 'kontroll'):
        # Static checks only (no execution): index.html, file sizes, secrets.
        k = lev.kontroll()
        if not k.get('ok'):
            raise MolnbyggeFel('projektets kontroll: ' + '; '.join(k.get('fel') or [])[:400])
    gr = None
    if granskare is not None:
        gr = granskare(lev, sha, files, dict(TESTER_EJ_KORDA))
    if kravs_granskning and not granskning_godkand(gr):
        utl = (gr or {}).get('utlatande') if isinstance(gr, dict) else None
        raise MolnbyggeFel(f'granskningen godkände inte committen ({utl or "ingen granskning"}); inget parkerades')
    path, digest = pack(lev, sha, ut)
    data = manifest(task_id, run_id, run_attempt, lev.base, sha, digest, typ, slug)
    try:
        svar = (client.rpc('zeus_moln_bygge_parkera', {
            'p_task': task_id, 'p_worker': worker_id, 'p_run_id': run_id, 'p_run_attempt': run_attempt,
            'p_paket_sha256': digest, 'p_bas_sha': lev.base, 'p_commit_sha': sha,
            'p_minuter': PARK_MINUTES}).execute()).data or {}
    except Exception as e:
        path.unlink(missing_ok=True)
        raise MolnbyggeFel(f'parkeringen nekades: {str(e)[:200]}') from None
    if not svar.get('id'):
        path.unlink(missing_ok=True)
        raise MolnbyggeFel('parkeringen gav inget läge')
    # Written last: the artifact exists only for a parked build.
    (Path(ut) / MANIFEST).write_text(json.dumps(data, ensure_ascii=False), encoding='utf-8')
    return svar, data


def leverera(client, task, worker_id, ut, env=None, kravs_granskning=True, parkerad_exc=None):
    """A drop-in for worker_v1_2.leverera_bygge / leverera_projekt in the
    cloud's agent job. It parks the build and then raises parkerad_exc (the
    worker's ByggeParkerat), so run_task neither completes nor fails the task:
    the database already holds it (running, no executor) for the publish job."""
    def leverera_fn(c, task_id, lev, granskare=None, steg=None):
        if str(task_id) != str(task['id']):
            raise MolnbyggeFel('leveransen gäller ett annat uppdrag')
        svar, data = parkera(c, task, worker_id, lev, granskare, ut, env, kravs_granskning)
        rad = (f"Molnbygge: parkerat ({data['commit_sha'][:12]}, paket {data['paket_sha256'][:12]}, "
               f"körning {data['run_id']}/{data['run_attempt']}). Testas isolerat och publiceras av "
               f"publiceringsjobbet efter databasens sista kontroll.")
        if parkerad_exc is not None:
            raise parkerad_exc(rad)
        return rad
    return leverera_fn
