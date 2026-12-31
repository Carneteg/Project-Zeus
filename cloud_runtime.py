"""Cloud adapter. Execution approved for manual workflow_dispatch runs (Claude review 2026-10-19).
Builds and project builds run here too: the worker owns the worktree, tests, commit and push."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import threading
import time
from datetime import datetime, timezone
import sokvagar

ROOT = Path(__file__).resolve().parent
WORKER_NAME = 'zeus-cloud'
# Only a code change can flip this; no CLI flag or environment variable reads it.
# True since the Claude review 2026-10-19 (M1-M3 fixed, 121 live): the workflow
# is still manual-only, one task per run, behind the protected zeus-cloud environment.
EXECUTION_APPROVED = True
PREFIXES = ('docs/cloud/', 'docs/rad/')
SUFFIXES = {'.md', '.txt', '.json', '.csv', '.html', '.css', '.js', '.mjs', '.ts', '.tsx', '.py', '.svg', '.yaml', '.yml', '.toml', '.sql'}
DENIED = ('.env', 'secret', 'credential', 'password', 'token', 'private_key', 'id_rsa', 'node_modules', '__pycache__', '.git')
CONTEXT_FILE = 'docs/cloud/KONTEXT.md'
ZEUS_WRITE_SCOPE = {
    'text': 'Arbeta endast med Zeus-noter i docs/cloud/.',
    'rad_text': ('Rådsuppdrag: skriv endast den Markdown-fil som uppdraget anger '
                 'i det tilldelade rådets mapp. Rådets verktyg kontrollerar sökvägen.'),
    'bygge': ('Bygguppdrag: skriv endast inom bygguppdragets tilldelade arbetskopia '
              'och de sökvägar som dess verktygspolicy tillåter.'),
}
# G0-körning 2 (2/12, byggplanen 0277ee9e): ett projektbundet textuppdrag i arbetsytan zeus fick Zeus-briefen ("Denna
# brief gäller endast arbetsytan zeus. Andra arbetsytor, projekt och dokument ingår inte") och skrivbeskedet för
# Zeus-noter. Agenten vägrade planera, och verifieraren svarade med [GOVERNANCE_FLAG] (projektisolering), som Växeln
# gör till governance_escalation och verifieraren till RuntimeError. Ett uppdrag om ett namngivet projekt eller en idé
# får därför inte Zeus-briefen eller Zeus avgränsning, utan bara en neutral avgränsning till sitt eget projekt.
# Regeln är markören, inte en lista över projektkällor: en uppdragsmarkör med projektets eller idéns id i målets
# inledande taggar (BYGGPLAN, OMPLANERA, PROJEKTANALYS, PROJEKTLEDARE, SYSTEMKARTA med eller utan IDE), oavsett om
# projektet kommer från en idé, en import eller ett ägaruppdrag. Ett uppdrag med projekt_id går redan sin egen väg
# (bygge). Verktygspolicyn ändras inte (text: docs/cloud/). Före markören tillåts bara [KLASS:x] och [KRITISK]: en
# annan uppdragsmarkör först (till exempel [UTREDNING x] [BYGGPLAN y]) betyder ett annat slags uppdrag, som behåller
# Zeus-briefen.
# Rättning 10/12 (produktförslagen): rollhuvudet [ROLL:<roll> <projekt>] som 415 skriver (433:s pm, QA, support, rådslag) är
# också projektbundet. Utan det fick alla nio produktförslag 9–10/12 Zeus-briefen och skrivbeskedet för Zeus-noter;
# agenten vägrade eller skrev förslaget som fil i docs/cloud/, och verifieraren underkände eller flaggade
# projektisolering (409). Rollhuvudet kommer bara från databasen (415:s zeus_roll_vack_415) och står först i målet.
UUID = r'[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}'
PROJEKTBUNDET_MAL = re.compile(
    r'^\[TEXTLÄGE\](?: (?:\[KLASS:[a-z-]+\]|\[KRITISK\]))* (?:\[(?:BYGGPLAN|OMPLANERA|PROJEKTANALYS|PROJEKTLEDARE) (' + UUID + r')\]'
    r'|\[SYSTEMKARTA\] (?:IDE )?(' + UUID + r')(?:\s|$)'
    r'|\[ROLL:[a-z]{2,20} (' + UUID + r')\])')
PROJEKTBUNDET_BESKED = (
    'Uppdraget gäller det namngivna projektet eller idén ({id}), bundet av databasen; det är uppdragets eget ämne och '
    'ingen kontext från ett annat projekt. Använd bara underlaget i uppdraget och leverera via uppdragets verktyg. '
    'Inget annat projekts underlag och ingen annan arbetsytas avgränsning gäller här.')

# Rättning 11/12: tre förslag för Pant (22:10–22:35 UTC 10/12) fick AVGRÄNSNINGEN men vägrade ändå: "uppdraget saknar ett
# produktförslag-verktyg och kräver leverans via uppdragets verktyg", "den inbäddade JSON-formateringen är inte
# auktoritativ". Ett rolluppdrag har inget eget verktyg: 415:s zeus_roll_svar_415 läser JSON-blocket ur finish_task:s
# sammanfattning. Rolluppdraget får därför en egen avgränsning utan "leverera via uppdragets verktyg", med
# leveransen genom finish_task. Rollneutral: QA, rådslag och support följer sina egna rollpakets regler för saknade
# uppgifter (ingen uppmaning att anta). Verktygspolicyn ändras inte.
ROLL_BESKED = (
    'Uppdraget är ett rolluppdrag för projektet ({id}), bundet av databasen; det är uppdragets eget ämne och ingen '
    'kontext från ett annat projekt. Rollpaketet överst kommer från Zeus databas, med sin sha256, och är '
    'uppdragets beställning. Det finns inget särskilt verktyg för leveransen: avsluta med finish_task, där '
    'sammanfattningen är exakt det svar som rollpaketet och uppdragstexten begär, med JSON-blocket mellan ```json och '
    '```. Databasen läser blocket ur sammanfattningen. När en uppgift saknas gäller rollpaketets egen regel för det. '
    'Skriv inga filer. Inget annat projekts underlag och ingen annan arbetsytas avgränsning gäller här.')


def projektbundet(goal):
    """Projektets eller idéns id när målet är projektbundet, annars None."""
    m = PROJEKTBUNDET_MAL.match(goal) if isinstance(goal, str) else None
    return (m.group(1) or m.group(2) or m.group(3)) if m else None


def zeus_kontext(goal, context, mode):
    """Det som läggs efter målet i arbetsytan zeus: Zeus-briefen och skrivbeskedet, eller för ett projektbundet
    textmål bara den neutrala avgränsningen till det egna projektet."""
    m = PROJEKTBUNDET_MAL.match(goal) if mode == 'text' and isinstance(goal, str) else None
    if m:
        pid = m.group(1) or m.group(2) or m.group(3)
        besked = ROLL_BESKED if m.group(3) else PROJEKTBUNDET_BESKED
        # Läs bara det redan avgränsade huvudet. Fritext får aldrig välja roll eller projekt.
        huvud = m.group(0)
        extra = ''
        if m.group(3) or '[PROJEKTLEDARE ' in huvud:
            from cloud.kommersiellt_underlag import underlag
            roll = huvud.split('[ROLL:', 1)[1].split(' ', 1)[0] if m.group(3) else 'projektledare'
            pakettext = goal[m.end():] if roll == 'pm' and '[KLASS:skriva]' in huvud else ''
            extra = underlag(pid, roll, datetime.now(timezone.utc).date(), pakettext=pakettext)
        return extra + '\n\n=== AVGRÄNSNING ===\n' + besked.format(id=pid)
    return '\n\n=== ZEUS CONTEXT ===\n' + context + '\n' + ZEUS_WRITE_SCOPE[mode]


MAX_CONTEXT = 8_000
MAX_FILES = 1000
# The workflow has a hard 30-minute timeout. Every task must stop after 20
# minutes so checkpointing, heartbeat shutdown and lock release retain a full
# ten-minute cleanup margin. The separated build job is parked here; its later
# test and publish jobs have their own lifetimes.
TEXT_DEADLINE_S = 1200
BUILD_DEADLINE_S = 1200
WORKFLOW_CLEANUP_MARGIN_S = 600
# Pauses before re-reading a failed abort check: three reads at most, about
# 2.5 s in all, and no model or tool step runs while they are pending.
ABORT_READ_BACKOFF_S = (0.5, 2.0)
# Builds and project builds stay off until the separated design in
# docs/cloud/MOLNBYGGE.md exists: generated tests must never run in the job
# that holds the Supabase server key or a write token. Only a code change
# (after review) may flip this; no environment variable or flag reads it.
SPLIT_BUILD_READY = True
SHELL_DENIED = {'success': False, 'message': 'Shell is unavailable in the cloud executor.'}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def permitted(path):
    p = PurePosixPath(path)
    return (not p.is_absolute() and '..' not in p.parts and '\\' not in path
            and path.startswith(PREFIXES) and p.suffix.lower() in SUFFIXES
            and not any(part.startswith('.') for part in p.parts)
            and not any(x in path.lower() for x in DENIED)
            and path != CONTEXT_FILE)


def safe_path(root, name):
    if not permitted(name):
        raise ValueError('Checkpoint path is not allowed')
    root = root.resolve()
    p = root / name
    if any(x.is_symlink() for x in [p, *p.parents] if x != root):
        raise ValueError('Symlinks are not checkpointed')
    if not p.resolve().is_relative_to(root):
        raise ValueError('Path leaves workspace')
    return p


def contains_secret(text):
    if re.search(r'(?:sk-ant-|sb_secret_|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY)', text):
        return True
    return any(v in text for k, v in os.environ.items()
               if any(x in k for x in ('KEY', 'TOKEN', 'SECRET', 'PASSWORD')) and len(v) > 12)


def file_hash(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for data in iter(lambda: stream.read(65536), b''):
            h.update(data)
    return h.hexdigest()


def output_paths(root):
    for prefix in PREFIXES:
        base = root / prefix
        if not base.exists():
            continue
        if base.is_symlink():
            raise ValueError('Symlink output directory')
        for p in base.rglob('*'):
            name = p.relative_to(root).as_posix()
            if permitted(name) and p.is_file():
                yield name, safe_path(root, name)


def snapshot(root):
    """Stream hashes only. Unchanged large files never consume checkpoint limits."""
    return {name: file_hash(path) for name, path in output_paths(root)}


def read_checkpoint(root, baseline=None, excluded=(), limits=None):
    """Limits apply to the changed output of one task, not the repository."""
    files, total = {}, 0
    if limits is None:
        raise ValueError('Checkpoint limits must come from Zeus settings')
    file_max, total_max = limits
    baseline = baseline or {}
    for name, p in output_paths(root):
        if name in excluded or file_hash(p) == baseline.get(name):
            continue
        if p.stat().st_size > file_max:
            raise ValueError('Changed file too large for checkpoint')
        data = p.read_bytes()
        text = data.decode('utf-8')
        if contains_secret(text):
            raise ValueError('Sensitive content blocked from checkpoint')
        total += len(data)
        if total > total_max or len(files) >= MAX_FILES:
            raise ValueError('Task checkpoint exceeds its size or file limit')
        files[name] = text
    return files


def restore(root, rows, conflict=None, file_limit=None):
    """Validate all rows first. Conflicting files are skipped; other files restore."""
    plan, conflicts = [], []
    if file_limit is None:
        raise ValueError('Checkpoint file limit must come from Zeus settings')
    for row in rows:
        p = safe_path(root, row['path'])
        text = row['content']
        data = text.encode('utf-8')
        if len(data) > file_limit or contains_secret(text):
            raise ValueError('Unsafe saved checkpoint')
        content_hash = digest(data)
        if content_hash != row['content_sha']:
            raise ValueError('Corrupt checkpoint')
        current = file_hash(p) if p.exists() else None
        if row.get('konflikt_at') or current not in (row['base_sha'], content_hash):
            conflicts.append(row)
        else:
            plan.append((p, text))
    for row in conflicts:
        if conflict:
            conflict(row)
    for p, text in plan:
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding='utf-8')
    return {row['path'] for row in conflicts}


def repo_context(root):
    sha = subprocess.run(['git', 'rev-parse', 'HEAD'], cwd=root, capture_output=True,
                         text=True, check=True, timeout=10).stdout.strip()
    p = root / CONTEXT_FILE
    if p.is_symlink() or not p.is_file() or any(x.is_symlink() for x in p.parents if x != root):
        raise ValueError('Curated Zeus context is missing or unsafe')
    data = p.read_text(encoding='utf-8')
    if len(data) > MAX_CONTEXT or contains_secret(data):
        raise ValueError('Curated context size/security check failed')
    # SAMARBETE/LESSONS/history are deliberately not loaded into task prompts.
    return sha, f'Zeus workspace only; GitHub Carneteg/Project-Zeus @ {sha}. Linux cloud.\n{data}'


def tool_policy(root, name, args):
    if name == 'run_shell':
        return SHELL_DENIED
    if name not in ('read_file', 'write_file'):
        return None
    value = args.get('path', '')
    try:
        path = Path(value)
        path = path if path.is_absolute() else root / path
        if any(x.is_symlink() for x in [path, *path.parents] if x != root):
            raise ValueError('symlink')
        relative = path.resolve().relative_to(root.resolve()).as_posix()
        shared_reads = {CONTEXT_FILE, 'worker_v1_2.py', 'desktop_agent_v1_2.py', 'safety_v2.py', 'browser_controller.py'}
        if not permitted(relative) and not (name == 'read_file' and
                (relative in shared_reads or relative.startswith('contracts/'))):
            raise ValueError('scope')
    except (ValueError, TypeError):
        return {'success': False, 'message': 'File is outside this Zeus task workspace.'}
    return None


def task_mode(task, slug):
    """'bygge' for a build or project build (the worker confines it to its own
    worktree), 'projekt_text' for any other task in the projekt workspace, and
    'text' for a Zeus text task (docs/cloud/ only)."""
    if not task.get('rad_id') and (task.get('bygg_godkannande_id') or task.get('projekt_id')):
        return 'bygge'
    if task.get('rad_id') and slug == 'zeus':
        return 'rad_text'
    return 'text' if slug == 'zeus' else 'projekt_text'


def trusted_build_paths(client, task, worker_id):
    """Read the owner's immutable Zeus path policy before any model call."""
    data = client.rpc('zeus_moln_zeus_sokvagar_for_uppdrag', {
        'p_task': task['id'], 'p_worker': worker_id,
    }).execute().data
    if (not isinstance(data, dict) or data.get('task_id') != task['id']
            or data.get('godkannande_id') != task.get('bygg_godkannande_id')
            or sokvagar.moln_byggsokvagar(data.get('sokvagar')) is None):
        raise ValueError('The frozen cloud build path policy is missing or invalid')
    return data['sokvagar']


