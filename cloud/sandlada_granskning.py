"""Step 1b of the separated cloud build (docs/cloud/MOLNBYGGE.md): the
mutation test and the visual check, both in the isolated container from
cloud/sandlada.py. Generated code never runs on the host.

Mutation test: trusted host code (mutation.py, AST only) writes each mutant
into a host-side working copy; the build's tests then run in the container,
which mounts that copy read-only. The working copy is restored from the
untouched export after every mutant, and a copy that does not match the
export again stops the run.

Visual check: visuell.py runs inside the pinned Playwright image with the
same isolation (no network, read-only tree, unprivileged user). The trusted
code is mounted read-only at /zeus; the site at /w. The result comes back as
one JSON line on stdout and is validated as untrusted data; screenshots stay
inside the container (only their sha256 and size come back).
"""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import uuid

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sandlada  # noqa: E402

ROOT = sandlada.ROOT
import mutation  # noqa: E402  (AST only; never executes the build's code)

# Built from cloud/sandlada-visuell.Dockerfile (the pinned Playwright image plus the
# hash-locked Python package); the tag is derived from the Dockerfile and lock file.
DOCKERFILE = Path(__file__).resolve().parent / 'sandlada-visuell.Dockerfile'
KRAV = Path(__file__).resolve().parent / 'sandlada-visuell-krav.txt'
WHEEL_PLATFORMS = ('manylinux_2_28_x86_64', 'manylinux_2_24_x86_64', 'manylinux_2_17_x86_64', 'manylinux1_x86_64')
VISUAL_TIMEOUT_S = 300
VISUAL_MARK = 'ZEUS_VISUELL_RESULTAT '
VISUAL_CODE = ('sokvagar.py', 'rokprov.py', 'visuell.py')
SLUG = re.compile(r'^[a-z0-9](?:[a-z0-9-]{0,62}[a-z0-9])?$')
MAX_JSON_BYTES = 32_000


def visual_image_tag():
    h = hashlib.sha256(DOCKERFILE.read_bytes() + b'\0' + KRAV.read_bytes()).hexdigest()
    return 'zeus-sandlada-visuell:' + h[:16]


def build_visual_image(run=subprocess.run):
    """Trusted step, before any generated code: download the wheels with
    --require-hashes and build the image offline from them. Returns the tag."""
    tag = visual_image_tag()
    with tempfile.TemporaryDirectory(prefix='zeus-visuell-bild-') as ctx:
        ctx = Path(ctx)
        shutil.copy2(DOCKERFILE, ctx / 'Dockerfile')
        shutil.copy2(KRAV, ctx / KRAV.name)
        platforms = [a for p in WHEEL_PLATFORMS for a in ('--platform', p)]
        run([sys.executable, '-m', 'pip', 'download', '-q', '--require-hashes', '--no-deps', '--only-binary=:all:',
             *platforms, '--python-version', '3.12', '--implementation', 'cp',
             '-r', str(KRAV), '-d', str(ctx / 'hjul')], check=True, timeout=600)
        run(['docker', 'build', '-q', '-t', tag, str(ctx)], check=True, timeout=1200, capture_output=True)
    return tag


def _hashes(root):
    root = Path(root)
    out = {}
    for p in sorted(root.rglob('*')):
        rel = p.relative_to(root).as_posix()
        if p.is_symlink():
            out[rel] = 'link:' + str(p.readlink())
        elif p.is_file():
            out[rel] = hashlib.sha256(p.read_bytes()).hexdigest()
    return out


