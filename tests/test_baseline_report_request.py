import copy
import io
import json
import urllib.error
from types import SimpleNamespace
import unittest
from unittest import mock
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_board_os import agent, worker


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
        original = copy.deepcopy(agent.TOOLS)
        request = self.request(GOAL)
        self.assertTrue(request['tools'][0]['strict'])
        self.assertEqual(agent.TOOLS, original)
        self.assertEqual(request['tool_choice'], {
            'type': 'auto', 'disable_parallel_tool_use': True})
        self.assertEqual([t['name'] for t in request['tools']], ['finish_task'])
        text = '\n'.join(b['text'] for b in request['system'])
        self.assertIn('12 000 tecken', text)
        self.assertIn('ägarens utvecklingsdokument', text)
        self.assertEqual(request['max_tokens'], 16000)

    def test_embedded_marker_does_not_change_other_tasks(self):
        for goal in ('Läs denna logg: ' + GOAL, '[TEXTLÄGE] [BYGGPLAN x]',
                     '[TEXTLÄGE] [PROJEKTANALYS fel]'):
            with self.subTest(goal=goal):
                request = self.request(goal)
                self.assertEqual(request['tool_choice']['type'], 'auto')
                self.assertEqual(len(request['tools']), len(agent.TOOLS))
                self.assertFalse(any(t.get('strict') for t in request['tools']))

    def test_baseline_crosses_worker_transport_with_supported_tool_choice(self):
        client = worker.VaxelClient('https://example.invalid', 'synthetic-key',
                                   'zeus', None, 'research', 'molnet', 1000)

        def provider(req, timeout):
            payload = json.loads(req.data)['request']
            if payload['tool_choice']['type'] in ('tool', 'any'):
                raise urllib.error.HTTPError(req.full_url, 400, 'invalid_request_error', {},
                    io.BytesIO(b'{"fel":"tool_choice_invalid"}'))
            self.assertEqual(payload['tool_choice'],
                             {'type': 'auto', 'disable_parallel_tool_use': True})
            self.assertEqual(len(payload['tools']), 1)
            tool = payload['tools'][0]
            self.assertEqual(tool['name'], 'finish_task')
            self.assertIs(tool['strict'], True)
            self.assertEqual(tool['input_schema'], {
                'type': 'object', 'properties': {'summary': {'type': 'string'}},
                'required': ['summary'], 'additionalProperties': False})
            self.assertEqual(payload['max_tokens'], 1000)
            return io.BytesIO(json.dumps({'content': [{
                'type': 'tool_use', 'id': 'toolu_test', 'name': 'finish_task',
                'input': {'summary': 'synthetic report'}}], 'stop_reason': 'tool_use',
                'usage': {'input_tokens': 10, 'output_tokens': 1},
                'kostnad_sek': 0, 'model': 'claude-sonnet-5-5'}).encode())

        with mock.patch.object(agent, '_model_client', return_value=client), \
                mock.patch.object(worker.urllib.request, 'urlopen', side_effect=provider) as http:
            response = agent.ask_agent(GOAL, [], {})
        self.assertEqual(response.content[0].name, 'finish_task')
        self.assertEqual(response.content[0].input, {'summary': 'synthetic report'})
        self.assertEqual(http.call_count, 1)

    def test_plain_text_cannot_complete_baseline(self):
        reply = SimpleNamespace(content=[SimpleNamespace(type='text', text='{"report":"unsaved"}')])
        with mock.patch.object(agent, 'ask_agent', return_value=reply) as ask, \
                mock.patch.object(agent, 'verify_completion') as verify:
            result = agent.run_agent(GOAL)
        self.assertEqual(result['status'], 'stopped')
        self.assertEqual(ask.call_count, agent.TEXT_REPLY_RETRIES + 1)
        verify.assert_not_called()


if __name__ == '__main__':
    unittest.main()
