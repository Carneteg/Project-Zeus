from pathlib import Path
import re
import unittest


REPO = Path(__file__).resolve().parents[1]


class TargetedCloudRunWorkflowContract(unittest.TestCase):
    def test_manual_cloud_run_requires_one_exact_target_without_fifo_fallback(self):
        # 172 (#287): the workflow takes one exact cloud run (korning_id); the adapter asks the database
        # which task that run owns (zeus_moln_start) and targets exactly that task. There is no FIFO path.
        flow = (REPO / '.github' / 'workflows' / 'zeus-cloud-run.yml').read_text(encoding='utf-8')
        adapter = (REPO / 'cloud' / 'v172_dispatch.py').read_text(encoding='utf-8')
        self.assertRegex(flow, r'(?ms)^\s{6}korning_id:\n\s+description:.*Exact Zeus cloud-run UUID')
        self.assertRegex(flow, r'(?ms)^\s+required:\s+true\s*$')
        self.assertNotIn('task_id', flow)
        self.assertIn('ZEUS_KORNING_ID: ${{ inputs.korning_id }}', flow)
        self.assertEqual(flow.count('ZEUS_KORNING_ID:'), 1)
        self.assertGreater(flow.index('ZEUS_KORNING_ID:'), flow.index('python -m unittest discover -s cloud -v'))
        self.assertIn('^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$', flow)
        self.assertLess(flow.index('Invalid lowercase korning UUID'), flow.index('SUPABASE_SERVICE_ROLE_KEY'))
        self.assertEqual(flow.count('python cloud/v172_dispatch.py\n'), 1)
        self.assertEqual(flow.count('python cloud_runtime.py\n'), 0, 'runtime runs only through the adapter')
        self.assertIn('db.rpc("zeus_moln_start"', adapter)
        self.assertIn('env["ZEUS_TARGET_TASK_ID"] = task_id', adapter)
        self.assertLess(adapter.index('zeus_moln_start'), adapter.index('cloud_runtime.py'))

if __name__ == '__main__':
    unittest.main()
