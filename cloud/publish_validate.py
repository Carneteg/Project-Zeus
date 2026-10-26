"""Trusted, credential-free validation of an untrusted publication bundle.

The caller supplies identity and target policy from the database, never from
the artifact. This module neither executes bundle contents nor pushes Git refs.
Use trusted publisher code, not a copy extracted from the bundle.
"""
import base64
import binascii
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import selectors
import subprocess
import tempfile
import time
import uuid

MAX_BUNDLE = 50_000_000
MAX_TREE = 50_000_000
MAX_FILE = 5_000_000
MAX_FILES = 5000
EXTENSIONS = {'.html', '.css', '.js', '.json', '.svg', '.png', '.jpg', '.jpeg', '.webp', '.ico', '.txt', '.xml'}
PROTECTED = {'cloud_runtime.py', 'safety_v2.py', 'sokvagar.py', 'worker_v1_2.py', 'desktop_agent_v1_2.py'}
ZEUS_PROBE_SCRIPT = re.compile(r'^scripts/zeus_cloud_probe_(\d{8})_v([1-9][0-9]*)\.py$')
ZEUS_PROBE_TEST = re.compile(r'^tests/test_zeus_cloud_probe_(\d{8})_v([1-9][0-9]*)\.py$')
IDENTITY = ('task_id', 'run_id', 'run_attempt', 'bas_sha', 'commit_sha', 'paket_sha256', 'typ')
SECRET = re.compile(rb'github_pat_[A-Za-z0-9_]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|sk-(?:proj-)?[A-Za-z0-9_-]{20,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|(?:SUPABASE_SERVICE_ROLE_KEY|ZEUS_PRODUKTER_TOKEN)\s*[=:]\s*[\"\x27]?[A-Za-z0-9_.-]{20,}')
SERVICE_SECRET = re.compile(rb'sb_secret_[A-Za-z0-9_-]{20,}|(?:sk|rk)_live_[A-Za-z0-9]{20,}|whsec_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}')
JWT = re.compile(rb'[A-Za-z0-9_-]{2,1024}\.([A-Za-z0-9_-]{2,8192})\.[A-Za-z0-9_-]{1,1024}')


def contains_credential(content):
    """Heuristic publication filter; never return or log a matched value."""
    if SECRET.search(content) or SERVICE_SECRET.search(content):
        return True
    for match in JWT.finditer(content):
        payload = match.group(1)
        try:
            decoded = base64.b64decode(payload + b'=' * (-len(payload) % 4), altchars=b'-_', validate=True)
            claims = json.loads(decoded)
        except (ValueError, UnicodeError, binascii.Error, RecursionError):
            continue
        if isinstance(claims, dict) and claims.get('role') == 'service_role':
            return True
    return False


class PublicationRejected(ValueError):
    pass


def _zeus_probe_pair(paths):
    if (not isinstance(paths, (list, tuple)) or len(paths) != 2
            or any(not isinstance(path, str) for path in paths)
            or len(set(paths)) != 2):
        return None
    script = next((match for path in paths
                   if (match := ZEUS_PROBE_SCRIPT.fullmatch(path))), None)
    test = next((match for path in paths
                 if (match := ZEUS_PROBE_TEST.fullmatch(path))), None)
    return set(paths) if script and test and script.groups() == test.groups() else None


def _reject(message):
    raise PublicationRejected(message)


def _json(value, limit):
    try:
        raw = value if isinstance(value, bytes) else value.encode() if isinstance(value, str) else json.dumps(value, allow_nan=False).encode()
        if len(raw) > limit:
            _reject('JSON exceeds size limit')
        def pairs(items):
            result = {}
            for key, val in items:
                if key in result:
                    _reject('Duplicate JSON key')
                result[key] = val
            return result
        result = json.loads(raw, object_pairs_hook=pairs, parse_constant=lambda _: _reject('Non-finite JSON'))
        if not isinstance(result, dict):
            _reject('JSON object required')
        return result
    except (TypeError, ValueError, UnicodeError) as exc:
        raise PublicationRejected('Invalid bounded JSON') from exc


