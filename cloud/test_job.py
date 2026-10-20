"""Choose a pinned, credential-free test base; never execute product code here."""
import argparse
from pathlib import Path

from cloud.base_transfer import restore, BaseTransferError
from cloud.pipeline import read_object
from cloud.pipeline_test import main as test_main


def run(*, bases, artifact, output, store, zeus_sha, products_sha, execute=test_main):
    manifest = read_object(Path(artifact) / 'bygge.json', 4096)
    typ = manifest.get('typ')
    if typ not in ('zeus', 'projekt'):
        raise BaseTransferError('Unknown test repository')
    expected = zeus_sha if typ == 'zeus' else products_sha
    if manifest.get('bas_sha') != expected:
        raise BaseTransferError('Build base differs from preparation job')
    name = 'zeus' if typ == 'zeus' else 'products'
    restore(Path(bases) / (name + '.bundle'), store, expected)
    return execute(['--repo', str(store), '--artifact', str(artifact), '--out', str(output)])


def main(argv=None):
    parser = argparse.ArgumentParser()
    for name in ('bases', 'artifact', 'output', 'store', 'zeus-sha', 'products-sha'):
        parser.add_argument('--' + name, required=True)
    args = parser.parse_args(argv)
    try:
        return run(**vars(args))
    except Exception:
        print('Test job blocked: pinned base or artifact unavailable')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
