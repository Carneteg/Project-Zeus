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

    def test_baseline_returns_structured_report_without_tools(self):
        # Inga verktyg och inget tool_choice: tvingat verktyg ger 400 på Sonnet 5.5/Opus 5.5, och med
        # auto svarade Sonnet 5.5 med rapporten som text. Rapporten kommer som strukturerad utdata.
        request = self.request(GOAL)
        self.assertNotIn('tools', request)
        self.assertNotIn('tool_choice', request)
        self.assertEqual(request['output_config']['format'], agent.BASELINE_FORMAT)
        self.assertEqual(agent.BASELINE_FORMAT['schema']['required'], ['summary'])
        self.assertFalse(agent.BASELINE_FORMAT['schema']['additionalProperties'])
        text = '\n'.join(b['text'] for b in request['system'])
        self.assertIn('12 000 tecken', text)
        self.assertIn('ägarens utvecklingsdokument', text)
        self.assertEqual(request['max_tokens'], 16000)

    def test_baseline_prompt_states_the_database_gate_rules(self):
        # Utredningen 2026-11-17: ett citat på 19 tecken, en överskjutande } och adminsidans citat ur fel fil
        # nekas av zeus_baslinje_kontroll (319). Tillägget säger reglerna uttryckligen.
        text = '\n'.join(b['text'] for b in self.request(GOAL)['system'])
        self.assertIn('ordagrant citat på 20–150 tecken', text)
        self.assertNotIn('kort ordagrant citat', text)
        self.assertIn('exakt tre toppnycklar, rapport, framtid och gap', text)
        self.assertIn('admin_sida citeras ur en fil i sina sokvagar', text)
        other = '\n'.join(b['text'] for b in self.request('ordinary task')['system'])
        self.assertNotIn('toppnycklar', other)

    def test_baseline_defaults_to_low_effort_without_changing_caps(self):
        with mock.patch.object(agent, '_output_config', return_value=None):
            req = self.request(GOAL)
        self.assertEqual(req['output_config'], {'effort': 'low', 'format': agent.BASELINE_FORMAT})
        self.assertEqual(req['max_tokens'], 16000)

    def test_explicit_effort_is_preserved_and_other_tasks_are_unchanged(self):
        with mock.patch.object(agent, '_output_config', return_value={'effort': 'high'}):
            self.assertEqual(self.request(GOAL)['output_config'], {'effort': 'high', 'format': agent.BASELINE_FORMAT})
        with mock.patch.object(agent, '_output_config', return_value=None):
            self.assertNotIn('output_config', self.request('ordinary task'))

    def test_baseline_verifier_uses_same_effort_without_relaxing_verdict(self):
        for goal, configured, expected in ((GOAL, None, {'effort': 'low'}),
                (GOAL, {'effort': 'high'}, {'effort': 'high'}), ('ordinary task', None, None)):
            for verdict, accepted in (('VERIFIED', True), ('FAILED: missing citation', False)):
                with self.subTest(goal=goal, configured=configured, verdict=verdict):
                    client = mock.Mock()
                    client.messages.create.return_value = SimpleNamespace(stop_reason='end_turn', content=[
                        SimpleNamespace(type='text', text=verdict)])
                    with mock.patch.object(agent, '_model_client', return_value=client), \
                         mock.patch.object(agent, '_track_usage'), \
                         mock.patch.object(agent, '_output_config', return_value=configured):
                        result = agent.verify_completion(goal, 'report', [], {})
                    req = client.messages.create.call_args.kwargs
                    self.assertEqual(req.get('output_config'), expected)
                    self.assertEqual(req['max_tokens'], 16000)
                    self.assertEqual(result['verified'], accepted)
                    self.assertIn('Check every explicit requirement separately.', req['system'])

    def test_token_stop_exposes_counts_without_response_contents(self):
        blocks = [SimpleNamespace(type='thinking', thinking='PRIVATE_THOUGHT'),
                  SimpleNamespace(type='text', text='PRIVATE_TEXT'),
                  SimpleNamespace(type='tool_use', input={'secret': 'PRIVATE_TOOL'}),
                  SimpleNamespace(type='PRIVATE_UNKNOWN')]
        events = []
        with mock.patch.object(agent, 'ask_agent', return_value=SimpleNamespace(
                content=blocks, stop_reason='max_tokens')):
            result = agent._run_agent(GOAL, on_event=lambda n,d: events.append((n,d)))
        event = next(d for n,d in events if n == 'max_tokens')
        self.assertEqual(result['status'], 'max_tokens')
        self.assertEqual(event['response_blocks'],
                         {'text': 1, 'tool_use': 1, 'thinking': 1, 'redacted_thinking': 0, 'other': 1})
        self.assertEqual(event['text_chars'], len('PRIVATE_TEXT'))
        self.assertNotIn('PRIVATE_', repr(event))

    def test_structured_report_goes_through_finish_without_llm_verifier(self):
        report = '{"rapport": {"projektets_namn": "P"}}'
        import json as _json
        for blocks in ([SimpleNamespace(type='text', text=_json.dumps({'summary': report}))],
                       [SimpleNamespace(type='thinking', thinking=''),
                        SimpleNamespace(type='text', text=_json.dumps({'summary': report}))]):
            with self.subTest(blocks=len(blocks)), \
                 mock.patch.object(agent, 'ask_agent', return_value=SimpleNamespace(
                     content=blocks, stop_reason='end_turn')) as ask, \
                 mock.patch.object(agent, 'verify_completion', return_value={'verified': False,
                                                                             'feedback': 'FAILED'}) as verify:
                outcome = agent._run_agent(GOAL)
            self.assertEqual(outcome['status'], 'completed')
            self.assertEqual(outcome['summary'], report)
            self.assertEqual(ask.call_count, 1)
            # Den auktoritativa prövningen är databasgrinden zeus_projektanalys_ur_uppdrag (319).
            verify.assert_not_called()

    def test_structured_output_only_counts_for_baselines(self):
        import json as _json
        text = _json.dumps({'summary': 'x'})
        with mock.patch.object(agent, 'ask_agent', return_value=SimpleNamespace(
                content=[SimpleNamespace(type='text', text=text)], stop_reason='end_turn')), \
             mock.patch.object(agent, 'verify_completion') as verify:
            outcome = agent._run_agent('ordinary task')
        self.assertNotEqual(outcome['status'], 'completed')
        verify.assert_not_called()

    def test_baseline_without_tool_stops_after_one_call(self):
        # Allt som inte är exakt schemats objekt med en icke-tom summary stoppar som förut.
        for content in ([], [SimpleNamespace(type='text', text='unsaved report')],
                        [SimpleNamespace(type='text', text='{"summary": ""}')],
                        [SimpleNamespace(type='text', text='{"summary": "r", "extra": 1}')],
                        [SimpleNamespace(type='text', text='["summary"]')],
                        [SimpleNamespace(type='text', text='{"summary": 5}')]):
            with self.subTest(content=content), \
                 mock.patch.object(agent, 'ask_agent', return_value=SimpleNamespace(
                     content=content, stop_reason='end_turn')) as ask, \
                 mock.patch.object(agent, 'execute_tool') as execute, \
                 mock.patch.object(agent, 'verify_completion') as verify:
                outcome = agent._run_agent(GOAL)
                self.assertEqual(outcome['status'], 'stopped')
                self.assertIn('finish_task', outcome['summary'])
                self.assertEqual(ask.call_count, 1)
                if content and content[0].text == 'unsaved report':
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

    def test_baseline_finish_task_skips_llm_verifier_and_completes(self):
        report = '{"report": "synthetic"}'
        response = SimpleNamespace(stop_reason='tool_use', content=[SimpleNamespace(
            type='tool_use', name='finish_task', input={'summary': report})])
        events = []
        with mock.patch.object(agent, 'ask_agent', return_value=response) as ask, \
             mock.patch.object(agent, 'verify_completion') as verify:
            outcome = agent._run_agent(GOAL, max_verify_attempts=1, on_event=lambda n, d: events.append((n, d)))
        self.assertEqual(outcome['status'], 'completed')
        self.assertEqual(outcome['summary'], report)
        self.assertEqual(outcome['task_state']['status'], 'completed')
        self.assertEqual(outcome['task_state']['remaining_requirements'], [])
        self.assertEqual(ask.call_count, 1)
        verify.assert_not_called()
        kinds = [n for n, _ in events]
        self.assertIn('completed', kinds)
        self.assertNotIn('verification_failed', kinds)
        self.assertNotIn('verification_exhausted', kinds)

    def test_other_tasks_still_require_completion_verification(self):
        report = 'klar'
        response = SimpleNamespace(stop_reason='tool_use', content=[SimpleNamespace(
            type='tool_use', name='finish_task', input={'summary': report})])
        for goal in ('ordinary task', '[TEXTLÄGE] [PROJEKTANALYS fel] omgång 1', 'Läs denna logg: ' + GOAL):
            with self.subTest(goal=goal), \
                 mock.patch.object(agent, 'ask_agent', return_value=response), \
                 mock.patch.object(agent, 'verify_completion',
                                   return_value={'verified': False, 'feedback': 'FAILED: x'}) as verify:
                outcome = agent._run_agent(goal, max_verify_attempts=1)
            verify.assert_called_once()
            self.assertEqual(verify.call_args.args[:2], (goal, report))
            self.assertEqual(outcome['status'], 'verification_failed')
            self.assertEqual(outcome['feedback'], 'FAILED: x')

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