def _git(repo, *args, limit=512_000):
    """No ambient Git configuration, credentials, hooks or unbounded output."""
    env = {'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'HOME': '/nonexistent',
           'GIT_CONFIG_NOSYSTEM': '1', 'GIT_CONFIG_GLOBAL': os.devnull,
           'GIT_TERMINAL_PROMPT': '0', 'GIT_NO_REPLACE_OBJECTS': '1',
           'GIT_LITERAL_PATHSPECS': '1'}
    cmd = ['git', '-c', 'core.hooksPath=' + os.devnull, '-c', 'gc.auto=0',
           '-c', 'maintenance.auto=false', '-C', str(repo), *args]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env)
    output = bytearray()
    deadline = time.monotonic() + 60
    try:
        with selectors.DefaultSelector() as poll:
            poll.register(proc.stdout, selectors.EVENT_READ)
            while True:
                if time.monotonic() > deadline:
                    _reject('Git validation timed out')
                if not poll.select(.2):
                    continue
                chunk = os.read(proc.stdout.fileno(), 65536)
                if not chunk:
                    break
                output.extend(chunk)
                if len(output) > limit:
                    _reject('Git metadata or file exceeds limit')
        if proc.wait(timeout=max(.1, deadline - time.monotonic())):
            _reject('Git validation failed')
        return bytes(output)
    finally:
        if proc.poll() is None:
            proc.kill()
        proc.wait()
        proc.stdout.close()


def _path(raw, allow_hidden=False):
    try:
        name = raw.decode('utf-8', errors='strict')
    except UnicodeError:
        _reject('Non-UTF8 path')
    if not name or len(raw) > 240 or any(ord(c) < 32 or ord(c) == 127 for c in name) or '\\' in name:
        _reject('Unsafe path')
    parts = name.split('/')
    if any(p in ('', '.', '..') or (p.startswith('.') and not allow_hidden) or ':' in p for p in parts):
        _reject('Hidden, absolute or traversal path')
    if PurePosixPath(name).is_absolute():
        _reject('Absolute path')
    return name


def _identity(trusted, manifest):
    required = set(IDENTITY) | {'schema'}
    if trusted.get('typ') == 'projekt':
        required.add('projekt_slug')
    if set(manifest) != required or type(manifest.get('schema')) is not int or manifest['schema'] != 1:
        _reject('Manifest schema mismatch')
    for key in required - {'schema'}:
        if key not in trusted or type(manifest[key]) is not type(trusted[key]) or manifest[key] != trusted[key]:
            _reject('Artifact identity differs from database: ' + key)
    try:
        if str(uuid.UUID(trusted['task_id'])) != trusted['task_id']:
            _reject('Noncanonical task id')
    except (ValueError, TypeError, AttributeError):
        _reject('Invalid task id')
    for field, size in [('bas_sha', 40), ('commit_sha', 40), ('paket_sha256', 64)]:
        if not isinstance(trusted[field], str) or not re.fullmatch('[0-9a-f]{' + str(size) + '}', trusted[field]):
            _reject('Invalid digest')
    if type(trusted['run_id']) is not int or trusted['run_id'] <= 0 or type(trusted['run_attempt']) is not int or not 1 <= trusted['run_attempt'] <= 100:
        _reject('Invalid run identity')
    if trusted['typ'] not in ('projekt', 'zeus'):
        _reject('Unknown publication type')
    if trusted['typ'] == 'projekt' and not re.fullmatch('[a-z0-9-]{3,30}', trusted['projekt_slug']):
        _reject('Invalid trusted slug')


