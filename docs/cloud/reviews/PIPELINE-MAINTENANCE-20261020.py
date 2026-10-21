"""Offline mutation evidence; invoke from repo root, no source files changed."""
import contextlib
import inspect
import io
from pathlib import Path
import sys
import textwrap
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from cloud import test_pipeline
from cloud.test_pipeline_maintenance import FixtureMaintenanceTests


def check():
    owner = test_pipeline.SyntheticJobProofTests
    name = 'test_fixture_starts_without_tests_and_variants_differ_only_as_intended'
    original = getattr(owner, name)
    source = textwrap.dedent(inspect.getsource(original))
    for label, before, after in (
        ('gc-disabled', "'gc.auto=0'", "'gc.auto=1'"),
        ('maintenance-disabled', "'maintenance.auto=false'", "'maintenance.auto=true'"),
    ):
        assert source.count(before) == 1
        namespace = dict(test_pipeline.__dict__)
        exec(compile(source.replace(before, after), '<fixture-mutation>', 'exec'), namespace)
        output = io.StringIO()
        with patch.object(owner, name, namespace[name]), contextlib.redirect_stdout(io.StringIO()):
            suite = unittest.defaultTestLoader.loadTestsFromTestCase(FixtureMaintenanceTests)
            result = unittest.TextTestRunner(stream=output).run(suite)
        assert result.testsRun == 1 and len(result.failures) == 4 and not result.errors, output.getvalue()
        expected = 'AssertionError: ' + repr(before.strip("'")) + ' not found'
        assert all(expected in detail for _, detail in result.failures), output.getvalue()
        print(label + ': caught by assertion (' + str(len(result.failures)) + ' fetch failures)')
    assert getattr(owner, name) is original


if __name__ == '__main__':
    check()