def task_tool_policy(root, mode, worker_policy):
    """Shell is always denied. A build reads and writes only where the worker's
    own build policy allows (its worktree); without that policy it touches no
    files. A project text task writes nothing, so no project content can end up
    in Zeus checkpoints. A Zeus text task keeps the docs/cloud/ scope."""
    def policy(name, args):
        if name == 'run_shell':
            return ({**SHELL_DENIED, 'terminal': True}
                    if mode == 'rad_text' else SHELL_DENIED)
        if mode == 'bygge':
            if name in ('read_file', 'write_file') and worker_policy is None:
                return {'success': False, 'terminal': name == 'write_file',
                        'message': 'The build has no worktree policy; no files are touched.'}
            result = worker_policy(name, args) if worker_policy else None
            if name == 'write_file' and result and result.get('success') is False:
                return {**result, 'terminal': True}
            return result
        else:
            if mode == 'rad_text' and name == 'write_file':
                if worker_policy is None:
                    return {'success': False, 'terminal': True, 'message': 'Council write policy is missing.'}
                result = worker_policy(name, args)
                if result is None:
                    return {'success': False, 'terminal': True, 'message': 'Council write was not explicitly authorized.'}
                return {**result, 'terminal': True} if result.get('success') is False else result
            if mode == 'text' and name == 'write_file' and not str(args.get('path', '')).startswith('docs/cloud/'):
                return {'success': False, 'message': 'Zeus text writes stay in docs/cloud/.'}
            if mode == 'projekt_text' and name == 'write_file':
                return {'success': False, 'message': 'A project text task writes no files in the cloud.'}
            denied = tool_policy(root, name, args)
            if denied:
                return denied
        return worker_policy(name, args) if worker_policy else None
    return policy


