"""Step 1 of the separated cloud build (docs/cloud/MOLNBYGGE.md): run a
build's generated tests in a container with no secrets, no network and no
write access to the tree.

The caller is trusted code. It applies a git bundle on top of a known base,
exports the commit as a plain tree (no .git, so no host paths or credentials)
and runs `python -m unittest` inside the container. The JSON it writes is data
from untrusted code: the publish step validates it again (validate_result) and
treats green tests as a quality signal only, never as a security gate.
"""
import json
import os
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
import leverans  # noqa: E402  (parsers only; nothing here runs generated code on the host)

# Pinned by digest: a moved tag must not change what runs the generated code.
IMAGE = 'python:3.12-slim@sha256:a6e34c598f2467ed0e9a8d349809fcd8b5c603269512df273a0bb1784edc11b1'
TEST_COMMAND = ('python', '-m', 'unittest', 'discover', '-v', '-s', 'tests')
TIMEOUT_S = leverans.TEST_TIMEOUT_S
GIT_TIMEOUT_S = 120
MAX_RESULT_BYTES = 32_000
MAX_TREE_FILES = 5000
MAX_TREE_BYTES = 50_000_000
SCHEMA = 1
RESULT_KEYS = {
    'schema': int, 'ok': bool, 'commit': str, 'kommando': str, 'antal': int, 'misslyckade': int,
    'hoppade': int, 'forvantade_fel': int, 'sekunder': (int, float), 'fel': str,
    'fel_tester': list, 'hoppade_tester': list, 'utdrag': list,
}
REQUIRED_KEYS = {'schema', 'ok', 'commit', 'kommando', 'antal', 'misslyckade'}


class SandladaFel(Exception):
    """A bundle or tree that must not reach the container."""


def _git(repo, *args, run=subprocess.run):
    return run(['git', '-C', str(repo), *args], capture_output=True, text=True, encoding='utf-8',
               check=True, timeout=GIT_TIMEOUT_S,
               env={'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'GIT_TERMINAL_PROMPT': '0',
                    'HOME': tempfile.gettempdir()}).stdout.strip()


def _sha(value):
    if not isinstance(value, str) or len(value) != 40 or any(c not in '0123456789abcdef' for c in value):
        raise SandladaFel('base och commit måste vara fullständiga sha1-värden')
    return value


def export_tree(repo, bundle, base, commit, dest):
    """Fetch the bundle into repo, check that commit descends from base and
    export commit as a plain tree in dest. Returns the number of files."""
    base, commit = _sha(base), _sha(commit)
    _git(repo, 'cat-file', '-e', base + '^{commit}')
    _git(repo, 'bundle', 'verify', str(bundle))
    ref = 'refs/sandlada/' + commit
    _git(repo, 'fetch', '--no-tags', str(bundle), f'{commit}:{ref}')
    try:
        _git(repo, 'merge-base', '--is-ancestor', base, commit)
    except subprocess.CalledProcessError:
        raise SandladaFel('commit bygger inte på base') from None
    dest = Path(dest)
    dest.mkdir(parents=True, exist_ok=True)
    archive = Path(tempfile.mkstemp(suffix='.tar')[1])
    try:
        _git(repo, 'archive', '--format=tar', '-o', str(archive), commit)
        files, total = 0, 0
        with tarfile.open(archive) as tar:
            members = tar.getmembers()
            for m in members:
                if m.isfile():
                    files += 1
                    total += m.size
                elif not (m.isdir() or m.issym()):
                    raise SandladaFel('trädet innehåller en otillåten filtyp')
            if files > MAX_TREE_FILES or total > MAX_TREE_BYTES:
                raise SandladaFel('trädet är för stort')
            # 'data' refuses absolute paths, '..' and links that leave dest.
            try:
                tar.extractall(dest, filter='data')
            except tarfile.FilterError as e:
                raise SandladaFel('trädet har en sökväg eller länk utanför sig självt') from e
        return files
    finally:
        archive.unlink(missing_ok=True)
        try:
            _git(repo, 'update-ref', '-d', ref)
        except subprocess.CalledProcessError:
            pass


def docker_command(tree, name, image=IMAGE, command=TEST_COMMAND):
    """The container gets the tree read-only, nothing else: no network, no
    capabilities, no secrets in its environment, an unprivileged user and a
    small writable /tmp."""
    return ['docker', 'run', '--rm', '--name', name,
            '--network', 'none', '--read-only',
            '--tmpfs', '/tmp:rw,nosuid,nodev,size=256m',
            '--user', '65534:65534', '--cap-drop', 'ALL',
            '--security-opt', 'no-new-privileges',
            '--pids-limit', '256', '--memory', '2g', '--cpus', '2',
            '--env', 'PYTHONDONTWRITEBYTECODE=1', '--env', 'HOME=/tmp',
            '--mount', f'type=bind,src={Path(tree).resolve()},dst=/w,readonly',
            '--workdir', '/w', image, *command]


