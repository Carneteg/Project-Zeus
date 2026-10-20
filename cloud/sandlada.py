"""Step 1 of the separated cloud build (docs/cloud/MOLNBYGGE.md): run a
build's generated tests in a container with no secrets, no network and no
write access to the tree.

The caller is trusted code. It applies a git bundle on top of a known base,
exports the commit as a plain tree (no .git, so no host paths or credentials)
and runs `python -m unittest` inside the container. The JSON it writes is data
from untrusted code: the publish step validates it again (validate_result) and
treats green tests as a quality signal only, never as a security gate.

Everything the untrusted side controls is bounded before it costs anything:
the bundle's size before git reads it, the tree's entries and sizes before
anything is extracted (streamed, with running totals), and the container's
output while it is read (streamed with a hard byte limit; a flood kills and
removes the container).
"""
import json
import math
import os
from pathlib import Path
import selectors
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


def test_command(katalog=None):
    """Zeus's tests/ (None) or one project's derived zeus_tests/<slug>
    (#104/#105). The same command runs the tests and the mutants, and is
    what the receipt shows; a free string is refused (leverans.test_command)."""
    if katalog is None:
        return TEST_COMMAND
    try:
        return ('python', *leverans.test_command(katalog))
    except ValueError:
        raise SandladaFel('testkatalogen är ogiltig') from None

TIMEOUT_S = leverans.TEST_TIMEOUT_S
GIT_TIMEOUT_S = 120
MAX_BUNDLE_BYTES = 50_000_000
MAX_TREE_FILES = 5000
MAX_TREE_BYTES = 50_000_000
# A tar stream is the files plus 512-byte headers and padding per entry.
MAX_ARCHIVE_BYTES = MAX_TREE_BYTES + MAX_TREE_FILES * 2048 + 1_000_000
MAX_OUTPUT_BYTES = 2_000_000
TAIL_BYTES = 256_000
MAX_RESULT_BYTES = 32_000
MAX_TESTS = 100_000
MAX_SECONDS = 86_400
SCHEMA = 1
RESULT_KEYS = {
    'schema': int, 'ok': bool, 'commit': str, 'kommando': str, 'antal': int, 'misslyckade': int,
    'hoppade': int, 'forvantade_fel': int, 'sekunder': (int, float), 'fel': str,
    'fel_tester': list, 'hoppade_tester': list, 'utdrag': list, 'katalog': str,
}
REQUIRED_KEYS = {'schema', 'ok', 'commit', 'kommando', 'antal', 'misslyckade'}
COUNT_KEYS = ('antal', 'misslyckade', 'hoppade', 'forvantade_fel')


class SandladaFel(Exception):
    """A bundle, tree or result that must not go further."""


# Ingen automatisk gc eller underhåll i bakgrunden: en fristående git-process som skriver i
# repot efter att anropet är klart kan inte städas undan eller begränsas.
GIT_NO_AUTO = {'GIT_CONFIG_COUNT': '2', 'GIT_CONFIG_KEY_0': 'gc.auto', 'GIT_CONFIG_VALUE_0': '0',
               'GIT_CONFIG_KEY_1': 'maintenance.auto', 'GIT_CONFIG_VALUE_1': 'false'}


def _env():
    return {'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'GIT_TERMINAL_PROMPT': '0',
            'HOME': tempfile.gettempdir(), **GIT_NO_AUTO}


def _git(repo, *args, run=subprocess.run):
    return run(['git', '-C', str(repo), *args], capture_output=True, text=True, encoding='utf-8',
               check=True, timeout=GIT_TIMEOUT_S, env=_env()).stdout.strip()


def _sha(value):
    if not isinstance(value, str) or len(value) != 40 or any(c not in '0123456789abcdef' for c in value):
        raise SandladaFel('base och commit måste vara fullständiga sha1-värden')
    return value


def _check_listing(repo, commit):
    """Count entries and sum blob sizes from `git ls-tree -r -l -z`, streamed,
    stopping as soon as a limit is passed. Only regular files, executables and
    symlinks are allowed; a submodule or anything else is refused."""
    proc = subprocess.Popen(['git', '-C', str(repo), 'ls-tree', '-r', '-l', '-z', commit],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=_env())
    files = total = 0
    buf = b''
    try:
        while True:
            chunk = proc.stdout.read(65536)
            if not chunk:
                break
            buf += chunk
            *entries, buf = buf.split(b'\0')
            for entry in entries:
                meta = entry.split(b'\t', 1)[0].split()
                if len(meta) != 4 or meta[0] not in (b'100644', b'100755', b'120000') or meta[1] != b'blob':
                    raise SandladaFel('trädet innehåller en otillåten filtyp')
                files += 1
                total += int(meta[3])
                if files > MAX_TREE_FILES or total > MAX_TREE_BYTES:
                    raise SandladaFel('trädet är för stort')
        if proc.wait(timeout=GIT_TIMEOUT_S) != 0 or buf:
            raise SandladaFel('trädets innehåll gick inte att läsa')
        return files
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        proc.stdout.close()


