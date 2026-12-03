"""Source evidence from the exact Elpriskollen commit, independent of the browser probe."""
from html.parser import HTMLParser
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unicodedata
from urllib.parse import urlsplit
import uuid

from cloud import sandlada
from cloud.projektbygge import IMAGE

KEYS = ('static_template', 'npm_tests', 'no_external_libraries')
PROBE_CONTAINER = 'ZEUS_ELPRISPROV_CONTAINER'
ORIGINS = {prefix + 'zeus-projekt/elpriskollen' + suffix
           for prefix in ('https://github.com/', 'git@github.com:', 'ssh://git@github.com/')
           for suffix in ('', '.git')}
# Match named functions and the independent tests that should detect their loss.
TOPICS = (
    ('timmedel', r'tim.*medel|medel.*tim|hour.*(?:mean|averag)|(?:mean|averag).*hour|kvart.*tim'),
    ('billigaste timmar', r'billig.*tim|cheapest.*hours?|lowest.*hours?'),
    ('billigaste fönster', r'(?:fonster|window|sammanhangande)'),
)
FUNCTION = re.compile(r'\bfunction\s+([^\W\d]\w*)\s*\([^(){}]*\)\s*\{', re.UNICODE)
IMPORT = re.compile(r'''\b(?:from\s*|import\s*(?:\(\s*)?|require\s*\(\s*)["']([^"']+)["']''')


def _out(status, detail):
    return {'status': status, 'detail': detail}


def _fold(text):
    return ''.join(ch for ch in unicodedata.normalize('NFKD', text.lower())
                   if not unicodedata.combining(ch))


class Assets(HTMLParser):
    def __init__(self):
        super().__init__()
        self.urls = []
        self.unknown_imports = False

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'script' and (attrs.get('type') or '').lower() == 'importmap':
            self.unknown_imports = True
        if tag == 'script' and attrs.get('src'):
            self.urls.append(attrs['src'])
        if tag == 'link' and 'stylesheet' in (attrs.get('rel') or '').lower().split():
            self.urls.append(attrs.get('href') or '')


def _source_checks(tree):
    package = json.loads((tree / 'package.json').read_text())
    if not isinstance(package, dict):
        raise ValueError('package.json')
    external = any(package.get(key) for key in ('dependencies', 'optionalDependencies', 'peerDependencies'))
    page = tree / 'index.html'
    uncertain = not page.is_file()
    if page.is_file():
        assets = Assets()
        assets.feed(page.read_text())
        uncertain |= assets.unknown_imports
        external |= any(urlsplit(url).scheme or urlsplit(url).netloc for url in assets.urls)
    files = [p for p in tree.rglob('*') if p.is_file() and
             not any(d in ('tests', 'test', 'docs', '.github') for d in p.relative_to(tree).parts[:-1])]
    for path in files:
        if path.suffix in ('.js', '.mjs', '.html'):
            code = path.read_text()
            uncertain |= bool(re.search(r'''\b(?:import|require)\s*\(\s*(?![\s"'])''', code))
            uncertain |= any(part in ('vendor', 'node_modules') for part in path.relative_to(tree).parts)
            uncertain |= path.name.endswith('.min.js')
            external |= any(not spec.startswith(('./', '../', '/')) or spec.startswith('//')
                            for spec in IMPORT.findall(code))
        if path.suffix == '.css':
            external |= bool(re.search(r'''@import\s+(?:url\(\s*)?["']?(?:https?:)?//''', path.read_text(), re.I))
    marker = tree / '.zeus/mall.json'
    template = marker.is_file() and json.loads(marker.read_text())
    static = (page.is_file() and isinstance(template, dict) and template.get('schema') == 1
              and type(template.get('mall')) is int and template['mall'] > 0)
    dependency_status = 'fail' if external else 'unknown' if uncertain else 'pass'
    return {
        'static_template': _out(dependency_status if static else 'fail',
                                'Kontrollerade index.html, mallens versionsmarkör och sidans beroenden.'),
        'no_external_libraries': _out(dependency_status,
                                      'Kontrollerade paketberoenden, modulimporter, skript och stilmallar i källan.'),
    }