def run_mutations(tree, diff_u0, commit, antal=mutation.MAX_MUTANTER, testtid_s=None,
                  image=sandlada.IMAGE, run=None, katalog=None):
    """mutation.kor with the tests in the container. The export in tree is
    never written; mutants go into a separate working copy. With katalog
    (a project's zeus_tests/<slug>) the mutants run exactly the same test
    folder and command as the build's own test run."""
    if diff_u0 is None:
        return {'antal': 0, 'korda': 0, 'dodade': 0, 'overlevande': [], 'ej_korda': 0, 'mutanter': [],
                'platser': 0, 'sekunder': 0, 'ok': False, 'fel': 'diffen är för stor för mutationstestet'}
    run = run or sandlada.run_tests
    tree = Path(tree)
    try:
        andrade = mutation.andrade_rader(diff_u0)
    except Exception:
        andrade = {}
    if any((tree / f).is_symlink() for f in andrade):
        return {'antal': antal, 'korda': 0, 'dodade': 0, 'overlevande': [], 'ej_korda': antal, 'mutanter': [],
                'platser': 0, 'sekunder': 0, 'ok': False, 'fel': 'en ändrad fil är en symlänk; inget kördes'}
    with tempfile.TemporaryDirectory(prefix='zeus-mutant-') as tmp:
        work = Path(tmp) / 'w'
        shutil.copytree(tree, work, symlinks=True)
        base = _hashes(work)

        def ren():
            try:
                return _hashes(work) == base
            except OSError:
                return False

        def aterstall(fil):
            shutil.copy2(tree / fil, work / fil)

        def kor_tester(timeout):
            if katalog is not None:
                return run(work, commit, image=image, timeout=timeout, katalog=katalog)
            return run(work, commit, image=image, timeout=timeout)

        try:
            return mutation.kor(work, diff_u0, kor_tester, ren, aterstall, antal, testtid_s)
        except (RecursionError, MemoryError, SyntaxError, ValueError) as e:
            return {'antal': antal, 'korda': 0, 'dodade': 0, 'overlevande': [], 'ej_korda': antal, 'mutanter': [],
                    'platser': 0, 'sekunder': 0, 'ok': False,
                    'fel': f'koden gick inte att analysera ({type(e).__name__})'}


def visual_command(tree, mapp_rel, code_dir, name, image):
    if not SLUG.match(mapp_rel or ''):
        raise sandlada.SandladaFel('projektmappen är ogiltig')
    script = ("import json, sys; sys.path.insert(0, '/zeus'); import visuell; "
              f"r = visuell.granska('/w/{mapp_rel}', '/tmp/ut'); "
              f"print({VISUAL_MARK!r} + json.dumps(r, ensure_ascii=False))")
    return sandlada.docker_command(tree, name, image, ('python', '-c', script),
                                   extra_ro=((code_dir, '/zeus'),), shm='256m')


def run_visual(tree, mapp_rel, image=None, timeout=VISUAL_TIMEOUT_S,
               stream=sandlada.stream_output, remove=sandlada.remove_container):
    """visuell.granska in the container. Returns its result, validated."""
    image = image or visual_image_tag()
    name = 'zeus-sandlada-' + uuid.uuid4().hex[:12]
    with tempfile.TemporaryDirectory(prefix='zeus-visuell-kod-') as code:
        # Readable for the container's unprivileged user; nothing here is secret.
        os.chmod(code, 0o755)
        for f in VISUAL_CODE:
            shutil.copy2(ROOT / f, Path(code) / f)
            os.chmod(Path(code) / f, 0o644)
        try:
            cmd = visual_command(tree, mapp_rel, code, name, image)
        except sandlada.SandladaFel as e:
            return _visual_error(str(e))
        try:
            code_rc, tail, stopped = stream(cmd, timeout, on_stop=lambda: remove(name))
        finally:
            remove(name)
    if stopped == 'tid':
        return _visual_error(f'tidsgränsen {int(timeout)} s')
    if stopped == 'utdata':
        return _visual_error('granskningen skrev för mycket utdata; containern stoppades')
    lines = [ln for ln in tail.decode('utf-8', errors='replace').splitlines() if ln.startswith(VISUAL_MARK)]
    if code_rc != 0 or len(lines) != 1:
        return _visual_error(f'granskningen gav inget resultat (kod {code_rc})')
    try:
        return validate_visual(lines[0][len(VISUAL_MARK):])
    except sandlada.SandladaFel as e:
        return _visual_error(f'resultatet underkändes: {e}')