def run_tests(tree, commit, image=IMAGE, timeout=TIMEOUT_S, run=subprocess.run):
    """The result dict for the tests in tree, parsed like Leverans.run_tests."""
    name = 'zeus-sandlada-' + uuid.uuid4().hex[:12]
    shown = ' '.join(TEST_COMMAND)
    start = time.monotonic()
    try:
        res = run(docker_command(tree, name, image), capture_output=True, text=True,
                  encoding='utf-8', errors='replace', timeout=timeout)
    except subprocess.TimeoutExpired:
        run(['docker', 'kill', name], capture_output=True, timeout=30)
        return {'schema': SCHEMA, 'ok': False, 'commit': commit, 'kommando': shown, 'antal': 0,
                'misslyckade': 0, 'fel': f'tidsgränsen {int(timeout)} s'}
    output = (res.stdout or '') + '\n' + (res.stderr or '')
    ran, failed = leverans.parse_unittest(output)
    hoppade, forvantade, ovantade = leverans.parse_hoppade(output)
    failed += ovantade
    ok = res.returncode == 0 and ran - hoppade > 0 and ovantade == 0
    result = {'schema': SCHEMA, 'ok': ok, 'commit': commit, 'kommando': shown, 'antal': ran,
              'misslyckade': failed, 'hoppade': hoppade, 'forvantade_fel': forvantade,
              'sekunder': round(time.monotonic() - start, 1)}
    if hoppade:
        result['hoppade_tester'] = leverans.parse_skipped(output)
    if not ok:
        if ran and ran - hoppade <= 0:
            result['fel'] = 'alla tester hoppades över; inget test kördes'
        result['fel_tester'] = leverans.parse_failures(output)
        result['utdrag'] = leverans.tail(output)
    return result


def validate_result(data):
    """For the publish step: the result is untrusted data. Fixed keys and
    types, bounded lists and strings, and a size limit; anything else is
    refused rather than repaired."""
    if isinstance(data, (bytes, str)):
        raw = data.encode('utf-8') if isinstance(data, str) else data
        if len(raw) > MAX_RESULT_BYTES:
            raise SandladaFel('resultatet är för stort')
        data = json.loads(raw)
    if not isinstance(data, dict) or not REQUIRED_KEYS <= set(data) or not set(data) <= set(RESULT_KEYS):
        raise SandladaFel('resultatet har fel nycklar')
    for key, value in data.items():
        if not isinstance(value, RESULT_KEYS[key]) or (RESULT_KEYS[key] is int and isinstance(value, bool)):
            raise SandladaFel(f'resultatet har fel typ: {key}')
    if data['schema'] != SCHEMA:
        raise SandladaFel('okänd schemaversion')
    _sha(data['commit'])
    for key, limit in (('fel_tester', 20), ('hoppade_tester', 20), ('utdrag', 40)):
        items = data.get(key, [])
        if len(items) > limit or not all(isinstance(x, str) and len(x) <= 300 for x in items):
            raise SandladaFel(f'resultatet har en för lång lista: {key}')
    if any(isinstance(v, str) and len(v) > 500 for k, v in data.items() if k not in ('commit',)):
        raise SandladaFel('resultatet har en för lång text')
    if any(isinstance(data.get(k), int) and data[k] < 0 for k in ('antal', 'misslyckade', 'hoppade', 'forvantade_fel')):
        raise SandladaFel('resultatet har negativa tal')
    return data


def main(argv=None):
    import argparse
    p = argparse.ArgumentParser(description='Kör ett byggs tester i en isolerad container.')
    p.add_argument('--repo', required=True)
    p.add_argument('--bundle', required=True)
    p.add_argument('--base', required=True)
    p.add_argument('--commit', required=True)
    p.add_argument('--out', required=True)
    p.add_argument('--image', default=IMAGE)
    a = p.parse_args(argv)
    with tempfile.TemporaryDirectory(prefix='zeus-sandlada-') as tmp:
        tree = Path(tmp) / 'w'
        try:
            export_tree(a.repo, a.bundle, a.base, a.commit, tree)
            result = run_tests(tree, a.commit, a.image)
        except SandladaFel as e:
            result = {'schema': SCHEMA, 'ok': False, 'commit': a.commit if len(a.commit) == 40 else '0' * 40,
                      'kommando': ' '.join(TEST_COMMAND), 'antal': 0, 'misslyckade': 0, 'fel': str(e)[:300]}
    validate_result(result)
    Path(a.out).write_text(json.dumps(result, ensure_ascii=False), encoding='utf-8')
    print(json.dumps({k: result.get(k) for k in ('ok', 'antal', 'misslyckade', 'fel')}, ensure_ascii=False))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