def _test_result(value, commit, trusted):
    data = _json(value, 32_000)
    allowed = {'schema', 'ok', 'commit', 'kommando', 'antal', 'misslyckade', 'hoppade',
               'forvantade_fel', 'sekunder', 'fel', 'fel_tester', 'hoppade_tester', 'utdrag', 'katalog'}
    if not {'schema', 'ok', 'commit', 'kommando', 'antal', 'misslyckade'} <= data.keys() or data.keys() - allowed:
        _reject('Invalid test fields')
    if type(data['schema']) is not int or data['schema'] != 1 or data['ok'] is not True or data['commit'] != commit:
        _reject('Test not green for expected commit')
    if trusted['typ'] == 'projekt':
        directory = 'zeus_tests/' + trusted['projekt_slug']
        if data.get('katalog') != directory or data['kommando'] != 'python -m unittest discover -v -s ' + directory:
            _reject('Test directory or command differs from database project')
    elif 'katalog' in data or data['kommando'] != 'python -m unittest discover -v -s tests':
        _reject('Invalid Zeus test directory or command')
    for key in ('antal', 'misslyckade', 'hoppade', 'forvantade_fel'):
        n = data.get(key, 0)
        if type(n) is not int or not 0 <= n <= 100_000:
            _reject('Invalid test counts')
    if data['misslyckade'] or data['antal'] <= data.get('hoppade', 0) + data.get('forvantade_fel', 0) or 'fel' in data or data.get('fel_tester'):
        _reject('Inconsistent green result')
    if not isinstance(data['kommando'], str) or len(data['kommando']) > 500:
        _reject('Invalid test command')
    for key, limit in [('fel_tester', 20), ('hoppade_tester', 20), ('utdrag', 40)]:
        items = data.get(key, [])
        if not isinstance(items, list) or len(items) > limit or any(not isinstance(v, str) or len(v) > 300 for v in items):
            _reject('Invalid test detail')
    if 'sekunder' in data and (type(data['sekunder']) not in (int, float) or not 0 <= data['sekunder'] <= 86400):
        _reject('Invalid test duration')


def _product_path(path, slug):
    if path.startswith(slug + '/'):
        return Path(path).suffix.lower() in EXTENSIONS
    prefix = 'zeus_tests/' + slug + '/'
    if not path.startswith(prefix):
        return False
    name = path[len(prefix):]
    # Same filename grammar as leverans.PROJEKT_TESTFIL, without importing
    # worker-side code into the trusted credential-free publisher.
    return re.fullmatch(r'test_[a-z0-9_]{1,60}\.py', name) is not None


