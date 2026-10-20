"""Offline guard mutations for real process-restart tests; no source writes.

Run from repo root. Each mutant lives only inside fresh secret-free children.
PASS means the normal tests reject both deliberately weakened client guards.
This is not SQL fencing, provider access or unattended-delivery acceptance.
"""
import io
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from cloud.test_recovery_process_restart import RecoveryProcessRestartTests

BOOTSTRAP = """
import inspect
from pathlib import Path
import runpy
import sys
target, mutant = sys.argv[1], sys.argv[2]
sys.path.insert(0, str(Path(target).resolve().parents[1]))
from cloud import deployment_checkpoint, deployment_lookup, recover_preview
if mutant == 'rediscover':
    original = deployment_lookup.DeploymentLookup.__init__
    def ignore_pin(self, *args, **kwargs):
        if sys.argv[-1] == 'resume':
            kwargs['pinned'] = None
        return original(self, *args, **kwargs)
    deployment_lookup.DeploymentLookup.__init__ = ignore_pin
elif mutant == 'identity':
    source = inspect.getsource(deployment_checkpoint.register_checkpointed)
    guard = "record['identity'] != identity"
    assert source.count(guard) == 1
    namespace = dict(deployment_checkpoint.__dict__)
    exec(compile(source.replace(guard, 'False'), '<identity-guard-mutation>', 'exec'), namespace)
    recover_preview.register_checkpointed = namespace['register_checkpointed']
else:
    raise AssertionError('Unknown mutation')
sys.argv = [target, *sys.argv[3:]]
runpy.run_path(target, run_name='__main__')
"""


def check():
    real_run = subprocess.run
    for mutant, expected_failures, expected_detail in (
        ('rediscover', 2, '2 != 1'),
        ('identity', 1, '1 != 0'),
    ):
        def launch(command, **kwargs):
            assert command[1:3] == ['-I', '-B']
            assert command[4] == '--recovery-child'
            changed = command[:3] + ['-c', BOOTSTRAP, command[3], mutant, *command[4:]]
            return real_run(changed, **kwargs)
        output = io.StringIO()
        suite = unittest.defaultTestLoader.loadTestsFromTestCase(RecoveryProcessRestartTests)
        with patch('subprocess.run', side_effect=launch):
            result = unittest.TextTestRunner(stream=output).run(suite)
        assert result.testsRun == 3, output.getvalue()
        assert not result.errors, output.getvalue()
        assert len(result.failures) == expected_failures, output.getvalue()
        assert all(expected_detail in detail for _, detail in result.failures), output.getvalue()
        print(mutant + ': caught by ' + str(expected_failures) + ' intended assertion failure(s), 0 errors')


if __name__ == '__main__':
    check()
