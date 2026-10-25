from pathlib import Path
import re
import unittest


REPO = Path(__file__).resolve().parents[1]


class TargetedCloudRunWorkflowContract(unittest.TestCase):
    def test_manual_cloud_run_requires_one_exact_target_without_fifo_fallback(self):
        flow = (REPO / '.github' / 'workflows' / 'zeus-cloud-run.yml').read_text(encoding='utf-8')
        self.assertRegex(flow, r'(?ms)^\s{6}task_id:\n\s+description:.*Exact Zeus task UUID')
        self.assertRegex(flow, r'(?ms)^\s+required:\s+true\s*$')
        self.assertIn('ZEUS_TARGET_TASK_ID: ${{ inputs.task_id }}', flow)
        self.assertEqual(flow.count('ZEUS_TARGET_TASK_ID:'), 1)
        self.assertGreater(flow.index('ZEUS_TARGET_TASK_ID:'), flow.index('python -m unittest discover -s cloud -v'))
        self.assertIn('^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$', flow)
        self.assertLess(flow.index('Invalid lowercase task UUID'), flow.index('SUPABASE_SERVICE_ROLE_KEY'))
        self.assertEqual(flow.count('python cloud_runtime.py\n'), 1)


if __name__ == '__main__':
    unittest.main()