class _Limited:
    """A read-only stream that refuses to deliver more than limit bytes."""

    def __init__(self, raw, limit):
        self.raw, self.left = raw, limit

    def read(self, n=-1):
        data = self.raw.read(n if n is not None and n >= 0 else 65536)
        self.left -= len(data)
        if self.left < 0:
            raise SandladaFel('arkivet är för stort')
        return data


def _extract(repo, commit, dest):
    """Stream `git archive` into dest member by member. Running totals stop a
    tree that is larger than its listing claimed; tar's 'data' filter refuses
    absolute paths, '..' and links that leave dest."""
    proc = subprocess.Popen(['git', '-C', str(repo), 'archive', '--format=tar', commit],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=_env())
    files = total = 0
    try:
        with tarfile.open(fileobj=_Limited(proc.stdout, MAX_ARCHIVE_BYTES), mode='r|') as tar:
            for m in tar:
                if m.isfile():
                    files += 1
                    total += m.size
                elif not (m.isdir() or m.issym()):
                    raise SandladaFel('trädet innehåller en otillåten filtyp')
                if files > MAX_TREE_FILES or total > MAX_TREE_BYTES:
                    raise SandladaFel('trädet är för stort')
                try:
                    tar.extract(m, dest, filter='data')
                except tarfile.FilterError as e:
                    raise SandladaFel('trädet har en sökväg eller länk utanför sig självt') from e
        if proc.wait(timeout=GIT_TIMEOUT_S) != 0:
            raise SandladaFel('arkivet gick inte att skapa')
        return files
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        proc.stdout.close()


MAX_DIFF_BYTES = 2_000_000


def _bounded_diff(repo, base, commit):
    """`git diff -U0 base commit`, streamed; None when it is larger than
    MAX_DIFF_BYTES (the caller then skips the mutation test)."""
    proc = subprocess.Popen(['git', '-C', str(repo), 'diff', '--no-color', '--no-ext-diff', '-U0', base, commit],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=_env())
    data = bytearray()
    try:
        while True:
            chunk = proc.stdout.read(65536)
            if not chunk:
                break
            data += chunk
            if len(data) > MAX_DIFF_BYTES:
                return None
        if proc.wait(timeout=GIT_TIMEOUT_S) != 0:
            return None
        return data.decode('utf-8', errors='replace')
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        proc.stdout.close()


def export_tree(repo, bundle, base, commit, dest, diff_out=None):
    """Fetch the bundle into repo, check that commit descends from base and
    export commit as a plain tree in dest. Returns the number of files.
    With a list as diff_out, the bounded `git diff -U0` (or None) is appended
    for the mutation test. The temporary ref is removed whatever happens
    after the fetch."""
    base, commit = _sha(base), _sha(commit)
    bundle = Path(bundle)
    try:
        size = bundle.stat().st_size
    except OSError:
        raise SandladaFel('paketet saknas') from None
    if not bundle.is_file() or size > MAX_BUNDLE_BYTES:
        raise SandladaFel('paketet är för stort')
    _git(repo, 'cat-file', '-e', base + '^{commit}')
    _git(repo, 'bundle', 'verify', str(bundle))
    ref = 'refs/sandlada/' + commit
    try:
        _git(repo, 'fetch', '--no-tags', str(bundle), f'{commit}:{ref}')
        try:
            _git(repo, 'merge-base', '--is-ancestor', base, commit)
        except subprocess.CalledProcessError:
            raise SandladaFel('commit bygger inte på base') from None
        _check_listing(repo, commit)
        dest = Path(dest)
        dest.mkdir(parents=True, exist_ok=True)
        files = _extract(repo, commit, dest)
        if diff_out is not None:
            diff_out.append(_bounded_diff(repo, base, commit))
        return files
    finally:
        try:
            _git(repo, 'update-ref', '-d', ref)
        except subprocess.CalledProcessError:
            pass


