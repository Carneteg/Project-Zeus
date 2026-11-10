import unittest
from unittest import mock
from types import SimpleNamespace
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_board_os import agent


GOAL = '[TEXTLÄGE] [PROJEKTANALYS 11111111-1111-4111-8111-111111111111] omgång 1 mall 3'


class BaselineRequest(unittest.TestCase):
    def request(self, goal):
        client = mock.Mock()
        client.messages.create.side_effect = RuntimeError('request captured')
        with mock.patch.object(agent, '_model_client', return_value=client):
            with self.assertRaisesRegex(RuntimeError, 'request captured'):
                agent.ask_agent(goal, [], {})
        return client.messages.create.call_args.kwargs

    def test_baseline_must_submit_report_instead_of_an_unsaved_text_answer(self):
        request = self.request(GOAL)
        self.assertEqual(request['tool_choice'], {
            'type': 'auto', 'disable_parallel_tool_use': True})
        self.assertEqual([t['name'] for t in request['tools']], ['finish_task'])
        text = '\n'.join(b['text'] for b in request['system'])
        self.assertIn('12 000 tecken', text)
        self.assertIn('ägarens utvecklingsdokument', text)
        self.assertEqual(request['max_tokens'], 16000)

    def test_baseline_without_tool_stops_after_one_call(self):
        for content in ([], [SimpleNamespace(type='text', text='unsaved report')]):
            with self.subTest(content=content), \
                 mock.patch.object(agent, 'ask_agent', return_value=SimpleNamespace(
                     content=content, stop_reason='end_turn')) as ask, \
                 mock.patch.object(agent, 'execute_tool') as execute, \
                 mock.patch.object(agent, 'verify_completion') as verify:
                outcome = agent._run_agent(GOAL)
                self.assertEqual(outcome['status'], 'stopped')
                self.assertIn('finish_task', outcome['summary'])
                self.assertEqual(ask.call_count, 1)
                if content:
                    self.assertIn('unsaved report', outcome['summary'])
                    self.assertIn('inte godkänd rapport', outcome['summary'])
                execute.assert_not_called()
                verify.assert_not_called()

    def test_unsaved_diagnostic_text_is_bounded(self):
        text = 'x' * 20000 + 'END_MARKER'
        with mock.patch.object(agent, 'ask_agent', return_value=SimpleNamespace(
                content=[SimpleNamespace(type='text', text=text)], stop_reason='end_turn')):
            outcome = agent._run_agent(GOAL)
        self.assertEqual(outcome['status'], 'stopped')
        self.assertIn('x' * 12000, outcome['summary'])
        self.assertNotIn('END_MARKER', outcome['summary'])
        self.assertLess(len(outcome['summary']), 12300)

    def test_finish_task_still_requires_completion_verification(self):
        report = '{"report": "synthetic"}'
        response = SimpleNamespace(stop_reason='tool_use', content=[SimpleNamespace(
            type='tool_use', name='finish_task', input={'summary': report})])
        with mock.patch.object(agent, 'ask_agent', return_value=response) as ask, \
             mock.patch.object(agent, 'verify_completion', return_value={'verified': True}) as verify:
            outcome = agent._run_agent(GOAL)
        self.assertEqual(outcome['status'], 'completed')
        self.assertEqual(outcome['summary'], report)
        self.assertEqual(ask.call_count, 1)
        verify.assert_called_once()
        self.assertEqual(verify.call_args.args[:2], (GOAL, report))

    def test_truncated_baseline_is_still_rejected_before_completion(self):
        with mock.patch.object(agent, 'ask_agent', return_value=SimpleNamespace(
                content=[], stop_reason='max_tokens')) as ask, \
             mock.patch.object(agent, 'verify_completion') as verify:
            outcome = agent._run_agent(GOAL)
        self.assertEqual(outcome['status'], 'max_tokens')
        self.assertEqual(ask.call_count, 1)
        verify.assert_not_called()

    def test_embedded_marker_does_not_change_other_tasks(self):
        for goal in ('Läs denna logg: ' + GOAL, '[TEXTLÄGE] [BYGGPLAN x]',
                     '[TEXTLÄGE] [PROJEKTANALYS fel]'):
            with self.subTest(goal=goal):
                request = self.request(goal)
                self.assertEqual(request['tool_choice']['type'], 'auto')
                self.assertEqual(len(request['tools']), len(agent.TOOLS))


if __name__ == '__main__':
    unittest.main()