def validate_publication(repo, bundle, manifest, test_result, trusted):
    """Return a validation receipt, never permission to push.

    trusted must come from the DB plus trusted project lookup. For Zeus code,
    allowed_paths is an explicit list of reviewed paths from trusted policy.
    The caller must still run the DB's final mandate/budget/cancellation gate.
    """
    manifest = _json(manifest, 4096)
    _identity(trusted, manifest)
    _test_result(test_result, trusted['commit_sha'], trusted)
    bundle = Path(bundle)
    if bundle.is_symlink() or not bundle.is_file() or bundle.stat().st_size > MAX_BUNDLE:
        _reject('Invalid bundle file or size')
    # Snapshot bytes before hashing/fetching: no later artifact swap can alter them.
    with tempfile.TemporaryDirectory(prefix='zeus-publish-validate-') as tmp:
        tmp = Path(tmp)
        snapshot = tmp / 'build.bundle'
        digest = hashlib.sha256()
        count = 0
        with bundle.open('rb') as source, snapshot.open('wb') as dest:
            while chunk := source.read(65536):
                count += len(chunk)
                if count > MAX_BUNDLE:
                    _reject('Bundle grew beyond limit')
                digest.update(chunk)
                dest.write(chunk)
        if digest.hexdigest() != trusted['paket_sha256']:
            _reject('Bundle checksum mismatch')
        db = tmp / 'objects'
        db.mkdir()
        _git(db, 'init', '--bare', '-q')
        _git(db, 'fetch', '--no-tags', str(Path(repo).resolve()), trusted['bas_sha'])
        _git(db, 'bundle', 'verify', str(snapshot))
        heads = _git(db, 'bundle', 'list-heads', str(snapshot)).splitlines()
        if len(heads) != 1 or heads[0].split()[0].decode() != trusted['commit_sha']:
            _reject('Bundle must advertise exactly the expected commit')
        _git(db, 'fetch', '--no-tags', str(snapshot), trusted['commit_sha'])
        _git(db, 'merge-base', '--is-ancestor', trusted['bas_sha'], trusted['commit_sha'])
        # Diff stays repository-wide: another project's changes must be rejected.
        # Tree/content limits, however, belong to the publication, not its neighbours.
        metadata_limit = (MAX_FILES + 1) * 350
        changed = [_path(p) for p in _git(db, 'diff', '--no-renames', '--name-only', '-z', trusted['bas_sha'], trusted['commit_sha'], limit=metadata_limit).split(b'\0') if p]
        if not changed:
            _reject('Empty publication')
        probe_pair = None
        allowed_paths = trusted.get('allowed_paths')
        if (trusted['typ'] == 'zeus' and isinstance(allowed_paths, (list, tuple))
                and any(isinstance(path, str) and path.startswith('tests/')
                        for path in allowed_paths)):
            probe_pair = _zeus_probe_pair(trusted.get('allowed_paths'))
            if probe_pair is None or set(changed) != probe_pair or len(changed) != 2:
                _reject('Zeus probe must change exactly its frozen script and test pair')
        existing_allowed = set(_path(p) for p in _git(
            db, 'ls-tree', '-r', '--name-only', '-z', trusted['bas_sha'], '--',
            *probe_pair, limit=metadata_limit).split(b'\0') if p) if probe_pair else set()
        if existing_allowed:
            _reject('Zeus probe files are create-only')
        for path in changed:
            if trusted['typ'] == 'projekt':
                if not _product_path(path, trusted['projekt_slug']):
                    _reject('Change outside allowed product files')
            elif (path not in trusted.get('allowed_paths', ()) or path in PROTECTED
                  or path.startswith(('cloud/', 'supabase/'))):
                _reject('Zeus change outside explicitly reviewed policy')
        scope = [trusted['projekt_slug'] + '/', 'zeus_tests/' + trusted['projekt_slug'] + '/'] if trusted['typ'] == 'projekt' else changed
        entries = _git(db, 'ls-tree', '-r', '-l', '-z', trusted['commit_sha'], '--', *scope, limit=metadata_limit).split(b'\0')
        tree = {}
        total = 0
        for entry in filter(None, entries):
            meta, raw_path = entry.split(b'\t', 1)
            mode, kind, oid, size = meta.split()
            path = _path(raw_path, allow_hidden=True)
            if mode != b'100644' or kind != b'blob':
                _reject('Links, executable files and submodules are forbidden')
            size = int(size)
            total += size
            if len(tree) >= MAX_FILES or size > MAX_FILE or total > MAX_TREE:
                _reject('Tree size limit exceeded')
            tree[path] = (oid.decode(), size)
        scan = list(tree) if trusted['typ'] == 'projekt' else [p for p in changed if p in tree]
        for path in scan:
            if trusted['typ'] == 'projekt' and not _product_path(path, trusted['projekt_slug']):
                _reject('Unsupported product file')
            if contains_credential(_git(db, 'cat-file', 'blob', tree[path][0], limit=MAX_FILE)):
                _reject('Credential pattern detected')
        if trusted['typ'] == 'projekt' and trusted['projekt_slug'] + '/index.html' not in tree:
            _reject('Product index.html missing')
    ref = ('zeus/p-' + trusted['projekt_slug'] if trusted['typ'] == 'projekt' else 'zeus/b-' + trusted['task_id'][:8]) + '-' + str(trusted['run_id'])
    return {'schema': 1, **{k: trusted[k] for k in IDENTITY}, 'mal_ref': ref,
            'changed_paths': changed, 'tree_bytes': total, 'validated': True}