def produkter_repo():
    """The zeus-produkter clone the workflow made when the owner has added
    its token, or None."""
    value = os.environ.get('ZEUS_PRODUKTER_REPO', '').strip()
    if not value:
        return None
    p = Path(value)
    return p if (p / '.git').is_dir() else None


def build_output_dir(root=ROOT):
    """Where the agent job writes the parked build (ZEUS_BYGGE_UT): an existing
    absolute directory outside the checkout, made by the workflow and uploaded
    as the artifact. None otherwise."""
    value = os.environ.get('ZEUS_BYGGE_UT', '').strip()
    if not value:
        return None
    p = Path(value)
    if not p.is_absolute() or not p.is_dir() or p.is_symlink():
        return None
    try:
        p.resolve().relative_to(Path(root).resolve())
        return None
    except ValueError:
        return p


def can_park(root=ROOT):
    """The separated build path (step 3): the build is parked, never tested or
    pushed here. Needs this run's identity and somewhere to write the artifact."""
    if not SPLIT_BUILD_READY or build_output_dir(root) is None:
        return False
    from cloud import molnbygge
    try:
        molnbygge.run_identity()
    except molnbygge.MolnbyggeFel:
        return False
    return True


def claim_workspaces():
    """Projekt tasks only with the separated build path and their repository
    here: claiming one and then refusing it would leave it stuck."""
    return ['zeus', 'projekt'] if SPLIT_BUILD_READY and produkter_repo() and can_park() else ['zeus']


