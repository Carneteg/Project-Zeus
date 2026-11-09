import unittest
from unittest import mock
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
            'type': 'tool', 'name': 'finish_task', 'disable_parallel_tool_use': True})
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


if __name__ == '__main__':
    unittest.main()
