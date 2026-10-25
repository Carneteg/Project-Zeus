from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / 'supabase' / 'migrations' / '158_targeted_cloud_claim.sql').read_text(encoding='utf-8')
RUNTIME = (ROOT / 'cloud_runtime.py').read_text(encoding='utf-8')
WORKFLOW = (ROOT / '.github' / 'workflows' / 'zeus-build-live.yml').read_text(encoding='utf-8')


class TargetedCloudClaim158Contract(unittest.TestCase):
    def test_rpc_targets_one_id_and_never_calls_the_fifo_claim(self):
        self.assertIn('where t.id = p_task_id', SQL.lower())
        self.assertNotIn('claim_next_task_ws(', SQL.lower())
        self.assertIn("c.rpc('claim_specific_task_ws'", RUNTIME)

    def test_rpc_keeps_the_existing_eligibility_and_executor_gates(self):
        for guard in (
            'agent_workers where id = p_worker_id and enabled',
            "last_seen_at > now() - interval '2 minutes'",
            'zeus_exekverare_las_ta(p_worker_id)',
            "w.status = 'aktiv'",
            'zeus_uppdrag_vantar(t.id)',
            'zeus_uppdrag_formaga_saknas(',
            'for update of t skip locked',
        ):
            self.assertIn(guard, SQL.lower())

    def test_rpc_acl_is_service_role_only(self):
        lowered = re.sub(r'\s+', ' ', SQL.lower())
        self.assertIn(
            'revoke all on function claim_specific_task_ws(uuid, text[], uuid) from public, anon, authenticated;',
            lowered,
        )
        self.assertIn(
            'grant execute on function claim_specific_task_ws(uuid, text[], uuid) to service_role;',
            lowered,
        )

    def test_runtime_validates_uuid_and_has_no_target_fallback(self):
        self.assertIn("os.environ.get('ZEUS_TARGET_TASK_ID', '').strip()", RUNTIME)
        helper = RUNTIME[RUNTIME.index('def claim_target_task'):RUNTIME.index('def saved_checkpoints')]
        self.assertIn("r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'", helper)
        self.assertNotIn('claim_next_task', helper)
        self.assertIn("os.environ.get('ZEUS_BYGGE_UT', '').strip() and not target_id", RUNTIME)

    def test_manual_build_requires_the_target_and_propagates_it_to_the_agent(self):
        self.assertRegex(WORKFLOW, r'(?ms)^\s+task_id:\n\s+description:.*\n\s+required: true\n')
        self.assertIn('ZEUS_TARGET_TASK_ID: ${{ inputs.task_id }}', WORKFLOW)
        self.assertIn('Exact task gate, before environments or credentials', WORKFLOW)

    def test_runner_worst_case_including_per_job_rounding_is_one_hundred_minutes(self):
        minutes = [int(value) for value in re.findall(r'^\s*timeout-minutes:\s*(\d+)\s*$', WORKFLOW, re.MULTILINE)]
        self.assertEqual(len(minutes), 6)
        self.assertLessEqual(sum(minutes), 94)
        self.assertLessEqual(sum(minutes) + len(minutes), 100)


if __name__ == '__main__':
    unittest.main()