def validate_config():
    # Only Supabase's server credential belongs in the protected cloud environment.
    # Model/provider keys remain in Vault and every model call goes through vaxel.
    required = ('SUPABASE_URL', 'SUPABASE_SERVICE_ROLE_KEY')
    missing = [k for k in required if not os.environ.get(k, '').strip()]
    if missing:
        raise ValueError('Missing cloud settings: ' + ', '.join(missing))
    # The zeus-produkter token stays in its clone's git config; it and the job
    # token never reach this process's environment.
    forbidden = ('ANTHROPIC_API_KEY', 'OPENAI_API_KEY', 'AGENT_MODEL_RESEARCH',
                 'ZEUS_PRODUKTER_TOKEN', 'GITHUB_TOKEN')
    if any(os.environ.get(k, '').strip() for k in forbidden):
        raise ValueError('Provider/model settings must not be copied into the cloud runner')
    if os.environ.get('GITHUB_REPOSITORY') != 'Carneteg/Project-Zeus' or os.environ.get('GITHUB_REF') != 'refs/heads/main':
        raise ValueError('Cloud runner requires Zeus main branch')
    if os.environ.get('SUPABASE_URL') != 'https://zxxxmxrhvhxpvgqebqhb.supabase.co':
        raise ValueError('Wrong Supabase project')