def docker_command(tree, name, image=IMAGE, command=TEST_COMMAND, extra_ro=(), shm=None):
    """The container gets the tree read-only, nothing else: no network, no
    capabilities, no secrets in its environment, an unprivileged user and a
    small writable /tmp. extra_ro adds trusted read-only mounts (src, dst);
    shm sizes /dev/shm for Chromium."""
    mounts = []
    for src, dst in extra_ro:
        mounts += ['--mount', f'type=bind,src={Path(src).resolve()},dst={dst},readonly']
    return ['docker', 'run', '--rm', '--name', name,
            '--network', 'none', '--read-only',
            '--tmpfs', '/tmp:rw,nosuid,nodev,size=256m',
            '--user', '65534:65534', '--cap-drop', 'ALL',
            '--security-opt', 'no-new-privileges',
            '--pids-limit', '256', '--memory', '2g', '--cpus', '2',
            '--env', 'PYTHONDONTWRITEBYTECODE=1', '--env', 'HOME=/tmp',
            *(['--shm-size', shm] if shm else []),
            '--mount', f'type=bind,src={Path(tree).resolve()},dst=/w,readonly', *mounts,
            '--workdir', '/w', image, *command]


def remove_container(name, run=subprocess.run):
    """Kill and remove; both are no-ops when the container is already gone."""
    for cmd in (['docker', 'kill', name], ['docker', 'rm', '-f', name]):
        try:
            run(cmd, capture_output=True, timeout=30)
        except (OSError, subprocess.SubprocessError):
            pass


def stream_output(cmd, timeout, limit=MAX_OUTPUT_BYTES, tail_bytes=TAIL_BYTES, on_stop=None):
    """Run cmd and read stdout+stderr in chunks. Only the last tail_bytes are
    kept. Returns (returncode or None, tail bytes, 'utdata'|'tid'|None).
    On a flood or a timeout on_stop() is called (it removes the container)
    after the client process is killed and its pipe closed; nothing unbounded
    is ever held in memory."""
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    fd = proc.stdout.fileno()
    sel = selectors.DefaultSelector()
    sel.register(fd, selectors.EVENT_READ)
    tail, total, stopped = bytearray(), 0, None
    deadline = time.monotonic() + timeout
    try:
        while True:
            left = deadline - time.monotonic()
            if left <= 0:
                stopped = 'tid'
                break
            if not sel.select(timeout=min(left, 1.0)):
                continue
            chunk = os.read(fd, 65536)
            if not chunk:
                break
            total += len(chunk)
            if total > limit:
                stopped = 'utdata'
                break
            tail += chunk
            if len(tail) > tail_bytes:
                del tail[:-tail_bytes]
        if stopped:
            # Kill the client and stop reading first: with a full pipe a
            # `docker kill` would otherwise wait on the blocked stream.
            proc.kill()
            sel.unregister(fd)
            proc.stdout.close()
            if on_stop:
                on_stop()
        try:
            code = proc.wait(timeout=30)
        except subprocess.TimeoutExpired:
            proc.kill()
            code = proc.wait()
        return (None if stopped else code), bytes(tail), stopped
    finally:
        sel.close()
        if not proc.stdout.closed:
            proc.stdout.close()


def run_tests(tree, commit, image=IMAGE, timeout=TIMEOUT_S, stream=stream_output, remove=remove_container,
              katalog=None):
    """The result dict for the tests in tree, parsed like Leverans.run_tests.
    With katalog (a project's zeus_tests/<slug>) only that folder is
    discovered, and the receipt names it."""
    command = test_command(katalog)
    name = 'zeus-sandlada-' + uuid.uuid4().hex[:12]
    shown = ' '.join(command)
    start = time.monotonic()
    try:
        code, tail, stopped = stream(docker_command(tree, name, image, command=command), timeout,
                                     on_stop=lambda: remove(name))
    finally:
        remove(name)  # --rm normally did it already; never leave one behind
    base = {'schema': SCHEMA, 'ok': False, 'commit': commit, 'kommando': shown, 'antal': 0,
            'misslyckade': 0, 'sekunder': round(time.monotonic() - start, 1)}
    if katalog is not None:
        base['katalog'] = katalog
    if stopped == 'tid':
        return {**base, 'fel': f'tidsgränsen {int(timeout)} s'}
    if stopped == 'utdata':
        return {**base, 'fel': f'testerna skrev mer än {MAX_OUTPUT_BYTES // 1_000_000} MB utdata; containern stoppades'}
    output = tail.decode('utf-8', errors='replace')
    ran, failed = leverans.parse_unittest(output)
    hoppade, forvantade, ovantade = leverans.parse_hoppade(output)
    failed += ovantade
    ran, failed = min(ran, MAX_TESTS), min(failed, MAX_TESTS)
    hoppade, forvantade = min(hoppade, ran), min(forvantade, ran)
    failed = min(failed, ran)
    # Green needs at least one test that really ran: not skipped, not an expected failure.
    ok = code == 0 and ran - hoppade - forvantade > 0 and ovantade == 0 and failed == 0
    result = {**base, 'ok': ok, 'antal': ran, 'misslyckade': failed, 'hoppade': hoppade,
              'forvantade_fel': forvantade}
    if hoppade:
        result['hoppade_tester'] = leverans.parse_skipped(output)
    if not ok:
        if ran and ran - hoppade - forvantade <= 0:
            result['fel'] = 'alla tester hoppades över eller väntades misslyckas; inget test kördes på riktigt'
        elif not ran:
            result['fel'] = f'inget test kördes i {katalog}' if katalog else 'inget test kördes'
        elif not failed:
            result['fel'] = f'testkörningen avslutades med kod {code}'
        result['fel_tester'] = leverans.parse_failures(output)
        result['utdrag'] = leverans.tail(output)
    return result


