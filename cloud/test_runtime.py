import ast
import importlib.util
import os
from pathlib import Path
import re
import tempfile
import threading
import time
import types
import unittest
from unittest.mock import patch, Mock

REPO = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('cloud_runtime', REPO / 'cloud_runtime.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


class Query:
    def __init__(self, db, table):
        self.db, self.table, self.action, self.filters = db, table, 'select', []
        self.payload, self.count, self.after = None, None, None

    def select(self, *a): return self
    def order(self, *a): return self
    def limit(self, n): self.count = n; return self
    def eq(self, k, v): self.filters.append((k, v)); return self
    def in_(self, k, v): return self
    def gt(self, k, v): self.after = v; return self
    def update(self, x): self.action = 'update'; self.payload = x; return self
    def upsert(self, x, **kw): self.action = 'upsert'; self.payload = x; return self

    def execute(self):
        self.db.calls.append((self.table, self.action, self.payload, self.filters))
        if self.action == 'upsert' and self.db.fail_save:
            raise RuntimeError('SYNTHETIC-SECRET-DO-NOT-ECHO')
        if self.action == 'select':
            data = self.db.rows.get(self.table, [])
            if self.after is not None: data = [r for r in data if r['path'] > self.after]
            if self.count is not None: data = data[:self.count]
            return types.SimpleNamespace(data=data)
        return types.SimpleNamespace(data=[])


class DB:
    def __init__(self):
        self.calls, self.fail_save = [], False
        self.rpcs, self.fail_report = [], False
        self.rpc_rows = {}
        self.rows = {'agent_workers': [], 'agent_tasks': [{'id': 'task-id', 'status': 'completed'}], 'zeus_workspaces': [{'id': 'zeus-id', 'slug': 'zeus', 'status': 'aktiv', 'vaxel_pa': True}], 'zeus_cloud_files': [], 'zeus_installningar': [{'nyckel':'moln.checkpoint_fil_max_kb','varde':200},{'nyckel':'moln.checkpoint_totalt_max_kb','varde':5000},{'nyckel':'exekverare.via_vaxel','varde':True}]}

    def table(self, name): return Query(self, name)

    def rpc(self, name, values):
        self.rpcs.append((name, values))
        def execute():
            if self.fail_report:
                raise RuntimeError('SYNTHETIC-SECRET-DO-NOT-ECHO')
            return types.SimpleNamespace(data=self.rpc_rows.get(name, {}))
        return types.SimpleNamespace(execute=execute)


class FakeWorker:
    def __init__(self, root, db):
        self.root, self.db = root, db
        self._lock_lost = threading.Event()
        self.events, self.statuses, self.releases, self.seen_goals = [], [], [], []
        self.task = {'id': 'task-id', 'goal': 'Write a note', 'workspace_id': 'zeus-id'}
        self.claim_error, self.run_error, self.lose_lock = None, None, False
        self.registered = False
        self.agent = types.SimpleNamespace(run_agent=self.agent_run)
        self.thread = Mock()
        self.thread.is_alive.return_value = False
        # The worker's delivery functions, replaced by the parking during a cloud build.
        self.ByggeParkerat = type('ByggeParkerat', (Exception,), {})
        self.leverera_bygge = self.leverera_projekt = None

    def now_iso(self): return '2026-10-12T10:00:00+00:00'
    def register_worker(self, c, name): self.registered = True; return {'id': 'cloud-id'}
    def status_migrationer(self, root): return ['165_moln_exakt_filpolicy']
    def worker_enabled(self, *a): return True
    def claim_next_task(self, *a):
        if self.claim_error: raise self.claim_error
        return self.task
    def start_heartbeat_thread(self, wid, stop_event=None):
        self.stop = stop_event
        if self.lose_lock: self._lock_lost.set()
        return self.thread
    def release_lock(self, c, wid):
        assert self.stop.is_set() if hasattr(self, 'stop') else True
        self.releases.append(wid)
    def log_db_event(self, c, kind, data=None, **kw): self.events.append((kind, data, kw))
    def agent_run(self, goal, **kw):
        self.seen_goals.append(goal)
        if kw['abort_check'](): return {'status': 'aborted'}
        p = self.root / 'docs/cloud/task-result.md'; p.parent.mkdir(parents=True, exist_ok=True); p.write_text('result')
        return {'status': 'completed'}
    def run_task(self, c, wid, task, timeout, runner=None):
        self.statuses.append(('running', wid))
        if self.run_error: raise self.run_error
        result = runner(task['goal'], abort_check=lambda: False)
        self.statuses.append((result['status'], wid))


class RuntimeTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        p = self.root / m.CONTEXT_FILE; p.parent.mkdir(parents=True); p.write_text('Zeus only: no publication or spending.')
        self.git = patch.object(m.subprocess, 'run', return_value=types.SimpleNamespace(stdout='a' * 40, returncode=0)); self.git.start(); self.addCleanup(self.git.stop)

    def row(self, text, base=None, path='docs/cloud/out/result.md'):
        return dict(path=path, content=text, content_sha=m.digest(text.encode()), base_sha=base)

    def worker(self):
        db = DB(); return FakeWorker(self.root, db), db

    def test_curated_write_scope_matches_the_claimed_council_not_the_goal_text(self):
        # Replay the live conflict through run_once, including the shipped brief.
        (self.root / m.CONTEXT_FILE).write_bytes((REPO / m.CONTEXT_FILE).read_bytes())
        path = 'docs/rad/2026-12-02-cb586138/zeus-digital-product-storefront.md'
        original_goal = f'Rådsuppdrag: skriv anteckningen i {path}.'
        generic_scope = 'Arbeta endast med Zeus-noter i docs/cloud/.'
        council_scope = 'Rådsuppdrag: skriv endast den Markdown-fil som uppdraget anger'
        for council in (True, False):
            with self.subTest(council=council):
                w, db = self.worker()
                w.task['goal'] = original_goal
                if council:
                    w.task['rad_id'] = 'cb586138-d542-4623-9f0d-0dbdc625e3fe'
                w.agent.run_agent = Mock(return_value={'status': 'completed'})
                self.assertEqual(m.run_once(w, db, self.root), 0)
                w.agent.run_agent.assert_called_once()
                goal = w.agent.run_agent.call_args.args[0]
                self.assertIn(original_goal, goal)
                self.assertIn('KONTEXT.md är en skyddad brief', goal)
                self.assertEqual(council_scope in goal, council)
                self.assertEqual(generic_scope in goal, not council)
                # The prompt alone never grants access, even to the requested file.
                policy = w.agent.run_agent.call_args.kwargs['tool_policy']
                self.assertFalse(policy('write_file', {'path': path})['success'])

    def test_project_bound_goal_gets_its_own_scope_never_zeus_or_another_projects(self):
        # G0-körning 2 (byggplanen 0277ee9e, 2/12): Zeus-briefen ("Andra ... projekt ... ingår inte") och skrivbeskedet
        # för Zeus-noter fick agenten att vägra och verifieraren att flagga projektisolering. Ett projektbundet mål får
        # bara en neutral avgränsning till sitt eget projekt; två projekt parallellt får var sitt id och aldrig det andras.
        # Verktygspolicyn är oförändrad.
        (self.root / m.CONTEXT_FILE).write_bytes((REPO / m.CONTEXT_FILE).read_bytes())
        a, b = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474', '14ba21a7-1037-47fc-9eba-d9390f8303c8'
        ide = '679bfa2a-cc21-4e6a-ab19-64b1790b953b'
        fall = {
            f'[TEXTLÄGE] [BYGGPLAN {a}] [KLASS:skriva] [KRITISK] Föreslå en byggplan.': a,
            f'[TEXTLÄGE] [BYGGPLAN {b}] [KLASS:skriva] Föreslå en byggplan.': b,
            f'[TEXTLÄGE] [OMPLANERA {b}] Planera om.': b,
            f'[TEXTLÄGE] [PROJEKTANALYS {a}] omgång 1 mall 5 [KORT_STARTUNDERLAG_332] Rapport.': a,
            f'[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE {b}] [KRITISK] Nästa handling.': b,
            f'[TEXTLÄGE] [SYSTEMKARTA] IDE {ide} Rita kartan.': ide,
            f'[TEXTLÄGE] [SYSTEMKARTA] {a} Rita projektets karta.': a,
            f'[TEXTLÄGE] [KLASS:skriva] [ROLL:pm {b}] Rollpaket (styrkontrakt, sha256 {"0" * 64}):\nSkriv förslaget.': b,
            f'[TEXTLÄGE] [KLASS:granska] [ROLL:qa {a}] [FAMILJ:openai,google] Rollpaket.': a,
            f'[TEXTLÄGE] [KLASS:skriva] [ROLL:supportagent {a}] Svara kunden.': a,
            f'[TEXTLÄGE] [KLASS:skriva] [ROLL:PM {a}] Versaler är inget rollhuvud.': None,
            f'[TEXTLÄGE] [KLASS:skriva] [ROLL:pm {a[:-1]}] Kort id.': None,
            f'[TEXTLÄGE] [UTREDNING x] [ROLL:pm {a}] Annat uppdrag först.': None,
            f'Skriv [ROLL:pm {a}] i texten.': None,
            '[TEXTLÄGE] Skriv en Zeus-not.': None,
            f'[TEXTLÄGE] [KLASS:skriva] [UTREDNING {a}] Utred incidenten.': None,
            f'[TEXTLÄGE] [UTREDNING x] [BYGGPLAN {a}] Utred byggplanen.': None,
            f'[TEXTLÄGE] [KLASS:skriva] [UTREDNING {b}] [BYGGPLAN {a}] Utred.': None,
            f'[TEXTLÄGE] [ANNAT] [OMPLANERA {b}] Planera om.': None,
            f'Planera [BYGGPLAN {a}] i texten.': None,
        }
        for original_goal, pid in fall.items():
            with self.subTest(goal=original_goal):
                w, db = self.worker()
                w.task['goal'] = original_goal
                w.agent.run_agent = Mock(return_value={'status': 'completed'})
                self.assertEqual(m.run_once(w, db, self.root), 0)
                goal = w.agent.run_agent.call_args.args[0]
                self.assertTrue(goal.startswith(original_goal))
                tillagg = goal[len(original_goal):]
                if pid:
                    self.assertNotIn('ZEUS CONTEXT', tillagg)
                    self.assertNotIn('Denna brief gäller', tillagg)
                    self.assertNotIn('Zeus-noter', tillagg)
                    # Rolluppdrag får en egen avgränsning med leverans genom finish_task, övriga samma som förut.
                    traff = m.PROJEKTBUNDET_MAL.match(original_goal)
                    rolluppdrag = bool(traff and traff.group(3))
                    besked = m.ROLL_BESKED if rolluppdrag else m.PROJEKTBUNDET_BESKED
                    self.assertIn(besked.format(id=pid), tillagg)
                    if rolluppdrag:
                        self.assertIn('finish_task', tillagg)
                        self.assertIn('```json', tillagg)
                        self.assertNotIn('uppdragets verktyg', tillagg)
                        # Rollneutralt: ingen uppmaning att anta och ingen pm-specifik form eller ägargodkännande,
                        # så att QA:s och supportens egna regler för saknade uppgifter gäller.
                        for ord_ in ('antagande', 'en mening', 'ägaren'):
                            self.assertNotIn(ord_, tillagg)
                        # H5 F5: rollpaketet är inget styrkontrakt (247); texten säger vad det är.
                        self.assertNotIn('styrkontrakt', tillagg)
                        self.assertIn('Rollpaketet överst kommer från Zeus databas, med sin sha256', tillagg)
                    else:
                        self.assertNotIn(m.ROLL_BESKED.format(id=pid), tillagg)
                    for annat in {a, b, ide} - {pid}:
                        self.assertNotIn(annat, tillagg)
                else:
                    self.assertIn('=== ZEUS CONTEXT ===', tillagg)
                    self.assertIn('Arbeta endast med Zeus-noter i docs/cloud/.', tillagg)
                    self.assertNotIn('AVGRÄNSNING', tillagg)
                policy = w.agent.run_agent.call_args.kwargs['tool_policy']
                self.assertFalse(policy('write_file', {'path': 'docs/rad/x.md', 'content': 'x'})['success'])

    def test_cloud_refuses_disabled_switchboard_before_claim(self):
        worker, db = self.worker()
        db.rows['zeus_installningar'][-1]['varde'] = False
        with self.assertRaisesRegex(ValueError, 'exekverare.via_vaxel'):
            m.run_once(worker, db, self.root)
        self.assertFalse(worker.registered)
        self.assertFalse(any(table == 'agent_tasks' for table, *_ in db.calls))

    def test_cloud_reports_pinned_workflow_and_actual_checkout_even_with_empty_queue(self):
        worker, db = self.worker()
        worker.task = None
        with patch.dict(os.environ, {'GITHUB_SHA': 'b' * 40}):
            m.run_once(worker, db, self.root)
        self.assertEqual(db.rpcs, [('zeus_drift_rapportera', {
            'p_worker_id': 'cloud-id', 'p_onskad': 'b' * 40, 'p_faktisk': 'a' * 40,
            'p_migrationer': ['165_moln_exakt_filpolicy'], 'p_fel': None})])
        self.assertEqual(worker.statuses, [])
        self.assertEqual(worker.releases, ['cloud-id'])

    def test_cloud_report_failure_is_visible_without_leaking_error_or_blocking_cleanup(self):
        worker, db = self.worker()
        worker.task = None
        db.fail_report = True
        with patch.dict(os.environ, {'GITHUB_SHA': 'b' * 40}):
            m.run_once(worker, db, self.root)
        self.assertIn('cloud_drift_report_failed', [event[0] for event in worker.events])
        self.assertNotIn('SYNTHETIC-SECRET', repr(worker.events))
        self.assertEqual(worker.releases, ['cloud-id'])

    def test_cloud_does_not_invent_desired_commit_without_workflow_identity(self):
        worker, db = self.worker()
        worker.task = None
        with patch.dict(os.environ, {'GITHUB_SHA': ''}):
            m.run_once(worker, db, self.root)
        self.assertEqual(db.rpcs, [])
        self.assertIn('cloud_drift_report_failed', [event[0] for event in worker.events])

    def test_targeted_run_claims_only_the_exact_task_and_never_uses_queue_fallback(self):
        worker, db = self.worker()
        target = '11111111-2222-4333-8444-555555555555'
        db.rpc_rows['claim_specific_task_ws'] = [{
            'id': target, 'goal': 'Write a note', 'workspace_id': 'zeus-id',
        }]
        worker.claim_next_task = Mock(side_effect=AssertionError('queue fallback used'))
        with patch.dict(os.environ, {'GITHUB_SHA': 'b' * 40, 'ZEUS_TARGET_TASK_ID': target}):
            self.assertEqual(m.run_once(worker, db, self.root), 0)
        self.assertIn(('claim_specific_task_ws', {
            'p_worker_id': 'cloud-id', 'p_workspaces': ['zeus'], 'p_task_id': target,
        }), db.rpcs)
        self.assertEqual(worker.statuses[0], ('running', 'cloud-id'))

    def test_targeted_run_returns_nonzero_when_worker_records_failure(self):
        worker, db = self.worker()
        db.rows['agent_tasks'] = [{'id': 'task-id', 'status': 'failed'}]
        with patch.dict(os.environ, {'GITHUB_SHA': 'b' * 40}):
            self.assertEqual(m.run_once(worker, db, self.root), 1)
        self.assertIn('cloud_checkpoint_saved', [event[0] for event in worker.events])
        self.assertEqual(worker.releases, ['cloud-id'])

    def test_targeted_run_returns_nonzero_when_worker_parks_retryable_error(self):
        worker, db = self.worker()
        db.rows['agent_tasks'] = [{
            'id': 'task-id', 'status': 'pending',
            'error': 'växeln HTTP 500 internt_fel',
        }]
        with patch.dict(os.environ, {'GITHUB_SHA': 'b' * 40}):
            self.assertEqual(m.run_once(worker, db, self.root), 1)
        self.assertIn('cloud_checkpoint_saved', [event[0] for event in worker.events])
        self.assertEqual(worker.releases, ['cloud-id'])

    def test_targeted_run_stays_idle_when_the_exact_task_is_not_eligible(self):
        worker, db = self.worker()
        target = '11111111-2222-4333-8444-555555555555'
        db.rpc_rows['claim_specific_task_ws'] = []
        worker.claim_next_task = Mock(side_effect=AssertionError('queue fallback used'))
        with patch.dict(os.environ, {'GITHUB_SHA': 'b' * 40, 'ZEUS_TARGET_TASK_ID': target}):
            self.assertEqual(m.run_once(worker, db, self.root), 0)
        self.assertEqual(worker.statuses, [])
        self.assertIn('cloud_idle', [event[0] for event in worker.events])

    def test_targeted_run_rejects_invalid_identity_before_any_queue_claim(self):
        worker, db = self.worker()
        worker.claim_next_task = Mock(side_effect=AssertionError('queue fallback used'))
        with patch.dict(os.environ, {'GITHUB_SHA': 'b' * 40, 'ZEUS_TARGET_TASK_ID': 'not-a-uuid'}):
            with self.assertRaisesRegex(ValueError, 'targeted task identity'):
                m.run_once(worker, db, self.root)
        self.assertEqual(worker.statuses, [])
        self.assertEqual(worker.releases, ['cloud-id'])

    def test_separated_build_never_falls_back_when_target_identity_is_missing(self):
        worker, db = self.worker()
        worker.claim_next_task = Mock(side_effect=AssertionError('queue fallback used'))
        with patch.dict(os.environ, {
            'GITHUB_SHA': 'b' * 40, 'ZEUS_TARGET_TASK_ID': '',
            'ZEUS_BYGGE_UT': 'invalid-relative-path',
        }):
            with self.assertRaisesRegex(ValueError, 'requires a targeted task identity'):
                m.run_once(worker, db, self.root)
        self.assertEqual(worker.statuses, [])
        self.assertEqual(worker.releases, ['cloud-id'])

    def test_cloud_refuses_workspace_without_switchboard_before_claim(self):
        worker, db = self.worker()
        db.rows['zeus_workspaces'][0]['vaxel_pa'] = False
        with self.assertRaisesRegex(ValueError, 'vaxel_pa'):
            m.run_once(worker, db, self.root)
        self.assertFalse(worker.registered)

    def test_config_requires_only_supabase_and_rejects_provider_keys(self):
        clean = {'SUPABASE_URL': 'https://zxxxmxrhvhxpvgqebqhb.supabase.co',
                 'SUPABASE_SERVICE_ROLE_KEY': 'test-server-key',
                 'GITHUB_REPOSITORY': 'Carneteg/Project-Zeus',
                 'GITHUB_REF': 'refs/heads/main'}
        with patch.dict(os.environ, clean, clear=True):
            m.validate_config()
            os.environ['ANTHROPIC_API_KEY'] = 'must-not-be-in-cloud'
            with self.assertRaisesRegex(ValueError, 'Provider/model'):
                m.validate_config()

    def test_cloud_never_falls_back_if_switchboard_changes_mid_task(self):
        source = ast.parse((REPO / 'worker_v1_2.py').read_text())
        fn = next(x for x in source.body if isinstance(x, ast.FunctionDef) and x.name == 'make_vaxel_client')
        scope = {'os': os}
        exec(compile(ast.Module(body=[fn], type_ignores=[]), '<worker>', 'exec'), scope)
        db = DB()
        db.rows['zeus_installningar'][-1]['varde'] = False
        with patch.dict(os.environ, {'WORKER_NAME': 'zeus-cloud'}):
            with self.assertRaisesRegex(RuntimeError, 'direkt modellväg är spärrad'):
                scope['make_vaxel_client'](db, {'id': 'task-id', 'workspace_id': 'zeus-id', 'goal': 'idea'})

    def test_allowed_outputs(self):
        for p in ('docs/cloud/out/run.py', 'docs/cloud/notes/findings.md', 'docs/cloud/task.md'): self.assertTrue(m.permitted(p))

    def test_denied_paths(self):
        for p in ('/etc/passwd', 'products/../worker_v1_2.py', 'products/x/run.py', 'docs/research/notes.md', 'docs/cloud/out/.env', 'docs/cloud/out/api-secret.md', 'worker_v1_2.py', 'supabase/migrations/new.sql', 'products/a\\b.py', 'products/other/doc.md', m.CONTEXT_FILE):
            with self.subTest(p=p): self.assertFalse(m.permitted(p))

    def test_symlink_denied(self):
        (self.root / 'docs/cloud').mkdir(parents=True, exist_ok=True); (self.root / 'docs/cloud/out').symlink_to('/tmp', target_is_directory=True)
        with self.assertRaises(ValueError): m.safe_path(self.root, 'docs/cloud/out/test.md')

    def test_restore_new_output(self):
        m.restore(self.root, [self.row('hello')], file_limit=200_000); self.assertEqual((self.root / 'docs/cloud/out/result.md').read_text(), 'hello')

    def test_restore_matching_base(self):
        p = self.root / 'docs/cloud/out/result.md'; p.parent.mkdir(parents=True); p.write_text('old')
        m.restore(self.root, [self.row('new', m.digest(b'old'))], file_limit=200_000); self.assertEqual(p.read_text(), 'new')

    def test_conflict_skips_one_file_and_restores_others(self):
        p = self.root / 'docs/cloud/out/result.md'; p.parent.mkdir(parents=True); p.write_text('new main')
        events = []
        excluded = m.restore(self.root, [self.row('first', path='docs/cloud/first.md'), self.row('stale', m.digest(b'old'))], events.append, file_limit=200_000)
        self.assertEqual(p.read_text(), 'new main'); self.assertEqual((self.root / 'docs/cloud/first.md').read_text(), 'first')
        self.assertEqual(excluded, {self.row('')['path']}); self.assertEqual(len(events), 1)

    def test_corruption_is_detected_before_writing(self):
        row = self.row('hello'); row['content_sha'] = 'bad'
        with self.assertRaises(ValueError): m.restore(self.root, [self.row('first', path='docs/cloud/first.md'), row], file_limit=200_000)
        self.assertFalse((self.root / 'docs/cloud/first.md').exists())

    def test_env_secret_not_checkpointed(self):
        with patch.dict(os.environ, {'ANTHROPIC_API_KEY': 'private-value-123456789'}): self.assertTrue(m.contains_secret('value private-value-123456789'))

    def test_private_key_denied(self): self.assertTrue(m.contains_secret('-----BEGIN PRIVATE KEY-----'))

    def test_unchanged_large_tree_does_not_consume_checkpoint_budget(self):
        p = self.root / 'docs/cloud/out/large.html'; p.parent.mkdir(parents=True); p.write_bytes(b'x' * (5_000_000 + 1))
        before = m.snapshot(self.root)
        q = self.root / 'docs/cloud/new.md'; q.write_text('small')
        self.assertEqual(m.read_checkpoint(self.root, before, limits=(200_000,5_000_000)), {'docs/cloud/new.md': 'small'})

    def test_changed_large_file_fails_per_task(self):
        p = self.root / 'docs/cloud/big.md'; p.write_bytes(b'x' * (200_000 + 1))
        with self.assertRaises(ValueError): m.read_checkpoint(self.root, {}, limits=(200_000,5_000_000))

    def test_changed_files_only(self):
        p = self.root / 'docs/cloud/a.md'; p.write_text('old'); before = m.snapshot(self.root)
        p.write_text('new'); self.assertEqual(m.read_checkpoint(self.root, before, limits=(200_000,5_000_000)), {'docs/cloud/a.md': 'new'})

    def test_saved_history_has_no_global_5mb_limit(self):
        rows = [self.row('x' * 200_000, path=f'docs/cloud/{i:02}.md') for i in range(26)]
        m.restore(self.root, rows, file_limit=200_000); self.assertTrue((self.root / 'docs/cloud/25.md').exists())

    def test_curated_context_ignores_large_collaboration_and_other_projects(self):
        (self.root / 'docs/SAMARBETE.md').write_text('HISTORY' * 20000)
        (self.root / 'docs/LESSONS.md').write_text('OTHER-PROJECT-PRIVATE')
        sha, context = m.repo_context(self.root)
        self.assertLess(len(context), 8100); self.assertNotIn('HISTORY', context); self.assertNotIn('OTHER-PROJECT', context)

    def test_context_limit(self):
        (self.root / m.CONTEXT_FILE).write_text('x' * (m.MAX_CONTEXT + 1))
        with self.assertRaises(ValueError): m.repo_context(self.root)

    def test_read_policy_excludes_cross_project_docs_and_history(self):
        for path in ('products/other/file.md', 'docs/LESSONS.md', 'docs/SAMARBETE.md', '../outside.md'):
            self.assertFalse(m.tool_policy(self.root, 'read_file', {'path': path})['success'])
        self.assertIsNone(m.tool_policy(self.root, 'read_file', {'path': m.CONTEXT_FILE}))
        self.assertIsNone(m.tool_policy(self.root, 'read_file', {'path': 'contracts/providers.json'}))
        self.assertFalse(m.tool_policy(self.root, 'write_file', {'path': m.CONTEXT_FILE})['success'])
        self.assertFalse(m.tool_policy(self.root, 'run_shell', {'cmd': 'cat docs/LESSONS.md'})['success'])

    def test_main_cannot_register_or_claim_when_the_gate_is_closed(self):
        with patch.object(m, 'EXECUTION_APPROVED', False), \
             patch.dict(os.environ, {'ZEUS_CLOUD_APPROVED': '1', 'EXECUTION_APPROVED': 'true'}), \
             patch.object(m, 'validate_config') as config:
            self.assertEqual(m.main(), 0); config.assert_not_called()

    def test_the_gate_is_a_code_constant_only(self):
        src = Path(m.__file__).read_text(encoding='utf-8')
        self.assertIn('\nEXECUTION_APPROVED = True\n', src)
        self.assertNotRegex(src, r"environ[^\n]*EXECUTION_APPROVED|EXECUTION_APPROVED[^\n]*environ|getenv")

    def test_checkpoint_failure_preserves_completed_status_and_releases_lock(self):
        w, db = self.worker(); db.fail_save = True
        self.assertEqual(m.run_once(w, db, self.root), 0)
        self.assertEqual(w.statuses, [('running', 'cloud-id'), ('completed', 'cloud-id')]); self.assertEqual(w.releases, ['cloud-id'])
        event = next(x for x in w.events if x[0] == 'cloud_checkpoint_failed')
        self.assertTrue(event[1]['task_status_unchanged']); self.assertNotIn('SYNTHETIC-SECRET', str(event))

    def test_lost_lock_aborts_task_and_prevents_checkpoint(self):
        w, db = self.worker(); w.lose_lock = True
        m.run_once(w, db, self.root)
        self.assertEqual(w.statuses[-1][0], 'aborted'); self.assertEqual(w.releases, ['cloud-id'])
        self.assertFalse(any(c[1] == 'upsert' for c in db.calls))

    def test_one_transient_cloud_abort_read_is_confirmed_after_a_pause(self):
        w, db = self.worker()
        w.worker_enabled = Mock(side_effect=[True, RuntimeError('transient'), True])
        with patch.object(m.time, 'sleep') as sleep:
            self.assertEqual(m.run_once(w, db, self.root), 0)
        self.assertEqual(w.statuses[-1][0], 'completed')
        self.assertEqual(w.worker_enabled.call_count, 3)
        sleep.assert_called_once_with(m.ABORT_READ_BACKOFF_S[0])

    def test_two_dropped_connections_in_a_row_do_not_cancel_the_task(self):
        # 2026-10-30: a council expert and the judge were cancelled because the
        # immediate re-read hit the same dropped connection.
        w, db = self.worker()
        w.worker_enabled = Mock(side_effect=[
            True, RuntimeError('Server disconnected'), RuntimeError('Server disconnected'), True
        ])
        with patch.object(m.time, 'sleep') as sleep:
            self.assertEqual(m.run_once(w, db, self.root), 0)
        self.assertEqual(w.statuses[-1][0], 'completed')
        self.assertEqual([c.args[0] for c in sleep.call_args_list], list(m.ABORT_READ_BACKOFF_S))

    def test_three_cloud_abort_read_errors_stop_with_a_safe_reason(self):
        w, db = self.worker()
        seen = {}
        def agent_run(goal, **kw):
            seen['stopped'] = kw['abort_check']()
            seen['reason'] = kw['abort_check'].last_reason
            return {'status': 'aborted' if seen['stopped'] else 'completed'}
        w.agent.run_agent = agent_run
        w.worker_enabled = Mock(side_effect=[
            True, RuntimeError('SYNTHETIC-SECRET-ONE'), RuntimeError('SYNTHETIC-SECRET-TWO'),
            RuntimeError('SYNTHETIC-SECRET-THREE')
        ])
        with patch.object(m.time, 'sleep'):
            self.assertEqual(m.run_once(w, db, self.root), 0)
        self.assertTrue(seen['stopped'])
        self.assertEqual(seen['reason'],
                         'molnets avbrottskontroll misslyckades 3 gånger i rad (RuntimeError)')
        self.assertNotIn('SYNTHETIC-SECRET', seen['reason'])
        self.assertEqual(w.statuses[-1][0], 'aborted')

    def test_lock_lost_during_the_pause_stops_the_task(self):
        w, db = self.worker()
        w.worker_enabled = Mock(side_effect=[True, RuntimeError('Server disconnected'), True])
        seen = {}
        def agent_run(goal, **kw):
            seen['stopped'] = kw['abort_check']()
            seen['reason'] = kw['abort_check'].last_reason
            return {'status': 'aborted' if seen['stopped'] else 'completed'}
        w.agent.run_agent = agent_run
        with patch.object(m.time, 'sleep', side_effect=lambda s: w._lock_lost.set()):
            m.run_once(w, db, self.root)
        self.assertTrue(seen['stopped'])
        self.assertEqual(seen['reason'], 'exekverarlåset förlorades')
        self.assertEqual(w.worker_enabled.call_count, 2)

    def test_deadline_passed_during_the_pause_stops_the_task(self):
        w, db = self.worker()
        w.worker_enabled = Mock(side_effect=[True, RuntimeError('Server disconnected'), True])
        clock = [0.0]
        seen = {}
        def agent_run(goal, **kw):
            seen['stopped'] = kw['abort_check']()
            seen['reason'] = kw['abort_check'].last_reason
            return {'status': 'aborted' if seen['stopped'] else 'completed'}
        w.agent.run_agent = agent_run
        def sleep(s):
            clock[0] += m.TEXT_DEADLINE_S
        with patch.object(m.time, 'monotonic', side_effect=lambda: clock[0]), \
             patch.object(m.time, 'sleep', side_effect=sleep):
            m.run_once(w, db, self.root)
        self.assertTrue(seen['stopped'])
        self.assertEqual(seen['reason'], 'molnkörningens tidsgräns nåddes')

    def test_a_real_stop_is_not_delayed_by_the_retry(self):
        w, db = self.worker()
        w.worker_enabled = Mock(side_effect=[True, False])
        seen = {}
        def agent_run(goal, **kw):
            seen['stopped'] = kw['abort_check']()
            seen['reason'] = kw['abort_check'].last_reason
            return {'status': 'aborted' if seen['stopped'] else 'completed'}
        w.agent.run_agent = agent_run
        with patch.object(m.time, 'sleep') as sleep:
            m.run_once(w, db, self.root)
        self.assertTrue(seen['stopped'])
        self.assertEqual(seen['reason'], 'workern eller nödstoppet är avstängt')
        sleep.assert_not_called()

    def test_worker_abort_read_error_is_retried_before_another_step(self):
        self._worker_abort_reads([True, True, False], 'completed')

    def test_worker_abort_read_error_three_times_stops(self):
        self._worker_abort_reads([True, True, True], 'aborted')

    def _worker_abort_reads(self, checks, expected):
        w, db = self.worker()
        def run_task(c, wid, task, timeout, runner=None):
            def original_abort():
                stopped = checks.pop(0)
                original_abort.last_reason = (
                    'avbrottskontrollen misslyckades: RuntimeError: transient'
                    if stopped else None
                )
                return stopped
            original_abort.last_reason = None
            w.statuses.append(('running', wid))
            result = runner(task['goal'], abort_check=original_abort)
            w.statuses.append((result['status'], wid))
        w.run_task = run_task
        with patch.object(m.time, 'sleep'):
            self.assertEqual(m.run_once(w, db, self.root), 0)
        self.assertEqual(w.statuses[-1][0], expected)

    def test_successful_claim_clears_old_lock_alarm(self):
        w, db = self.worker(); w._lock_lost.set(); m.run_once(w, db, self.root)
        self.assertEqual(w.statuses[-1][0], 'completed')

    def test_claim_collision_exits_zero_and_releases_lock(self):
        w, db = self.worker(); w.claim_error = RuntimeError('zeus_sp\u00e4rr: en annan exekverare h\u00e5ller l\u00e5set')
        self.assertEqual(m.run_once(w, db, self.root), 0); self.assertEqual(w.statuses, []); self.assertEqual(w.releases, ['cloud-id'])
        self.assertIn('cloud_blocked_other_executor', [x[0] for x in w.events])

    def test_active_pc_prevents_cloud_registration(self):
        w, db = self.worker(); db.rows['agent_workers'] = [{'name': 'tobias-pc-1', 'last_seen_at': m.datetime.now(m.timezone.utc).isoformat()}]
        self.assertEqual(m.run_once(w, db, self.root), 0); self.assertFalse(w.registered); self.assertEqual(w.statuses, [])

    def test_idle_and_disabled_paths_release_lock(self):
        for disabled in (False, True):
            w, db = self.worker(); w.task = None
            if disabled: w.worker_enabled = lambda *a: False
            self.assertEqual(m.run_once(w, db, self.root), 0); self.assertEqual(w.releases, ['cloud-id'])

    def test_adapter_exception_releases_without_status_rewrite(self):
        w, db = self.worker(); w.run_error = RuntimeError('failure')
        with self.assertRaises(RuntimeError): m.run_once(w, db, self.root)
        self.assertEqual(w.releases, ['cloud-id']); self.assertEqual(w.statuses, [('running', 'cloud-id')])

    def test_restore_error_and_foreign_workspace_release_lock(self):
        for foreign in (False, True):
            w, db = self.worker()
            if foreign: w.task['workspace_id'] = 'other'
            else: db.rows['zeus_cloud_files'] = [self.row('secret', path='products/other/result.md')]
            with self.assertRaises(ValueError): m.run_once(w, db, self.root)
            self.assertEqual(w.releases, ['cloud-id']); self.assertEqual(w.statuses, [])

    def test_conflict_logged_and_not_overwritten_in_new_checkpoint(self):
        w, db = self.worker(); p = self.root / 'docs/cloud/out/result.md'; p.parent.mkdir(parents=True); p.write_text('main wins')
        db.rows['zeus_cloud_files'] = [self.row('checkpoint', m.digest(b'old'))]
        m.run_once(w, db, self.root)
        self.assertIn('cloud_checkpoint_conflict', [x[0] for x in w.events]); self.assertEqual(p.read_text(), 'main wins'); self.assertTrue(any(c[0]=='zeus_cloud_files' and c[1]=='update' and c[2].get('konflikt_at') for c in db.calls))
        rows = next(c[2] for c in db.calls if c[1] == 'upsert'); self.assertEqual([r['path'] for r in rows], ['docs/cloud/task-result.md'])

    def test_no_global_agent_monkeypatch(self):
        w, db = self.worker(); original = w.agent.run_agent; m.run_once(w, db, self.root)
        self.assertEqual(w.agent.run_agent, original); self.assertLess(len(w.seen_goals[0]), 8200)

    def test_stop_before_release_and_stale_worker_cleanup(self):
        w, db = self.worker(); m.run_once(w, db, self.root)
        w.thread.join.assert_called_once(); self.assertTrue(w.stop.is_set())
        self.assertTrue(any(c[2] == {'last_seen_at': '1970-01-01T00:00:00+00:00'} for c in db.calls))

    def test_checkpoint_pagination(self):
        db = DB(); db.rows['zeus_cloud_files'] = [{'path': f'docs/cloud/{i:04}.md'} for i in range(205)]
        self.assertEqual(len(m.saved_checkpoints(db)), 205)


    def test_checkpoint_limits_follow_database_settings(self):
        db=DB();db.rows['zeus_installningar'][0]['varde']=1;db.rows['zeus_installningar'][1]['varde']=2
        self.assertEqual(m.checkpoint_limits(db),(1000,2000))
        p=self.root/'docs/cloud/limit.md';p.write_text('x'*1001)
        with self.assertRaises(ValueError):m.read_checkpoint(self.root,{},limits=m.checkpoint_limits(db))

    def test_missing_checkpoint_settings_block_before_claim(self):
        w,db=self.worker();db.rows['zeus_installningar']=[{'nyckel':'exekverare.via_vaxel','varde':True}]
        with self.assertRaisesRegex(ValueError, 'checkpoint settings'):m.run_once(w,db,self.root)
        self.assertEqual(w.statuses,[]);self.assertEqual(w.releases,['cloud-id']);self.assertFalse(any(c[0]=='zeus_cloud_files' for c in db.calls))

    def test_marked_conflict_waits_for_owner_even_if_base_matches(self):
        p=self.root/'docs/cloud/out/result.md';p.parent.mkdir(parents=True);p.write_text('base')
        row=self.row('saved',m.digest(b'base'));row['konflikt_at']='2026-10-12'
        excluded=m.restore(self.root,[row],file_limit=200_000)
        self.assertEqual(excluded,{row['path']});self.assertEqual(p.read_text(),'base')

    def test_heartbeat_uses_042_and_stops_on_lock_loss(self):
        source = ast.parse((REPO / 'worker_v1_2.py').read_text())
        functions = [x for x in source.body if isinstance(x, ast.FunctionDef) and x.name in ('heartbeat_lock', 'start_heartbeat_thread', 'release_lock', 'make_abort_check')]
        calls, lost = [], threading.Event()
        class RpcClient:
            def rpc(self, name, args):
                calls.append(name); return types.SimpleNamespace(execute=lambda: types.SimpleNamespace(data=False))
        scope = {'threading': threading, 'os': os, 'time': time, '_lock_lost': lost, 'HEARTBEAT_SECONDS': .01, 'create_client': lambda *a: RpcClient(), 'worker_enabled': lambda *a: True, 'read_task_status': lambda *a: 'running'}
        exec(compile(ast.Module(body=functions, type_ignores=[]), '<worker>', 'exec'), scope)
        stop = threading.Event(); thread = scope['start_heartbeat_thread']('wid', stop_event=stop); thread.join(timeout=1)
        self.assertFalse(thread.is_alive()); self.assertTrue(lost.is_set()); self.assertTrue(scope['make_abort_check'](None, 'wid', 'tid')())
        scope['release_lock'](RpcClient(), 'wid'); self.assertEqual(calls, ['zeus_exekverare_hjartslag', 'zeus_exekverare_las_slapp'])

    def test_cloud_heartbeat_recovers_once_but_two_errors_fail_closed(self):
        source = ast.parse((REPO / 'worker_v1_2.py').read_text())
        functions = [x for x in source.body if isinstance(x, ast.FunctionDef)
                     and x.name in ('heartbeat_lock', 'start_heartbeat_thread')]
        stop, lost, calls = threading.Event(), threading.Event(), []

        class FlakyClient:
            def rpc(self, name, args):
                def execute():
                    calls.append(name)
                    if len(calls) == 1:
                        raise RuntimeError('transient')
                    stop.set()
                    return types.SimpleNamespace(data=True)
                return types.SimpleNamespace(execute=execute)

        scope = {'threading': threading, 'os': os, '_lock_lost': lost,
                 'HEARTBEAT_SECONDS': .01, 'create_client': lambda *a: FlakyClient()}
        exec(compile(ast.Module(body=functions, type_ignores=[]), '<worker>', 'exec'), scope)
        thread = scope['start_heartbeat_thread']('wid', stop_event=stop)
        thread.join(timeout=1)
        self.assertFalse(thread.is_alive())
        self.assertFalse(lost.is_set())
        self.assertEqual(calls, ['zeus_exekverare_hjartslag'] * 2)

        stop, lost, calls = threading.Event(), threading.Event(), []
        class BrokenClient:
            def rpc(self, name, args):
                calls.append(name)
                return types.SimpleNamespace(execute=lambda: (_ for _ in ()).throw(RuntimeError('down')))

        scope = {'threading': threading, 'os': os, '_lock_lost': lost,
                 'HEARTBEAT_SECONDS': .01, 'create_client': lambda *a: BrokenClient()}
        exec(compile(ast.Module(body=functions, type_ignores=[]), '<worker>', 'exec'), scope)
        thread = scope['start_heartbeat_thread']('wid', stop_event=stop)
        thread.join(timeout=1)
        self.assertFalse(thread.is_alive())
        self.assertTrue(lost.is_set())
        self.assertEqual(calls, ['zeus_exekverare_hjartslag'] * 2)

    def test_real_worker_status_is_fenced_for_injected_runner(self):
        source = ast.parse((REPO / 'worker_v1_2.py').read_text())
        fn = next(x for x in source.body if isinstance(x, ast.FunctionDef) and x.name == 'run_task')
        statuses = []
        scope = {'time': time, 'os': os, 'STALE_PLACEHOLDERS': [], 'REMOVED_TOOLS': [], 'BOARD_MODE_MARKER': '[BOARD]', 'set_task_status': lambda c, tid, f, owner=None: statuses.append((f['status'], owner)), 'now_iso': lambda: 'now', 'log_db_event': lambda *a, **kw: None, 'usage_fields': lambda *a: {}, 'make_approval_handler': lambda *a: None, 'make_abort_check': lambda *a: lambda: False, 'make_nudge_reader': lambda *a: None, 'make_board_ops': lambda *a: None, 'IDEA_SCOUT_MARKER': '[IDÉBEVAKNING]', 'IDEA_UNDERLAG_MARKER': '[IDÉUNDERLAG]', 'SYSTEMKARTA_MARKER': '[SYSTEMKARTA]', 'make_systemkarta_ops': lambda *a: None, 'FORDELNING_MARKER': '[FORDELNING]', 'FORDELNING_BESLUT_MARKER': '[FORDELNING-BESLUT]', 'FORDELNING_UTFALL_MARKER': '[FORDELNING-UTFALL]', 'make_fordelning_beslut_ops': lambda *a: None, 'make_fordelning_ops': lambda *a: None, 'make_idea_ops': lambda *a: None, 'UTSKICK_MARKER': '[UTSKICK]', 'make_utskick_ops': lambda *a: None, 'make_vaxel_client': lambda *a: None, 'make_text_policy': lambda root: None, 'Path': Path, '__file__': __file__, 'vaxel_usage': lambda f, v: f, 'sync_reports': lambda *a: None, 'logga_baslinje_provning': lambda *a, **kw: None, 'agent': types.SimpleNamespace(run_agent=lambda *a, **kw: self.fail('Global runner used'), _goal_for_stdout=lambda goal: goal)}
        scope['PROJEKTLEDARE_KRITISKT_HUVUD'] = types.SimpleNamespace(match=lambda goal: None)
        # 228: run_task nekar intern kod med INTERN_KOD_NEJ; konstanten följer med från arbetarens källa.
        hinder = [x for x in source.body
                  if isinstance(x, ast.Assign) and any(getattr(t, 'id', '') == 'INTERN_KOD_NEJ' for t in x.targets)]
        self.assertEqual(len(hinder), 1)
        exec(compile(ast.Module(body=hinder + [fn], type_ignores=[]), '<worker>', 'exec'), scope)
        scope['run_task'](None, 'wid', {'id': 'tid', 'goal': 'work'}, 180, runner=lambda *a, **kw: {'status': 'completed', 'summary': 'done'})
        self.assertEqual(statuses, [('running', 'wid'), ('completed', 'wid')])


class CloudBuildMode(unittest.TestCase):
    """Byggen i molnet: workern äger arbetskopian, testerna, commit och push."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def test_task_mode(self):
        self.assertEqual(m.task_mode({'bygg_godkannande_id': 'g'}, 'zeus'), 'bygge')
        self.assertEqual(m.task_mode({'projekt_id': 'p'}, 'projekt'), 'bygge')
        self.assertEqual(m.task_mode({'projekt_id': 'p', 'rad_id': 'r'}, 'projekt'), 'projekt_text')
        self.assertEqual(m.task_mode({'bygg_godkannande_id': 'g', 'rad_id': 'r'}, 'zeus'), 'rad_text')
        self.assertEqual(m.task_mode({}, 'projekt'), 'projekt_text')
        self.assertEqual(m.task_mode({}, 'zeus'), 'text')

    def test_build_never_gets_a_shell_and_follows_the_worktree_policy(self):
        seen = []
        def worktree(name, args):
            seen.append(name)
            return None if str(args.get('path', '')).startswith('ok/') else {'success': False, 'message': 'B8'}
        policy = m.task_tool_policy(self.root, 'bygge', worktree)
        self.assertFalse(policy('run_shell', {'cmd': 'git push'})['success'])
        self.assertIsNone(policy('write_file', {'path': 'ok/app.py'}))
        self.assertFalse(policy('write_file', {'path': '../../Project-Zeus/.git/config'})['success'])
        self.assertNotIn('run_shell', seen, 'the shell is refused before the worker policy')

    def test_build_without_a_worktree_policy_touches_no_files(self):
        policy = m.task_tool_policy(self.root, 'bygge', None)
        self.assertFalse(policy('read_file', {'path': 'a.py'})['success'])
        self.assertFalse(policy('write_file', {'path': 'a.py'})['success'])
        self.assertFalse(policy('run_shell', {'cmd': 'ls'})['success'])

    def test_project_text_task_writes_nothing_and_zeus_text_keeps_its_scope(self):
        policy = m.task_tool_policy(self.root, 'projekt_text', None)
        self.assertFalse(policy('write_file', {'path': 'docs/cloud/note.md'})['success'])
        self.assertFalse(policy('read_file', {'path': 'docs/LESSONS.md'})['success'])
        text = m.task_tool_policy(self.root, 'text', None)
        self.assertIsNone(text('write_file', {'path': 'docs/cloud/note.md'}))
        self.assertFalse(text('write_file', {'path': 'worker_v1_2.py'})['success'])

    def test_council_cloud_write_and_checkpoint_share_scope(self):
        folder = 'docs/rad/2026-10-26-21b7955e'
        def council(name, args):
            if name == 'write_file' and args.get('path') == folder + '/expert.md':
                p = self.root / args['path']
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(args['content'], encoding='utf-8')
                return {'success': True, 'path': args['path']}
            return {'success': False, 'message': 'Council path denied'}
        self.assertEqual(m.task_mode({'rad_id': 'r'}, 'zeus'), 'rad_text')
        policy = m.task_tool_policy(self.root, 'rad_text', council)
        before = m.snapshot(self.root)
        self.assertTrue(policy('write_file', {'path': folder + '/expert.md', 'content': 'ok'})['success'])
        self.assertEqual(m.read_checkpoint(self.root, before, limits=(1024, 1024))[folder + '/expert.md'], 'ok')
        denied = policy('write_file', {'path': 'docs/cloud/wrong.md', 'content': 'no'})
        self.assertFalse(denied['success'])
        self.assertTrue(denied['terminal'])
        self.assertFalse((self.root / 'docs/cloud/wrong.md').exists())

    def test_config_rejects_tokens_in_the_runtime_environment(self):
        clean = {'SUPABASE_URL': 'https://zxxxmxrhvhxpvgqebqhb.supabase.co',
                 'SUPABASE_SERVICE_ROLE_KEY': 'test-server-key',
                 'GITHUB_REPOSITORY': 'Carneteg/Project-Zeus', 'GITHUB_REF': 'refs/heads/main'}
        for name in ('ZEUS_PRODUKTER_TOKEN', 'GITHUB_TOKEN'):
            with patch.dict(os.environ, dict(clean, **{name: 'must-stay-out-of-runtime'}), clear=True):
                with self.assertRaises(ValueError):
                    m.validate_config()


class CloudBuildRun(unittest.TestCase):
    """run_once med ett bygge eller ett projektuppdrag."""
    setUp = RuntimeTests.setUp
    worker = RuntimeTests.worker

    def projekt_worker(self):
        w, db = self.worker()
        db.rows['zeus_workspaces'].append({'id': 'projekt-id', 'slug': 'projekt', 'status': 'aktiv', 'vaxel_pa': True})
        return w, db

    @patch.object(m, 'SPLIT_BUILD_READY', True)
    @patch.object(m, 'can_park', return_value=True)
    def test_project_task_is_claimed_only_with_its_repository(self, _park):
        w, db = self.projekt_worker()
        with patch.object(m, 'produkter_repo', return_value=None):
            self.assertEqual(m.run_once(w, db, self.root), 0)
        self.assertEqual(w.CLAIM_WORKSPACES, ['zeus'])
        w, db = self.projekt_worker()
        with patch.object(m, 'produkter_repo', return_value=self.root):
            self.assertEqual(m.run_once(w, db, self.root), 0)
        self.assertEqual(w.CLAIM_WORKSPACES, ['zeus', 'projekt'])

    @patch.object(m, 'SPLIT_BUILD_READY', True)
    @patch.object(m, 'can_park', return_value=True)
    def test_project_build_gets_no_zeus_context_and_the_build_deadline(self, _park):
        w, db = self.projekt_worker()
        w.task = {'id': 'task-id', 'goal': 'Bygg sajten', 'workspace_id': 'projekt-id', 'projekt_id': 'p1'}
        seen = {}
        def run_task(c, wid, task, timeout, runner=None):
            seen['policy'] = None
            def agent(goal, **kw):
                seen['goal'] = goal; seen['policy'] = kw['tool_policy']; seen['abort'] = kw['abort_check']
                return {'status': 'completed'}
            w.agent.run_agent = agent
            runner(task['goal'], abort_check=lambda: False, tool_policy=lambda n, a: None)
        w.run_task = run_task
        clock = [1000.0]
        with patch.object(m, 'produkter_repo', return_value=self.root), \
             patch.object(m.time, 'monotonic', side_effect=lambda: clock[0]):
            self.assertEqual(m.run_once(w, db, self.root), 0)
            clock[0] = 1000.0 + m.BUILD_DEADLINE_S - 1
            self.assertFalse(seen['abort']())
            clock[0] = 1000.0 + m.BUILD_DEADLINE_S + 1
            self.assertTrue(seen['abort']())
        self.assertEqual(seen['goal'], 'Bygg sajten')
        self.assertNotIn('ZEUS CONTEXT', seen['goal'])
        self.assertFalse(seen['policy']('run_shell', {'cmd': 'ls'})['success'])
        self.assertIsNone(seen['policy']('write_file', {'path': '/elsewhere/sajt/index.html'}),
                          'a build writes where its worktree policy allows, not under docs/cloud/')

    def test_a_build_handed_out_anyway_fails_before_any_model_call(self):
        w, db = self.worker()
        w.task = {'id': 'task-id', 'goal': 'Bygg', 'workspace_id': 'zeus-id', 'bygg_godkannande_id': 'g1'}
        w.set_status = []
        w.set_task_status = lambda c, tid, fields, owner=None: w.set_status.append((tid, fields, owner))
        self.assertEqual(m.run_once(w, db, self.root), 0)
        self.assertEqual(w.seen_goals, [], 'no model call')
        self.assertEqual(w.statuses, [], 'run_task never started')
        self.assertEqual(w.set_status[0][1]['status'], 'failed')
        self.assertIn('cloud_build_refused', [e[0] for e in w.events])

    @patch.object(m, 'SPLIT_BUILD_READY', True)
    @patch.object(m, 'can_park', return_value=True)
    def test_missing_frozen_path_policy_fails_before_any_model_call(self, _park):
        w, db = self.worker()
        w.task = {'id': 'task-id', 'goal': 'Bygg', 'workspace_id': 'zeus-id',
                  'bygg_godkannande_id': 'g1'}
        writes = []
        w.set_task_status = lambda c, tid, fields, owner=None: writes.append((tid, fields, owner))
        self.assertEqual(m.run_once(w, db, self.root), 1)
        self.assertEqual(w.seen_goals, [])
        self.assertEqual(w.statuses, [])
        self.assertEqual(writes[0][1]['status'], 'failed')
        event = next(e for e in w.events if e[0] == 'cloud_build_refused')
        self.assertEqual(event[1]['reason'], 'frozen_path_policy_unavailable')

    @patch.object(m, 'SPLIT_BUILD_READY', True)
    @patch.object(m, 'can_park', return_value=True)
    def test_zeus_build_keeps_the_zeus_context(self, _park):
        import leverans

        (self.root / m.CONTEXT_FILE).write_bytes((REPO / m.CONTEXT_FILE).read_bytes())
        w, db = self.worker()
        w.task = {'id': 'task-id', 'goal': 'Bygg funktionen', 'workspace_id': 'zeus-id', 'bygg_godkannande_id': 'g1'}
        db.rpc_rows['zeus_moln_zeus_sokvagar_for_uppdrag'] = {
            'task_id': 'task-id', 'godkannande_id': 'g1',
            'sokvagar': ['scripts/zeus_cloud_probe_20261027_v5.py',
                         'tests/test_zeus_cloud_probe_20261027_v5.py'],
        }
        def run_task(client, wid, task, timeout, runner):
            delivery = leverans.Leverans(self.root / 'repo', task['id'])
            runner(task['goal'], tool_policy=delivery.build_policy())

        w.run_task = run_task
        w.agent.run_agent = Mock(return_value={'status': 'completed'})
        self.assertEqual(m.run_once(w, db, self.root), 0)
        w.agent.run_agent.assert_called_once()
        goal = w.agent.run_agent.call_args.args[0]
        self.assertIn('KONTEXT.md är en skyddad brief', goal)
        self.assertIn('Bygguppdrag: skriv endast inom bygguppdragets tilldelade arbetskopia', goal)
        self.assertNotIn('Arbeta endast med Zeus-noter i docs/cloud/.', goal)
        policy = w.agent.run_agent.call_args.kwargs['tool_policy']
        for path in db.rpc_rows['zeus_moln_zeus_sokvagar_for_uppdrag']['sokvagar']:
            self.assertIsNone(policy('write_file', {'path': path}))
        self.assertFalse(policy('write_file', {'path': 'docs/cloud/note.md'})['success'])
        self.assertFalse(policy('write_file', {'path': 'scripts/other.py'})['success'])

    @patch.object(m, 'SPLIT_BUILD_READY', True)
    @patch.object(m, 'can_park', return_value=True)
    def test_a_cloud_build_parks_instead_of_testing_or_pushing(self, _park):
        """Step 3: during the build the worker's delivery is the parking, and
        the originals are back afterwards."""
        w, db = self.worker()
        w.task = {'id': 'task-id', 'goal': 'Bygg', 'workspace_id': 'zeus-id', 'bygg_godkannande_id': 'g1'}
        original_bygge, original_projekt = object(), object()
        w.leverera_bygge, w.leverera_projekt = original_bygge, original_projekt
        seen = {}
        def run_task(c, wid, task, timeout, runner=None):
            seen['bygge'], seen['projekt'] = w.leverera_bygge, w.leverera_projekt
        w.run_task = run_task
        target = '11111111-2222-4333-8444-555555555555'
        w.task = {**w.task, 'id': target}
        db.rpc_rows['claim_specific_task_ws'] = [w.task]
        db.rpc_rows['zeus_moln_zeus_sokvagar_for_uppdrag'] = {
            'task_id': target, 'godkannande_id': 'g1',
            'sokvagar': ['scripts/zeus_cloud_probe_20261027_v5.py',
                         'tests/test_zeus_cloud_probe_20261027_v5.py'],
        }
        with patch.object(m, 'build_output_dir', return_value=self.root / 'ut'), \
             patch.dict(os.environ, {'ZEUS_TARGET_TASK_ID': target}):
            self.assertEqual(m.run_once(w, db, self.root), 0)
        self.assertIs(seen['bygge'], seen['projekt'])
        self.assertIsNot(seen['bygge'], original_bygge)
        self.assertEqual(seen['bygge'].__qualname__.split('.')[-1], 'leverera_fn')
        self.assertIs(w.leverera_bygge, original_bygge)
        self.assertIs(w.leverera_projekt, original_projekt)

    def test_task_outside_the_cloud_workspaces_is_refused(self):
        w, db = self.projekt_worker()
        w.task = {'id': 'task-id', 'goal': 'x', 'workspace_id': 'projekt-id'}
        with patch.object(m, 'produkter_repo', return_value=None):
            with self.assertRaisesRegex(ValueError, 'outside the cloud workspaces'):
                m.run_once(w, db, self.root)


if __name__ == '__main__': unittest.main()


class CloudDependenciesAndCapabilities(unittest.TestCase):
    """Molngranskningen 2026-10-19, M1 och M3."""

    def test_capabilities_follow_installed_file_readers(self):
        with patch.object(m, 'can_park', return_value=False), patch.object(m, 'produkter_repo', return_value=None):
            with patch.object(m.importlib.util, 'find_spec', return_value=object()):
                self.assertIn('ide_underlag', m.cloud_capabilities())
            with patch.object(m.importlib.util, 'find_spec', return_value=None):
                self.assertNotIn('ide_underlag', m.cloud_capabilities())

    def test_task_deadlines_leave_checkpoint_margin_before_workflow_timeout(self):
        flow = (REPO / '.github' / 'workflows' / 'zeus-cloud-run.yml').read_text(encoding='utf-8')
        timeout = re.search(r'^\s*timeout-minutes:\s*(\d+)\s*$', flow, re.MULTILINE)
        self.assertIsNotNone(timeout)
        hard_stop_s = int(timeout.group(1)) * 60
        self.assertLessEqual(
            max(m.TEXT_DEADLINE_S, m.BUILD_DEADLINE_S) + m.WORKFLOW_CLEANUP_MARGIN_S,
            hard_stop_s,
        )

    def test_no_builds_or_projects_before_the_separated_build_path(self):
        src = Path(m.__file__).read_text(encoding='utf-8')
        self.assertNotRegex(src, r"environ[^\n]*SPLIT_BUILD_READY|SPLIT_BUILD_READY[^\n]*environ")
        with patch.object(m, 'SPLIT_BUILD_READY', False), \
             tempfile.TemporaryDirectory() as ut, \
             patch.dict(os.environ, {'ZEUS_BYGGE_UT': ut, 'GITHUB_RUN_ID': '1', 'GITHUB_RUN_ATTEMPT': '1'}), \
             patch.object(m, 'produkter_repo', return_value=Path('/x')):
            self.assertFalse(m.can_park(), 'everything else in place, still off')
            caps = m.cloud_capabilities()
            self.assertNotIn('bygge', caps); self.assertNotIn('projekt', caps)
            self.assertEqual(m.claim_workspaces(), ['zeus'])

    @patch.object(m, 'SPLIT_BUILD_READY', True)
    def test_builds_only_when_the_run_can_park_and_projects_only_with_their_repository(self):
        with patch.object(m, 'can_park', return_value=False), patch.object(m, 'produkter_repo', return_value=Path('/x')):
            caps = m.cloud_capabilities()
            self.assertNotIn('bygge', caps); self.assertNotIn('projekt', caps)
        with patch.object(m, 'can_park', return_value=True), patch.object(m, 'produkter_repo', return_value=None):
            caps = m.cloud_capabilities()
            self.assertIn('bygge', caps); self.assertNotIn('projekt', caps)
        with patch.object(m, 'can_park', return_value=True), patch.object(m, 'produkter_repo', return_value=Path('/x')):
            self.assertIn('projekt', m.cloud_capabilities())

    @patch.object(m, 'SPLIT_BUILD_READY', True)
    def test_can_park_needs_the_run_identity_and_an_output_dir_outside_the_checkout(self):
        with tempfile.TemporaryDirectory() as ut, tempfile.TemporaryDirectory() as root:
            ok = {'ZEUS_BYGGE_UT': ut, 'GITHUB_RUN_ID': '123', 'GITHUB_RUN_ATTEMPT': '1'}
            with patch.dict(os.environ, ok):
                self.assertTrue(m.can_park(Path(root)))
            for bad in ({'GITHUB_RUN_ID': ''}, {'GITHUB_RUN_ATTEMPT': '0'}, {'ZEUS_BYGGE_UT': ''},
                        {'ZEUS_BYGGE_UT': 'relativ'}, {'ZEUS_BYGGE_UT': str(Path(ut) / 'saknas')}):
                with patch.dict(os.environ, {**ok, **bad}):
                    self.assertFalse(m.can_park(Path(root)), bad)
            inside = Path(root) / 'ut'; inside.mkdir()
            with patch.dict(os.environ, {**ok, 'ZEUS_BYGGE_UT': str(inside)}):
                self.assertFalse(m.can_park(Path(root)), 'the artifact never lands inside the checkout')
        with patch.object(m, 'SPLIT_BUILD_READY', False), patch.dict(os.environ, {'GITHUB_RUN_ID': '1', 'GITHUB_RUN_ATTEMPT': '1'}):
            self.assertFalse(m.can_park())

    @patch.object(m, 'SPLIT_BUILD_READY', True)
    def test_produkter_repo_needs_a_git_clone(self):
        with tempfile.TemporaryDirectory() as tmp:
            with patch.dict(os.environ, {'ZEUS_PRODUKTER_REPO': tmp}), patch.object(m, 'can_park', return_value=True):
                self.assertIsNone(m.produkter_repo())
                self.assertEqual(m.claim_workspaces(), ['zeus'])
                (Path(tmp) / '.git').mkdir()
                self.assertEqual(m.produkter_repo(), Path(tmp))
                self.assertEqual(m.claim_workspaces(), ['zeus', 'projekt'])
        with patch.dict(os.environ, {'ZEUS_PRODUKTER_REPO': ''}):
            self.assertIsNone(m.produkter_repo())

    def test_cloud_requirements_are_pinned_with_hashes(self):
        text = (REPO / 'requirements-cloud.txt').read_text(encoding='utf-8')
        packages = [line.split('==')[0] for line in text.splitlines() if '==' in line and not line.startswith('#')]
        for name in ('supabase', 'anthropic', 'pypdf'):
            self.assertIn(name, packages)
        self.assertIn('playwright', packages, 'the visual check of a project build needs a browser')
        for line in text.splitlines():
            if '==' in line and not line.startswith('#'):
                self.assertRegex(line, r'^[a-z0-9_.-]+==[^ ]+ ', line)
        self.assertEqual(text.count('==') and len(packages), len(packages))
        blocks = [b for b in text.split('\n') if '==' in b]
        self.assertTrue(all('\\' in b for b in blocks), 'every package carries hashes')

    def test_run_workflow_installs_only_the_locked_list(self):
        flow = (REPO / '.github' / 'workflows' / 'zeus-cloud-run.yml').read_text(encoding='utf-8')
        self.assertIn('pip install --require-hashes --no-deps -r requirements-cloud.txt', flow)
        self.assertLess(flow.index('requirements-cloud.txt'), flow.index('python cloud/v172_dispatch.py\n'))