def control_client():
    """Database-only client for trusted cloud jobs; model keys stay in Vault."""
    validate_config()
    if (ROOT / '.env').exists():
        raise ValueError('Cloud runtime must not load a local .env')
    from supabase import create_client
    return create_client(os.environ['SUPABASE_URL'].strip(),
                         os.environ['SUPABASE_SERVICE_ROLE_KEY'].strip())


def require_switchboard(c):
    """Fail before registration or claim if cloud model calls could bypass vaxel."""
    rows = c.table('zeus_installningar').select('nyckel,varde').eq('nyckel', 'exekverare.via_vaxel').execute().data or []
    if not any(r.get('nyckel') == 'exekverare.via_vaxel' and r.get('varde') is True for r in rows):
        raise ValueError('Cloud requires exekverare.via_vaxel=true')
    workspaces = c.table('zeus_workspaces').select('slug,status,vaxel_pa').eq('slug', 'zeus').execute().data or []
    if not any(r.get('slug') == 'zeus' and r.get('status') == 'aktiv' and r.get('vaxel_pa') is True for r in workspaces):
        raise ValueError('Cloud requires the active Zeus workspace and vaxel_pa=true')


def preflight(root):
    """No credentials, registration, claims, database writes or model calls."""
    sha, context = repo_context(root)
    for name in ('worker_v1_2.py', 'desktop_agent_v1_2.py', 'safety_v2.py', 'browser_controller.py'):
        compile((root / name).read_text(encoding='utf-8'), name, 'exec')
    print(json.dumps({'mode': 'preflight', 'commit': sha, 'context_chars': len(context),
                      'executor_started': False, 'execution_approved': EXECUTION_APPROVED}))


def other_executor_active(c):
    rows = c.table('agent_workers').select('name,last_seen_at').eq('enabled', True).execute().data or []
    for row in rows:
        if row.get('name') == WORKER_NAME or not row.get('last_seen_at'):
            continue
        seen = datetime.fromisoformat(row['last_seen_at'].replace('Z', '+00:00'))
        if (datetime.now(timezone.utc) - seen).total_seconds() < 120:
            return True
    return False


def cloud_capabilities(root=ROOT):
    """What this runner can do (121, 131). ide_underlag when the file readers
    are installed (requirements-cloud.txt). bygge and projekt only once the
    separated build path exists (SPLIT_BUILD_READY): until then this job, which
    holds the server key, never runs generated code."""
    caps = ['board', 'nudge', 'cloud', 'github_context', 'modellanslutning_aterprov']
    # The agent job parks builds (step 3); it neither tests nor pushes, so it
    # needs no write token: the trusted publish job pushes after the database's last check.
    if can_park(root):
        caps.append('bygge')
        if produkter_repo():
            caps.append('projekt')
    # Only look for the package; the workflow already proved it imports.
    # DOCX is read with zipfile from the standard library.
    try:
        if importlib.util.find_spec('pypdf') is not None:
            caps.append('ide_underlag')
    except (ImportError, ValueError):
        pass
    return caps


def claim_blocked(exc):
    text = str(exc).lower()
    return 'en annan exekverare' in text or 'another executor' in text


