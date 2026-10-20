"""Secret-free test-job entry point; all generated execution stays in Docker."""
import argparse
import json
from pathlib import Path

from cloud.molnbygge_test import run


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument('--repo', required=True)
    parser.add_argument('--artifact', required=True)
    parser.add_argument('--out', required=True)
    args = parser.parse_args(argv)
    result, checks = run(args.repo, args.artifact, args.out, mutanter=5)
    envelope = {'commit': result['commit'], 'checks': checks}
    (Path(args.out) / 'quality-envelope.json').write_text(json.dumps(envelope), encoding='utf-8')
    # No raw test output or product text in job logs.
    print(json.dumps({'stage': 'tested', 'commit': result['commit'], 'ok': result['ok'],
                      'checks': {name: data.get('ok') for name, data in checks.items()}}))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
