"""Prova de publicerbara filerna från exakt projektcommit med lokal Chromium."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from playwright.sync_api import sync_playwright

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from cloud import bevis
from tests.db.g0_orderkvitto_vatten import kundprov


SOKVAGAR = ('index.html', *kundprov.ASSETS)


def water_facts(repo, head, slug):
    """Läs, kör och mät de faktiska filerna på en full Git-SHA."""
    if not isinstance(head, str) or not re.fullmatch(r'[0-9a-f]{40}', head):
        raise ValueError('vattenprovet kräver full Git-SHA')
    if not isinstance(slug, str) or not re.fullmatch(r'[a-z0-9](?:[a-z0-9-]{0,40}[a-z0-9])?', slug):
        raise ValueError('vattenprovet kräver en giltig projektslug')
    repo = Path(repo).resolve()
    tree = subprocess.check_output(['git', 'ls-tree', '-z', head, '--', *SOKVAGAR], cwd=repo, timeout=10)
    files = {}
    for row in tree.split(b'\0'):
        if not row:
            continue
        metadata, raw_path = row.split(b'\t', 1)
        mode, file_type, blob = metadata.decode('ascii').split()
        path = raw_path.decode('ascii')
        if file_type != 'blob' or mode != '100644' or path not in SOKVAGAR:
            raise ValueError(f'vattenprovets projektfil är ogiltig: {path}')
        size = int(subprocess.check_output(['git', 'cat-file', '-s', blob], cwd=repo, timeout=10))
        if not 0 < size <= 512_000:
            raise ValueError(f'vattenprovets projektfil har ogiltig storlek: {path}')
        files[path] = subprocess.check_output(['git', 'show', f'{head}:{path}'], cwd=repo, timeout=10).decode('utf-8')
    if files.keys() != set(SOKVAGAR):
        raise ValueError('vattenprovets HTML eller malldelar saknas i den exakta commiten')

    chromium = os.environ.get('ZEUS_WATER_CHROMIUM') or bevis.chrome()
    if not chromium:
        raise RuntimeError('ingen Chromium installerad för vattenprovet')
    with tempfile.TemporaryDirectory(prefix='zeus-vatten-chrome-') as home, sync_playwright() as pw:
        with pw.chromium.launch(executable_path=chromium, env={'PATH': os.defpath, 'HOME': home},
                                args=['--host-resolver-rules=MAP * ~NOTFOUND', '--disable-quic']) as browser:
            context = browser.new_context(viewport={'width': 360, 'height': 850}, service_workers='block')
            context.route_web_socket('**/*', lambda socket: socket.close())
            return kundprov.run(context.new_page(), files['index.html'],
                                {name: files[name] for name in kundprov.ASSETS}, slug=slug)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, required=True)
    parser.add_argument('--head', required=True)
    parser.add_argument('--slug', required=True)
    args = parser.parse_args()
    print(json.dumps(water_facts(args.repo, args.head, args.slug), ensure_ascii=False))


if __name__ == '__main__':
    main()
