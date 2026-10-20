"""Run the actual local suite and write a machine-readable receipt."""
import io
import json
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))


def main():
    stream = io.StringIO()
    suite = unittest.defaultTestLoader.discover(str(ROOT/'tests'))
    result = unittest.TextTestRunner(stream=stream, verbosity=2).run(suite)
    evidence = ROOT/'evidence'
    evidence.mkdir(exist_ok=True)
    (evidence/'tests.txt').write_text(stream.getvalue(), encoding='utf-8')
    receipt = dict(tests=result.testsRun, failures=len(result.failures), errors=len(result.errors),
                   skipped=len(result.skipped), success=result.wasSuccessful(),
                   live_delivery=False, tts_verified=False, spotify_received=False)
    (evidence/'tests.json').write_text(json.dumps(receipt, indent=2)+'\n')
    print(json.dumps(receipt))
    return 0 if result.wasSuccessful() else 1


if __name__ == '__main__':
    raise SystemExit(main())
