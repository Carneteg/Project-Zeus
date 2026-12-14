"""Bygg inert referensarkiv ur två redan hämtade Git-objekt. Ingen checkout eller nätåtkomst."""
import argparse
import hashlib
import json
import posixpath
import re
import subprocess
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCK = {
    'pm': ('phuryn/pm-skills', '9af7bfd0bc47fdad43c2eaa7a43cd13918e7aaef'),
    'mkt': ('coreyhaines31/marketingskills', '64d38bd2457a813a7c8db1f2f7d0a0cd87bdecb1'),
}


def git(repo, *args):
    return subprocess.check_output(['git', '--no-replace-objects', '-C', repo, *args])


def kind(path):
    if path == 'LICENSE':
        return 'licens'
    if path.startswith(('pm-', 'skills/')) and path.endswith('/SKILL.md'):
        return 'metod'
    if '/commands/' in path and path.endswith('.md'):
        return 'arbetsflöde'
    if path.startswith(('pm-', 'skills/', 'tools/integrations/')) and path.endswith(('.md', '.csv')):
        return 'referens'
    return 'utesluten'


def inventory(repo, key, archive):
    import yaml
    name, commit = LOCK[key]
    files = {}
    for entry in git(repo, 'ls-tree', '-rz', commit).split(b'\0'):
        if not entry:
            continue
        meta, path = entry.decode().split('\t', 1)
        mode, typ, oid = meta.split()
        assert typ == 'blob' and not path.startswith('/') and '..' not in path.split('/')
        files[path] = dict(oid=oid, mode=mode, typ=kind(path))
    names = {p.split('/')[-2] for p in files if files[p]['typ'] == 'metod'}
    for path, row in files.items():
        b = git(repo, 'cat-file', 'blob', row['oid'])
        row['sha256'] = hashlib.sha256(b).hexdigest()
        if row['typ'] == 'utesluten':
            continue
        assert row['mode'] in ('100644', '100755')
        s = b.decode()
        member = zipfile.ZipInfo(key + '/' + path + '.txt')
        member.external_attr = 0o100444 << 16
        archive.writestr(member, b, compress_type=zipfile.ZIP_DEFLATED)
        if path == 'LICENSE':
            assert 'MIT License' in s and 'Permission is hereby granted' in s
            continue
        row['avsnitt'] = re.findall(r'^#{1,4} +(.+)', s, re.M)
        links = re.findall(r'\]\(([^)\s]+)', s)
        row['externa'] = sorted({l for l in links if '://' in l})
        targets = {posixpath.normpath(posixpath.join(posixpath.dirname(path), l.split('#')[0]))
                   for l in links if '://' not in l and not l.startswith('#')}
        row['lokala'] = sorted(targets & files.keys())
        row['olösta'] = sorted(targets - files.keys())
        row['resurser'] = sorted(set(re.findall(r'[\w./-]+\.(?:py|js|mjs|sh|json|md|csv)\b', s)))
        if row['typ'] in ('metod', 'arbetsflöde'):
            front = yaml.safe_load(s.split('---', 2)[1]) if s.startswith('---') else {}
            slug = path.split('/')[-2] if row['typ'] == 'metod' else Path(path).stem
            row.update(id=key + '/' + row['typ'] + '/' + slug,
                       namn=front.get('name', slug), beskrivning=front.get('description'),
                       status='importerad', område=path.split('/')[0] if key == 'pm' else slug,
                       nämnda=sorted(n for n in names - {slug} if re.search(
                           r'(?<![\w-])' + re.escape(n) + r'(?![\w-])', s)))
    return dict(källa='https://github.com/' + name, commit=commit, licens='MIT', filer=files)


def build(pm, mkt, output):
    output.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output/'original.zip', 'w') as archive:
        data = {k: inventory(repo, k, archive) for k, repo in [('pm', pm), ('mkt', mkt)]}
    (output/'index.json').write_text(json.dumps(data, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ('pm', 'mkt', 'output'):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    build(args.pm, args.mkt, args.output)