def _visual_error(reason):
    return {'ok': False, 'fel': [reason[:300]], 'varningar': [], 'vyer': [], 'sidor': 0,
            'tillstand': {}, 'skarmbilder': []}


def _bounded_json(data):
    raw = data if isinstance(data, (bytes, str)) else json.dumps(data, ensure_ascii=False, allow_nan=True)
    raw = raw.encode('utf-8') if isinstance(raw, str) else raw
    if len(raw) > MAX_JSON_BYTES:
        raise sandlada.SandladaFel('resultatet är för stort')
    if isinstance(data, (bytes, str)):
        try:
            data = json.loads(raw, parse_constant=sandlada._no_constant)
        except ValueError:
            raise sandlada.SandladaFel('resultatet är inte giltig JSON') from None
    if not isinstance(data, dict):
        raise sandlada.SandladaFel('resultatet är inte ett objekt')
    return data


def _texts(value, limit, length=500):
    return isinstance(value, list) and len(value) <= limit and all(isinstance(x, str) and len(x) <= length for x in value)


def _count(value, high):
    return isinstance(value, int) and not isinstance(value, bool) and 0 <= value <= high


def validate_visual(data):
    """The visual result is untrusted data (it was produced next to the
    site's JavaScript). Fixed keys and types, bounded lists, and ok exactly
    when there are no errors and there was a page to check."""
    data = _bounded_json(data)
    keys = {'ok', 'fel', 'varningar', 'vyer', 'sidor', 'tillstand', 'skarmbilder'}
    if set(data) != keys:
        raise sandlada.SandladaFel('resultatet har fel nycklar')
    if not isinstance(data['ok'], bool) or not _texts(data['fel'], 20) or not _texts(data['varningar'], 30):
        raise sandlada.SandladaFel('resultatet har fel typ')
    if not (isinstance(data['vyer'], list) and set(data['vyer']) <= {'desktop', 'mobil'} and len(data['vyer']) <= 2):
        raise sandlada.SandladaFel('okända vyer')
    if not _count(data['sidor'], 20):
        raise sandlada.SandladaFel('orimligt antal sidor')
    t = data['tillstand']
    if not (isinstance(t, dict) and set(t) <= {'utan_js_tecken', '404'}
            and ('utan_js_tecken' not in t or _count(t['utan_js_tecken'], 10_000_000))
            and t.get('404', 'finns') in ('finns', 'saknas')):
        raise sandlada.SandladaFel('ogiltigt tillstånd')
    bilder = data['skarmbilder']
    if not (isinstance(bilder, list) and len(bilder) <= 10):
        raise sandlada.SandladaFel('för många skärmbilder')
    for b in bilder:
        if not (isinstance(b, dict) and set(b) == {'sida', 'vy', 'fil', 'sha256', 'bytes'}
                and isinstance(b['sida'], str) and len(b['sida']) <= 300 and b['vy'] in ('desktop', 'mobil')
                and isinstance(b['fil'], str) and len(b['fil']) <= 300
                and isinstance(b['sha256'], str) and re.fullmatch(r'[0-9a-f]{64}', b['sha256'])
                and _count(b['bytes'], 50_000_000)):
            raise sandlada.SandladaFel('ogiltig skärmbild')
    if data['ok'] != (not data['fel'] and data['sidor'] > 0):
        raise sandlada.SandladaFel('ok stämmer inte med felen')
    return data