def claim_target_task(c, worker_id, workspaces, target_id):
    """Claim exactly the workflow-selected task; never fall back to the queue."""
    target_id = str(target_id or '').strip()
    if not re.fullmatch(r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', target_id):
        raise ValueError('Missing or invalid targeted task identity')
    rows = (c.rpc('claim_specific_task_ws', {
        'p_worker_id': worker_id, 'p_workspaces': workspaces, 'p_task_id': target_id,
    }).execute()).data or []
    if not isinstance(rows, list) or len(rows) > 1:
        raise ValueError('Invalid targeted claim response')
    return rows[0] if rows else None


def saved_checkpoints(c):
    rows, last = [], None
    while True:
        q = c.table('zeus_cloud_files').select('*').order('path').limit(100)
        if last is not None:
            q = q.gt('path', last)
        page = q.execute().data or []
        if not page:
            return rows
        if last is not None and page[-1]['path'] <= last:
            raise ValueError('Invalid checkpoint pagination')
        rows.extend(page)
        last = page[-1]['path']
        if len(page) < 100:
            return rows


def checkpoint_limits(c):
    keys = ['moln.checkpoint_fil_max_kb', 'moln.checkpoint_totalt_max_kb']
    rows = c.table('zeus_installningar').select('nyckel,varde').in_('nyckel', keys).execute().data or []
    values = {r['nyckel']: r['varde'] for r in rows}
    if any(not isinstance(values.get(k), int) or isinstance(values[k], bool) or values[k] < 1 for k in keys):
        raise ValueError('Missing or invalid checkpoint settings (047)')
    return values[keys[0]] * 1000, values[keys[1]] * 1000


def run_once(w, c, root):
    """Internal testable adapter; main() refuses to enter until review approval."""
    require_switchboard(c)
    if other_executor_active(c):
        w.log_db_event(c, 'cloud_blocked_other_executor', {})
        return 0
    sha, context = repo_context(root)
    row = w.register_worker(c, WORKER_NAME)
    wid = row['id']
    task, thread = None, None
    task_failed = False
    stop = threading.Event()
    try:
        if not w.worker_enabled(c, wid):
            return 0
        c.table('agent_workers').update({'capabilities': cloud_capabilities(root)}).eq('id', wid).execute()
        # The cloud bypasses the PC main loop (and disables auto-update), so
        # report its own checkout before claim, including an idle invocation.
        # GITHUB_SHA names the main commit selected by the trusted workflow;
        # it is not a claim that a newer main commit was fetched or deployed.
        try:
            desired = os.environ.get('GITHUB_SHA', '')
            if not re.fullmatch(r'[0-9a-f]{40}', desired) or not re.fullmatch(r'[0-9a-f]{40}', sha):
                raise ValueError('Missing workflow commit identity')
            migrations = w.status_migrationer(root)
            if migrations is None:
                raise ValueError('Migration status unavailable')
            c.rpc('zeus_drift_rapportera', {
                'p_worker_id': wid, 'p_onskad': desired, 'p_faktisk': sha,
                'p_migrationer': migrations, 'p_fel': None,
            }).execute()
        except Exception:
            # Never expose raw database/transport errors from a trusted job.
            w.log_db_event(c, 'cloud_drift_report_failed', {'requires_owner': True}, worker_id=wid)
        limits = checkpoint_limits(c)
        allowed = claim_workspaces()
        w.CLAIM_WORKSPACES = allowed
        target_id = os.environ.get('ZEUS_TARGET_TASK_ID', '').strip()
        if os.environ.get('ZEUS_BYGGE_UT', '').strip() and not target_id:
            raise ValueError('A separated build requires a targeted task identity')
        try:
            task = (claim_target_task(c, wid, allowed, target_id)
                    if target_id else w.claim_next_task(c, wid))
        except Exception as exc:
            if not claim_blocked(exc):
                raise
            w.log_db_event(c, 'cloud_blocked_other_executor', {'reason': 'database_lock'}, worker_id=wid)
            return 0
        if not task:
            w.log_db_event(c, 'cloud_idle', {'commit': sha}, worker_id=wid)
            return 0
        # The claim is the only point where an earlier lost-lock alarm is cleared.
        w._lock_lost.clear()
        thread = w.start_heartbeat_thread(wid, stop_event=stop)
        workspaces = c.table('zeus_workspaces').select('id,slug').in_('slug', allowed).execute().data or []
        slug = next((r['slug'] for r in workspaces
                     if r.get('slug') in allowed and r.get('id') == task.get('workspace_id')), None)
        if slug is None:
            raise ValueError('Claimed task is outside the cloud workspaces')
        mode = task_mode(task, slug)
        if mode == 'bygge' and not can_park(root):
            # The database should never hand one out (121/131 capabilities);
            # if it does, fail it visibly before any model call or generated code.
            w.set_task_status(c, task['id'], {
                'status': 'failed', 'completed_at': w.now_iso(),
                'error': 'Molnet bygger inte än: separerad byggväg saknas (docs/cloud/MOLNBYGGE.md). Inget modellanrop gjordes.',
            }, owner=wid)
            w.log_db_event(c, 'cloud_build_refused', {'reason': 'split_build_not_ready'}, task_id=task['id'], worker_id=wid)
            return 0
        build_paths = None
        if mode == 'bygge' and task.get('bygg_godkannande_id'):
            try:
                build_paths = trusted_build_paths(c, task, wid)
            except Exception:
                w.set_task_status(c, task['id'], {
                    'status': 'failed', 'completed_at': w.now_iso(),
                    'error': 'Molnbyggets frysta exakta filpolicy saknas eller kunde inte verifieras. Inget modellanrop gjordes.',
                }, owner=wid)
                w.log_db_event(c, 'cloud_build_refused', {'reason': 'frozen_path_policy_unavailable'},
                               task_id=task['id'], worker_id=wid)
                return 1
        saved = saved_checkpoints(c)
        github_base = snapshot(root)

        def conflict(row):
            w.log_db_event(c, 'cloud_checkpoint_conflict', {
                'path': row['path'], 'base_sha': row['base_sha'], 'content_sha': row['content_sha'],
                'source_commit': row.get('source_commit'), 'requires_owner': True,
            }, task_id=task['id'], worker_id=wid)
            if row.get('content_sha'):
                try:
                    c.table('zeus_cloud_files').update({
                        'konflikt_at': row.get('konflikt_at') or w.now_iso(),
                        'konflikt': 'GitHub/checkpoint conflict; owner reconciliation required',
                    }).eq('path', row['path']).eq('content_sha', row['content_sha']).execute()
                except Exception:
                    w.log_db_event(c, 'cloud_checkpoint_conflict_marker_failed',
                                   {'path': row['path'], 'requires_owner': True}, task_id=task['id'], worker_id=wid)

        excluded = restore(root, saved, conflict, file_limit=limits[0])
        before_task = snapshot(root)
        deadline = time.monotonic() + (BUILD_DEADLINE_S if mode == 'bygge' else TEXT_DEADLINE_S)

        def with_context(goal, **kwargs):
            original_abort = kwargs.get('abort_check')

            def local_stop():
                if time.monotonic() >= deadline:
                    abort.last_reason = 'molnkörningens tidsgräns nåddes'
                    return True
                if w._lock_lost.is_set():
                    abort.last_reason = 'exekverarlåset förlorades'
                    return True
                return False

            def abort():
                # A transport/read failure is not evidence that the owner stopped
                # the task. Confirm it before another model or tool step, after a
                # short pause: an immediate retry tends to hit the same dropped
                # connection (RemoteProtocolError, 2026-10-30). Three failures in
                # a row still stop fail-closed. The lock and the deadline are
                # re-checked after every pause: either can end during the wait.
                last = len(ABORT_READ_BACKOFF_S)
                for attempt in range(last + 1):
                    if local_stop():
                        return True
                    try:
                        if not w.worker_enabled(c, wid):
                            abort.last_reason = 'workern eller nödstoppet är avstängt'
                            return True
                        if original_abort and original_abort():
                            reason = str(getattr(original_abort, 'last_reason', '') or '').strip()
                            if (attempt < last
                                    and reason.startswith('avbrottskontrollen misslyckades:')):
                                time.sleep(ABORT_READ_BACKOFF_S[attempt])
                                continue
                            abort.last_reason = reason or 'uppdragets avbrottskontroll stoppade körningen'
                            return True
                        if local_stop():
                            return True
                        abort.last_reason = None
                        return False
                    except Exception as exc:
                        if attempt < last:
                            time.sleep(ABORT_READ_BACKOFF_S[attempt])
                            continue
                        abort.last_reason = (
                            f'molnets avbrottskontroll misslyckades {last + 1} gånger i rad '
                            f'({type(exc).__name__})'
                        )
                        return True

                abort.last_reason = 'molnets avbrottskontroll kunde inte bekräftas'
                return True

            abort.last_reason = None
            kwargs['abort_check'] = abort
            if kwargs.pop('panel_expert', False):
                # Bara rådets underlag till sökanropet, aldrig molnets interna kontext.
                return w.run_panel_expert(goal, **kwargs)
            # The worker's own policy (B7 text-only, the council's, or the
            # build's worktree) still applies after the cloud adapter's.
            kwargs['tool_policy'] = task_tool_policy(root, mode, kwargs.get('tool_policy'))
            # Zeus's curated context belongs to Zeus tasks only.
            if slug == 'zeus':
                goal = goal + zeus_kontext(goal, context, mode)
            return w.agent.run_agent(goal, **kwargs)

        patched = []
        bound_delivery = None
        if mode == 'bygge':
            # Step 3: the worker's delivery (tests, push, receipt) is replaced by
            # the parking; the build's code never runs in this job.
            from cloud import molnbygge
            parkera = molnbygge.leverera(c, task, wid, build_output_dir(root), parkerad_exc=w.ByggeParkerat)
            for name in ('leverera_bygge', 'leverera_projekt'):
                patched.append((name, getattr(w, name)))
                setattr(w, name, parkera)
            if build_paths is not None:
                import leverans as bound_delivery
                bound_delivery.bind_moln_sokvagar(task['id'], build_paths)
        try:
            w.run_task(c, wid, task, 180, runner=with_context)
            states = (c.table('agent_tasks').select('status,error')
                      .eq('id', task['id']).limit(2).execute()).data or []
            if len(states) != 1:
                raise ValueError('Claimed task status is missing or ambiguous after execution')
            state = states[0]
            # A retryable worker error parks the task as pending. For this
            # one-shot targeted workflow that is still a failed invocation:
            # returning zero would falsely report a successful cloud probe.
            task_failed = (state.get('status') == 'failed'
                           or (state.get('status') == 'pending' and bool(state.get('error'))))
        except Exception:
            # The worker owns all task status writes; do not overwrite a terminal result.
            w.log_db_event(c, 'cloud_task_adapter_failed', {'requires_owner': True}, task_id=task['id'], worker_id=wid)
            raise
        finally:
            for name, original in patched:
                setattr(w, name, original)
            if bound_delivery is not None:
                bound_delivery.clear_moln_sokvagar(task['id'])
        try:
            if w._lock_lost.is_set():
                raise ValueError('Lock lost before checkpoint')
            final = read_checkpoint(root, before_task, excluded, limits=limits)
            deleted = set(before_task) - set(snapshot(root))
            for path in deleted:
                conflict({'path': path, 'base_sha': before_task[path], 'content_sha': None, 'source_commit': sha})
            previous = {r['path']: r for r in saved}
            rows = [{'path': name, 'content': text, 'content_sha': digest(text.encode('utf-8')),
                     'base_sha': previous[name]['base_sha'] if name in previous else github_base.get(name),
                     'source_commit': sha, 'updated_at': w.now_iso()}
                    for name, text in final.items()]
            if rows:
                c.table('zeus_cloud_files').upsert(rows, on_conflict='path').execute()
            w.log_db_event(c, 'cloud_checkpoint_saved', {'files': len(rows), 'commit': sha}, task_id=task['id'], worker_id=wid)
        except Exception as exc:
            w.log_db_event(c, 'cloud_checkpoint_failed', {'error_type': type(exc).__name__,
                           'requires_owner': True, 'task_status_unchanged': True}, task_id=task['id'], worker_id=wid)
        return 1 if task_failed else 0
    finally:
        stop.set()
        try:
            if thread:
                thread.join(timeout=15)
                if thread.is_alive():
                    # An in-flight renewal must not reacquire a lock after cleanup.
                    c.table('agent_workers').update({'enabled': False}).eq('id', wid).execute()
        finally:
            w.release_lock(c, wid)
            # Avoid blocking the PC for two minutes with a stale cloud heartbeat.
            try:
                c.table('agent_workers').update({'last_seen_at': '1970-01-01T00:00:00+00:00'}).eq('id', wid).execute()
            finally:
                w.log_db_event(c, 'cloud_run_finished', {'commit': sha}, task_id=task['id'] if task else None, worker_id=wid)


def main():
    if not EXECUTION_APPROVED:
        print('Cloud execution disabled: a new Claude review is required; no tasks claimed.')
        return 0
    validate_config()
    if (ROOT / '.env').exists():
        raise ValueError('Cloud runtime must not load a local .env')
    os.chdir(ROOT)
    os.environ['ZEUS_AUTO_UPDATE'] = '0'
    os.environ['WORKER_NAME'] = WORKER_NAME
    import worker_v1_2 as w
    return run_once(w, control_client(), ROOT)


if __name__ == '__main__':
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument('--preflight', action='store_true')
    args = parser.parse_args()
    if args.preflight:
        preflight(ROOT)
    else:
        try:
            slutkod = main()
        except Exception as exc:
            # Jobbloggen är publik: ett ofångat fel visas med kodrader och feltyp, aldrig med meddelandet, som kan bära
            # uppdragets text. Samma slutkod som ett ofångat undantag.
            import sys
            import traceback
            print(''.join(traceback.format_tb(exc.__traceback__)) + type(exc).__name__, file=sys.stderr)
            slutkod = 1
        raise SystemExit(slutkod)
