import hashlib
import base64
import unittest
from types import SimpleNamespace

from cloud.provision import collect, _fits, Blocked


class OwnerDocumentParts(unittest.TestCase):
    def collect_text(self, text, depth='djup'):
        data = text.encode('utf-8')
        job = {'project_id': '11111111-1111-4111-8111-111111111111',
               'repo': None, 'djup': depth,
               'filer': [{'filnamn': 'utveckling.md', 'storage_sokvag': 'frozen',
                          'typ': 'md', 'sha256': hashlib.sha256(data).hexdigest()}]}
        return collect(job, gh=None, storage=lambda _: data)

    def test_requirements_at_end_of_owner_document_are_not_lost(self):
        text = 'Arkitektur och mål.\n' * 1400 + 'SLUTKRAV: verifiera korrekt sluteffekt.'
        parts = self.collect_text(text)
        self.assertGreater(len(parts), 1)
        self.assertIn('SLUTKRAV:', parts[-1]['text'])
        self.assertEqual([p['del'] for p in parts], list(range(1, len(parts) + 1)))
        self.assertTrue(all(p['last'] and not p['avkortad'] for p in parts))
        self.assertTrue(all(p['sokvag'] == 'agarfil/utveckling.md' for p in parts))
        self.assertEqual(parts[0]['text'], text[:len(parts[0]['text'])])
        for p in parts:
            self.assertEqual(_fits('11111111-1111-4111-8111-111111111111', p), p)
        for i in range(0, len(text) - 299, 250):
            self.assertTrue(any(text[i:i+300] in p['text'] for p in parts))

    def test_unrepresentable_owner_document_is_a_visible_block_not_a_partial_read(self):
        with self.assertRaises(Blocked):
            self.collect_text('x' * 300000)

    def test_standard_read_blocks_multi_part_owner_file_as_required_by_database(self):
        with self.assertRaises(Blocked) as error:
            self.collect_text('x' * 15000, 'standard')
        self.assertIn('djup läsning', error.exception.reason)

    def test_escaped_unicode_also_fits_transport_without_cutting_requirements(self):
        parts = self.collect_text('😀漢字' * 4000 + 'SISTA KRAVET')
        self.assertIn('SISTA KRAVET', parts[-1]['text'])
        self.assertTrue(all(_fits('11111111-1111-4111-8111-111111111111', p) == p for p in parts))

    def test_many_owner_parts_do_not_make_unread_readme_look_already_read(self):
        data = b'x' * 160000
        text = b'Documented development goal'
        repo = 'Carneteg/Mingle'
        def call(path, **kwargs):
            if path == '/repos/' + repo:
                return 200, {'id': 42, 'full_name': repo, 'default_branch': 'main'}
            if '/git/ref/' in path:
                return 200, {'object': {'sha': 'b' * 40}}
            if '/git/trees/' in path:
                return 200, {'truncated': False, 'tree': [
                    {'path': 'README.md', 'type': 'blob', 'sha': 'a' * 40, 'size': len(text)}]}
            if '/commits?' in path:
                return 200, []
            if '/git/blobs/' in path:
                return 200, {'encoding': 'base64', 'content': base64.b64encode(text).decode()}
            self.fail('Unexpected request: ' + path)
        job = {'project_id': '11111111-1111-4111-8111-111111111111', 'repo': repo,
               'repo_id': '42', 'importerad': False, 'djup': 'djup', 'las_forst': [],
               'filer': [{'filnamn': str(i) + '.md', 'storage_sokvag': str(i), 'typ': 'md',
                          'sha256': hashlib.sha256(data).hexdigest()} for i in range(3)]}
        parts = collect(job, gh=SimpleNamespace(call=call), storage=lambda _: data)
        readme = [p for p in parts if p['sokvag'] == 'README.md']
        self.assertEqual(len(readme), 1)
        self.assertEqual(readme[0]['text'], text.decode())


if __name__ == '__main__':
    unittest.main()