def _npm(tree):
    name = os.environ.get(PROBE_CONTAINER, '')
    if not re.fullmatch(r'zeus-elprisprov-[0-9a-f]{32}', name):
        name = 'zeus-elprisprov-' + uuid.uuid4().hex
    command = sandlada.docker_command(tree, name, image=IMAGE, command=('npm', 'test'))
    try:
        code, tail, stopped = sandlada.stream_output(command, 90, on_stop=lambda: sandlada.remove_container(name))
    finally:
        sandlada.remove_container(name)
    if stopped or code in (None, 125, 126, 127):
        return None, ''
    return code, tail.decode('utf-8', errors='replace')


def _npm_tests(tree):
    code, output = _npm(tree)
    if code is None:
        return _out('unknown', 'Den isolerade npm-körningen kunde inte slutföras.')
    if code != 0:
        return _out('fail', f'npm test slutade med kod {code}.')
    if not re.search(r'(?m)^# pass [1-9]\d*\s*$', output):
        return _out('unknown', 'npm test lyckades men antalet godkända Node-prov kunde inte styrkas.')
    module = tree / 'elpris.js'
    if not module.is_file():
        return _out('unknown', 'Saknar identifierad beräkningsmodul för täckningsprovet.')
    source = module.read_text()
    used_functions = set()
    used_tests = set()
    for label, pattern in TOPICS:
        matches = [m for m in FUNCTION.finditer(source) if re.search(pattern, _fold(m[1]))]
        if len(matches) != 1 or matches[0][1] in used_functions:
            return _out('unknown', f'Kunde inte entydigt välja en funktion för {label}.')
        used_functions.add(matches[0][1])
        end = matches[0].end()
        module.write_text(source[:end] + '\nreturn undefined;\n' + source[end:])
        try:
            code, output = _npm(tree)
        finally:
            module.write_text(source)
        failures = re.findall(r'(?m)^\s*not ok \d+\s+-\s+(.+)$', output)
        detected = {title for title in failures if re.search(pattern, _fold(title))}
        if not code or not (detected - used_tests):
            return _out('unknown', f'Kunde inte belägga att ett körbart sakprov fångar fel i {label}.')
        used_tests.update(detected)
    return _out('pass', 'npm test gick igenom. Tre isolerade ändringar fällde rätt sakprov för timmedel, timmar och fönster.')


def probe_source(checkout: Path, git_sha: str) -> dict:
    """The trusted caller obtains a clean clone of the observed repository. Run only a Git export."""
    def unknown(reason):
        return {key: _out('unknown', reason) for key in KEYS}

    try:
        if not isinstance(git_sha, str) or not re.fullmatch('[a-f0-9]{40}', git_sha):
            return unknown('Saknar fullständig Git-revision.')
        if (sandlada._git(checkout, 'config', '--get', 'remote.origin.url').lower() not in ORIGINS
                or sandlada._git(checkout, 'rev-parse', 'HEAD') != git_sha
                or sandlada._git(checkout, 'replace', '-l')
                or sandlada._git(checkout, 'status', '--porcelain', '--untracked-files=normal')):
            return unknown('Checkoutens repo, revision eller rena arbetsläge matchade inte releasen.')
        with tempfile.TemporaryDirectory(prefix='zeus-elprisprov-') as temp:
            tree = Path(temp) / 'source'
            tree.mkdir(mode=0o755)
            if sandlada._check_listing(checkout, git_sha) != sandlada._extract(checkout, git_sha, tree):
                return unknown('Kunde inte exportera hela den registrerade revisionen som vanliga filer.')
            paths = list(tree.rglob('*'))
            if any(path.is_symlink() for path in paths):
                return unknown('Källträdet innehåller symboliska länkar.')
            if any(path.name == '.gitattributes' and 'export-' in path.read_text() for path in paths):
                return unknown('Exportattribut kan ändra den registrerade källan.')
            # The export lives under a private temporary directory. The non-root
            # container must be able to traverse its read-only bind mount.
            for path in [tree, *paths]:
                if path.is_dir():
                    path.chmod(0o755)
            checks = _source_checks(tree)
            try:
                checks['npm_tests'] = _npm_tests(tree)
            except (subprocess.SubprocessError, OSError):
                checks['npm_tests'] = _out('unknown', 'npm-sandlådan kunde inte köras.')
            return checks
    except (OSError, ValueError, UnicodeError, sandlada.SandladaFel, subprocess.SubprocessError):
        return unknown('Kunde inte läsa eller exportera den registrerade källrevisionen.')
