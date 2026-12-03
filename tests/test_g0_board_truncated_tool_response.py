"""Replay #1286's two response shapes on the historical full Board brief, offline."""
import contextlib
import io
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

import cloud_runtime
from tests import test_vaxel_klient as suite


ROOT = Path(__file__).resolve().parents[1]
FOLDER = 'docs/rad/test-vatten'
REPORT = f'{FOLDER}/the-board.md'


def historical_board_task(db):
    # Pin the historical role instead of binding this regression to tomorrow's catalogue entry.
    migration = ROOT / 'supabase/migrations/073_ideer_och_mandat.sql'
    _, role_text, _ = migration.read_text(encoding='utf-8').split('$skill_the_board$')
    board = next(s for s in db.rows['zeus_rad_skills'] if s['id'] == 'the-board')
    board.update(text=role_text, sha=sha256(role_text.encode()).hexdigest())
    council = next(r for r in db.rows['zeus_rad'] if r.get('ide_id'))
    council.update(mapp=FOLDER, fraga='IDÉ ATT BEDÖMA: Vattenstånd för tre badplatser.')
    task = {'id': suite.TASK, 'workspace_id': suite.WS, 'goal': '[RÅD-BOARD] Vattenstånd',
            'rad_id': council['id'], 'rad_skill': 'the-board', 'rad_roll': 'board', 'budget_sek': 10,
            'status': 'claimed', 'claimed_by': 'w1'}
    db.rows['agent_workers'] = [{'id': 'w1', 'enabled': True}]
    db.rows['zeus_installningar'] = [{'nyckel': 'exekverare.via_vaxel', 'varde': True}]
    db.rows['agent_tasks'] = [task, {'rad_id': council['id'], 'rad_skill': 'butik', 'rad_roll': 'expert',
                                    'status': 'completed', 'result': 'Källan behöver kontrolleras.'},
                             {'rad_id': council['id'], 'rad_roll': 'domare', 'status': 'completed',
                              'result': 'VÄNTA tills källan är bekräftad.'}]
    return task, role_text


def translated_responses():
    # The incident recorded one tool block and no text on each step. Tool name and fragments are fixtures.
    replies = []
    for step, input_tokens in enumerate((12112, 12160), start=1):
        fragment = f'{{"path":"{REPORT}","content":"OFULLSTÄNDIGT-{step}'
        tool = {'id': f'call_test_{step}', 'type': 'function',
                'function': {'name': 'write_file', 'arguments': fragment}}
        replies.append({'model': 'gpt-6-luna',
                        'choices': [{'finish_reason': 'length', 'message': {'content': None, 'tool_calls': [tool]}}],
                        'usage': {'prompt_tokens': input_tokens, 'completion_tokens': 4000}})
    # Feed native provider responses through the same pure adapter used by the Edge Function.
    js = """
        import {readFileSync} from 'node:fs';
        import {fromOpenAIChat} from './supabase/functions/vaxel/core.ts';
        const replies = JSON.parse(readFileSync(0, 'utf8'));
        console.log(JSON.stringify(replies.map(fromOpenAIChat)));
    """
    output = subprocess.run(['node', '--experimental-strip-types', '--input-type=module', '-e', js],
                            cwd=ROOT, input=json.dumps(replies), text=True, capture_output=True,
                            timeout=15, check=True)
    return json.loads(output.stdout)


class BoardToolTruncation(unittest.TestCase):
    def test_two_clipped_calls_on_the_full_meeting_stop_without_a_memo(self):
        worker_fixture = suite.Verifieringsforsok()
        worker_fixture.setUp()
        self.addCleanup(worker_fixture.tearDown)
        task, role_text = historical_board_task(worker_fixture.db)
        self.assertEqual(sha256(role_text.encode()).hexdigest(),
                         'e135f728fef828af873079f92ef0e7c7c47a7ff6fff96cddacf2b63f90c52a4d')
        transport = suite.AgentLoop()
        transport.setUp()
        self.addCleanup(transport.tearDown)
        transport.replies = translated_responses()
        self.assertEqual([(r['usage']['input_tokens'], r['usage']['output_tokens']) for r in transport.replies],
                         [(12112, 4000), (12160, 4000)])
        events = []

        def record(db, kind, payload, **identity):
            events.append((kind, payload))

        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            root = Path(folder)
            before = cloud_runtime.snapshot(root)
            policy = mock.Mock(wraps=suite.worker.make_rad_tool_policy(root, FOLDER))
            with mock.patch.object(suite.worker, 'make_rad_tool_policy', return_value=policy), \
                 mock.patch.object(suite.worker, 'log_db_event', side_effect=record), \
                 mock.patch.object(suite.agent, 'verify_completion') as verify, \
                 mock.patch.object(suite.agent, 'execute_tool') as execute:
                suite.worker.run_task(worker_fixture.db, 'w1', task, timeout_seconds=5)
            self.assertEqual(cloud_runtime.read_checkpoint(root, before, limits=(65536, 65536)), {})
            self.assertFalse((root / REPORT).exists())
            policy.assert_not_called()
            execute.assert_not_called()
            verify.assert_not_called()

        self.assertEqual(task['status'], 'failed', task.get('result'))
        self.assertIn('max_tokens', task['result'])
        self.assertEqual([r['trace_id'] for r in transport.sent], [f'{suite.TASK}:1', f'{suite.TASK}:2'])
        for sent in transport.sent:
            self.assertEqual(sent['task_id'], suite.TASK)
            self.assertEqual(sent['request']['max_tokens'], 4000)
            prompt = sent['request']['messages'][0]['content'][0]['text']
            self.assertIn(role_text, prompt)
            self.assertIn(REPORT, prompt)
            self.assertIn(suite.worker.IDE_SIGNAL_REGEL, prompt)
        self.assertEqual([v for k, v in events if k == 'agent_board_truncation_retry'], [{'step': 1, 'next_step': 2}])
        clips = [v for k, v in events if k == 'agent_max_tokens']
        self.assertEqual([v['step'] for v in clips], [1, 2])
        for clip in clips:
            self.assertEqual(clip['text_chars'], 0)
            self.assertEqual(clip['response_blocks'], {'text': 0, 'tool_use': 1, 'thinking': 0,
                                                       'redacted_thinking': 0, 'other': 0})
        self.assertNotIn('OFULLSTÄNDIGT-', str((events, transport.sent, task)))
