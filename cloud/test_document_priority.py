import base64
import unittest
from types import SimpleNamespace

from cloud.provision import Blocked, DJUP_MAX_CHARS, deep_read


class DocumentationPriority(unittest.TestCase):
    def read(self, files, used=0):
        blobs = {name: {'size': len(text.encode()), 'sha': f'{i:040x}'}
                 for i, (name, text) in enumerate(files.items(), 1)}
        by_sha = {blobs[name]['sha']: text for name, text in files.items()}
        def call(path, **kwargs):
            text = by_sha[path.rsplit('/', 1)[-1]]
            return 200, {'encoding': 'base64', 'content': base64.b64encode(text.encode()).decode()}
        return deep_read('/repos/example/product', 'a' * 40, list(files), blobs,
                         SimpleNamespace(call=call), set(), [{'text': 'x' * used}] if used else [])

    def test_docs_after_code_are_read_before_code_uses_remaining_budget(self):
        files = {'convex/app.ts': 'c' * 10000, 'convex/lib.ts': 'c' * 9000,
                 'docs/requirements.md': 'r' * 2000 + 'FINAL REQUIREMENT'}
        parts = self.read(files, DJUP_MAX_CHARS - 20000)
        self.assertEqual(parts[0]['sokvag'], 'docs/requirements.md')
        self.assertEqual(parts[0]['text'], files['docs/requirements.md'])
        self.assertLessEqual(sum(len(p['text']) for p in parts), 20000)

    def test_multipart_document_keeps_last_requirement_and_transport_parts(self):
        text = 'Architectural requirement.\n' * 1000 + 'FINAL ACCEPTANCE REQUIREMENT'
        parts = self.read({'convex/app.ts': 'c' * 10000, 'docs/requirements.md': text})
        docs = [p for p in parts if p['sokvag'] == 'docs/requirements.md']
        self.assertGreater(len(docs), 1)
        self.assertTrue(all(p['last'] and not p['avkortad'] for p in docs))
        self.assertIn('FINAL ACCEPTANCE REQUIREMENT', docs[-1]['text'])
        self.assertEqual([p['del'] for p in docs], list(range(1, len(docs) + 1)))
        self.assertTrue(all(p['sokvag'].startswith('docs/') for p in parts[:-1]))

    def test_document_that_does_not_fit_is_blocked_instead_of_silently_omitted(self):
        with self.assertRaises(Blocked):
            self.read({'docs/requirements.md': 'must remain complete'}, DJUP_MAX_CHARS - 5)

    def test_binary_and_oversized_documentation_are_visible_blocks(self):
        for text in ('not readable\x00', 'x' * 300000):
            with self.subTest(size=len(text)), self.assertRaises(Blocked):
                self.read({'docs/requirements.txt': text})


if __name__ == '__main__':
    unittest.main()