def _no_constant(name):
    raise SandladaFel('resultatet har ogiltiga tal')


def validate_result(data):
    """For the publish step: the result is untrusted data. A size limit for
    every form, fixed keys and types, bounded and finite numbers, bounded
    lists and strings, and counts that agree with ok. Anything else is
    refused rather than repaired."""
    raw = data if isinstance(data, (bytes, str)) else json.dumps(data, ensure_ascii=False, allow_nan=True)
    raw = raw.encode('utf-8') if isinstance(raw, str) else raw
    if len(raw) > MAX_RESULT_BYTES:
        raise SandladaFel('resultatet är för stort')
    if isinstance(data, (bytes, str)):
        try:
            data = json.loads(raw, parse_constant=_no_constant)
        except ValueError:
            raise SandladaFel('resultatet är inte giltig JSON') from None
    if not isinstance(data, dict) or not REQUIRED_KEYS <= set(data) or not set(data) <= set(RESULT_KEYS):
        raise SandladaFel('resultatet har fel nycklar')
    for key, value in data.items():
        if not isinstance(value, RESULT_KEYS[key]) or (key != 'ok' and isinstance(value, bool)):
            raise SandladaFel(f'resultatet har fel typ: {key}')
    if data['schema'] != SCHEMA:
        raise SandladaFel('okänd schemaversion')
    _sha(data['commit'])
    if 'katalog' in data:
        # Only a derived project folder, and the command must be exactly its own.
        if data['kommando'] != ' '.join(test_command(data['katalog'])):
            raise SandladaFel('resultatets kommando och testkatalog stämmer inte')
    for key in COUNT_KEYS:
        if key in data and not 0 <= data[key] <= MAX_TESTS:
            raise SandladaFel(f'resultatet har ett orimligt tal: {key}')
    if 'sekunder' in data and not (math.isfinite(data['sekunder']) and 0 <= data['sekunder'] <= MAX_SECONDS):
        raise SandladaFel('resultatet har en orimlig tid')
    for key, limit in (('fel_tester', 20), ('hoppade_tester', 20), ('utdrag', 40)):
        items = data.get(key, [])
        if len(items) > limit or not all(isinstance(x, str) and len(x) <= 300 for x in items):
            raise SandladaFel(f'resultatet har en för lång lista: {key}')
    if any(isinstance(v, str) and len(v) > 500 for v in data.values()):
        raise SandladaFel('resultatet har en för lång text')
    antal, misslyckade = data['antal'], data['misslyckade']
    hoppade, forvantade = data.get('hoppade', 0), data.get('forvantade_fel', 0)
    if misslyckade > antal or hoppade > antal or forvantade > antal:
        raise SandladaFel('resultatets antal stämmer inte')
    # The same rule as publish_validate and zeus_moln_bygge_testfel: antal > hoppade + forvantade_fel.
    if data['ok'] and (misslyckade or antal - hoppade - forvantade <= 0 or 'fel' in data or data.get('fel_tester')):
        raise SandladaFel('resultatet säger grönt men antalen säger något annat')
    if not data['ok'] and not (misslyckade or antal - hoppade - forvantade <= 0 or data.get('fel')):
        raise SandladaFel('resultatet säger rött utan orsak')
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
    commit = a.commit if isinstance(a.commit, str) and len(a.commit) == 40 else '0' * 40
    with tempfile.TemporaryDirectory(prefix='zeus-sandlada-') as tmp:
        tree = Path(tmp) / 'w'
        try:
            export_tree(a.repo, a.bundle, a.base, a.commit, tree)
            result = run_tests(tree, a.commit, a.image)
        except (SandladaFel, subprocess.CalledProcessError) as e:
            reason = str(e) if isinstance(e, SandladaFel) else 'paketet eller basen gick inte att läsa'
            result = {'schema': SCHEMA, 'ok': False, 'commit': commit,
                      'kommando': ' '.join(TEST_COMMAND), 'antal': 0, 'misslyckade': 0, 'fel': reason[:300]}
    validate_result(result)
    Path(a.out).write_text(json.dumps(result, ensure_ascii=False), encoding='utf-8')
    print(json.dumps({k: result.get(k) for k in ('ok', 'antal', 'misslyckade', 'fel')}, ensure_ascii=False))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
