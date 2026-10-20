"""Step 3, the test job: no secrets, no database, no write token. It takes
the agent job's artifact and the trusted checkout of base, and runs the
build's tests (and, when asked, the mutation test and the visual check) in
the isolated container from cloud/sandlada*.py.

The manifest is untrusted: it only says which commit to test. Whatever it
claims, the publish job binds the result to the database's commit
(zeus_moln_bygge_kontrollera refuses a result for any other commit).

Writes test-resultat.json (sandlada schema 1) and, with --mutanter or a
project, granskning.json (validated mutation and visual results).
"""
import json
from pathlib import Path
import re
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sandlada  # noqa: E402
import sandlada_granskning as granskning  # noqa: E402

MAX_MANIFEST_BYTES = 4096
SHA = re.compile(r'^[0-9a-f]{40}$')
SLUG = re.compile(r'^[a-z0-9-]{3,30}$')


def read_manifest(path):
    raw = Path(path).read_bytes()
    if len(raw) > MAX_MANIFEST_BYTES:
        raise sandlada.SandladaFel('manifestet är för stort')
    try:
        data = json.loads(raw, parse_constant=sandlada._no_constant)
    except ValueError:
        raise sandlada.SandladaFel('manifestet är inte giltig JSON') from None
    if not isinstance(data, dict) or data.get('schema') != 1:
        raise sandlada.SandladaFel('okänt manifest')
    if not (SHA.match(str(data.get('bas_sha'))) and SHA.match(str(data.get('commit_sha')))):
        raise sandlada.SandladaFel('manifestets bas eller commit är ogiltig')
    if data.get('typ') not in ('zeus', 'projekt'):
        raise sandlada.SandladaFel('manifestets typ är ogiltig')
    slug = data.get('projekt_slug')
    if data['typ'] == 'projekt':
        if not SLUG.match(str(slug)):
            raise sandlada.SandladaFel('manifestets projektmapp är ogiltig')
        try:
            sandlada.leverans.projekt_testkatalog(slug)
        except ValueError:
            raise sandlada.SandladaFel('manifestets projektmapp är ogiltig') from None
    return data


def testkatalog(manifest):
    """#104/#105: a project's tests are exactly zeus_tests/<slug>, derived from
    the slug (the publish job binds the slug to the database); Zeus keeps tests/."""
    if manifest['typ'] != 'projekt':
        return None
    return sandlada.leverans.projekt_testkatalog(manifest['projekt_slug'])


def run(repo, artefakt, ut, mutanter=0, testtid=None, bild=None, image=sandlada.IMAGE):
    artefakt, ut = Path(artefakt), Path(ut)
    ut.mkdir(parents=True, exist_ok=True)
    commit = '0' * 40
    granskad = {}
    katalog = None
    try:
        m = read_manifest(artefakt / 'bygge.json')
        commit = m['commit_sha']
        katalog = testkatalog(m)
        with tempfile.TemporaryDirectory(prefix='zeus-sandlada-') as tmp:
            tree = Path(tmp) / 'w'
            diff = []
            sandlada.export_tree(repo, artefakt / 'bygge.bundle', m['bas_sha'], commit, tree, diff_out=diff)
            result = sandlada.run_tests(tree, commit, image, katalog=katalog)
            if result.get('ok') and mutanter > 0:
                granskad['mutation'] = granskning.validate_mutation(
                    granskning.run_mutations(tree, diff[0], commit, mutanter, testtid, image=image, katalog=katalog))
            if m['typ'] == 'projekt':
                granskad['visuell'] = granskning.run_visual(tree, m['projekt_slug'], bild)
    except (sandlada.SandladaFel, sandlada.subprocess.CalledProcessError, OSError) as e:
        reason = str(e) if isinstance(e, sandlada.SandladaFel) else 'paketet, manifestet eller basen gick inte att läsa'
        result = {'schema': sandlada.SCHEMA, 'ok': False, 'commit': commit,
                  'kommando': ' '.join(sandlada.test_command(katalog)), 'antal': 0, 'misslyckade': 0,
                  'fel': reason[:300], **({'katalog': katalog} if katalog else {})}
    sandlada.validate_result(result)
    (ut / 'test-resultat.json').write_text(json.dumps(result, ensure_ascii=False), encoding='utf-8')
    if granskad:
        (ut / 'granskning.json').write_text(json.dumps(granskad, ensure_ascii=False), encoding='utf-8')
    return result, granskad


def main(argv=None):
    import argparse
    p = argparse.ArgumentParser(description='Testjobbet: byggets tester i den isolerade containern.')
    p.add_argument('--repo', required=True, help='betrodd utcheckning av basen, utan hemligheter')
    p.add_argument('--artefakt', required=True, help='agentjobbets artefakt (bygge.bundle, bygge.json)')
    p.add_argument('--ut', required=True)
    p.add_argument('--mutanter', type=int, default=0)
    p.add_argument('--testtid', type=float, default=None)
    p.add_argument('--bild', default=None)
    a = p.parse_args(argv)
    result, granskad = run(a.repo, a.artefakt, a.ut, a.mutanter, a.testtid, a.bild)
    print(json.dumps({'ok': result.get('ok'), 'antal': result.get('antal'), 'fel': result.get('fel'),
                      **{k: v.get('ok') for k, v in granskad.items()}}, ensure_ascii=False))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