def validate_mutation(data):
    """The mutation result for the publish step: fixed keys, bounded counts
    and lists, and ok exactly when nothing survived and nothing failed."""
    data = _bounded_json(data)
    allowed = {'antal', 'korda', 'dodade', 'overlevande', 'ej_korda', 'mutanter', 'platser', 'sekunder',
               'ok', 'anmarkning', 'fel', 'ej_aterstalld'}
    required = {'antal', 'korda', 'dodade', 'overlevande', 'ej_korda', 'mutanter', 'ok'}
    if not required <= set(data) <= allowed:
        raise sandlada.SandladaFel('resultatet har fel nycklar')
    if not isinstance(data['ok'], bool):
        raise sandlada.SandladaFel('resultatet har fel typ')
    for k, high in (('antal', mutation.MAX_MUTANTER), ('korda', mutation.MAX_MUTANTER),
                    ('dodade', mutation.MAX_MUTANTER), ('ej_korda', mutation.MAX_MUTANTER), ('platser', 1_000_000)):
        if k in data and not _count(data[k], high):
            raise sandlada.SandladaFel(f'orimligt tal: {k}')
    sek = data.get('sekunder', 0)
    if isinstance(sek, bool) or not isinstance(sek, (int, float)) or not (0 <= sek <= 86_400):
        raise sandlada.SandladaFel('orimlig tid')
    for k in ('overlevande', 'mutanter'):
        rows = data[k]
        if not (isinstance(rows, list) and len(rows) <= mutation.MAX_MUTANTER):
            raise sandlada.SandladaFel(f'för lång lista: {k}')
        for r in rows:
            if not (isinstance(r, dict) and set(r) <= {'fil', 'rad', 'typ', 'beskrivning', 'utfall'}
                    and isinstance(r.get('fil'), str) and len(r['fil']) <= 300
                    and _count(r.get('rad'), 10_000_000) and r.get('typ') in mutation.TYPER
                    and isinstance(r.get('beskrivning'), str) and len(r['beskrivning']) <= 300
                    and r.get('utfall', 'dodad') in ('dodad', 'overlevde', 'tidsgrans')):
                raise sandlada.SandladaFel(f'ogiltig rad i {k}')
    for k in ('anmarkning', 'fel'):
        if k in data and not (isinstance(data[k], str) and len(data[k]) <= 500):
            raise sandlada.SandladaFel(f'ogiltig text: {k}')
    if data['dodade'] + len(data['overlevande']) != data['korda'] or len(data['mutanter']) != data['korda']:
        raise sandlada.SandladaFel('antalen stämmer inte')
    if data['ok'] != (not data['overlevande'] and not data.get('fel')):
        raise sandlada.SandladaFel('ok stämmer inte med utfallet')
    return data


def main(argv=None):
    import argparse
    p = argparse.ArgumentParser(description='Mutationstest och visuell granskning i den isolerade containern.')
    p.add_argument('--repo', required=True)
    p.add_argument('--bundle', required=True)
    p.add_argument('--base', required=True)
    p.add_argument('--commit', required=True)
    p.add_argument('--mutanter', type=int, default=0)
    p.add_argument('--testtid', type=float, default=None)
    p.add_argument('--projektmapp', default=None)
    p.add_argument('--bild', default=None, help='visuella granskningens bild (standard: byggd från Dockerfile)')
    p.add_argument('--out', required=True)
    a = p.parse_args(argv)
    result = {}
    with tempfile.TemporaryDirectory(prefix='zeus-sandlada-') as tmp:
        tree = Path(tmp) / 'w'
        diff = []
        try:
            sandlada.export_tree(a.repo, a.bundle, a.base, a.commit, tree, diff_out=diff)
        except (sandlada.SandladaFel, sandlada.subprocess.CalledProcessError) as e:
            reason = str(e) if isinstance(e, sandlada.SandladaFel) else 'paketet eller basen gick inte att läsa'
            result['fel'] = reason[:300]
        else:
            if a.mutanter > 0:
                result['mutation'] = validate_mutation(
                    run_mutations(tree, diff[0], a.commit, a.mutanter, a.testtid))
            if a.projektmapp:
                result['visuell'] = run_visual(tree, a.projektmapp, a.bild)
    Path(a.out).write_text(json.dumps(result, ensure_ascii=False), encoding='utf-8')
    print(json.dumps({k: (v.get('ok') if isinstance(v, dict) else v) for k, v in result.items()}, ensure_ascii=False))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
