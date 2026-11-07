"""Fail-closed tests for the trusted receipt-to-required-check bridge."""
from copy import deepcopy
import json
from pathlib import Path
import unittest
from unittest.mock import patch
from scripts import oberoende_granskning as g

HEAD = 'a' * 40
NEW = 'b' * 40
URL = 'https://github.com/Carneteg/Project-Zeus/pull/643#issuecomment-123'


def receipt():
    return dict(id=12, repo=g.REPO, pr_nummer=643, head_sha=HEAD, granskning_sha=HEAD,
                ci_sha=HEAD, atgard='merge', ci_slutsats='gron', ersatt_at=None, merge_sha=None,
                byggare_leverantor='openai', byggare_modell='codex', granskare_leverantor='anthropic',
                granskare_modell='claude', policy_version='253', filer=['admin/vercel.json'],
                c_lista=['admin/vercel.json'], granskning_url=URL)


def comment(**overrides):
    return dict(dict(html_url=URL, author_association='OWNER', created_at='2026-11-07T15:00:00Z',
                     body='Oberoende granskning: ACK ' + HEAD), **overrides)


def pr(head=HEAD):
    return dict(number=643, state='open', head=dict(sha=head), base=dict(ref='main', repo=dict(full_name=g.REPO)))


class ReceiptTests(unittest.TestCase):
    def validate(self, row=None, comments=None, reviews=None, files=None):
        return g.validate(643, HEAD, [receipt() if row is None else row],
                          [{'filename': 'admin/vercel.json'}] if files is None else files,
                          [comment()] if comments is None else comments, reviews or [])

    def test_c_list_and_admin_are_not_exempt(self):
        self.assertIn('anthropic', self.validate())
        with self.assertRaises(g.Denied):
            g.validate(643, HEAD, [], [{'filename': 'admin/vercel.json'}], [comment()], [])

    def test_missing_and_ambiguous_receipts(self):
        for rows in ([], [receipt(), receipt()]):
            with self.subTest(rows=len(rows)), self.assertRaises(g.Denied):
                g.validate(643, HEAD, rows, [], [], [])

    def test_exact_pr_repo_sha_ci_and_receipt_state(self):
        mutations = dict(repo='other/repo', pr_nummer=644, head_sha=NEW, granskning_sha=NEW,
                         ci_sha=NEW, atgard='deploy', ci_slutsats='rod', ersatt_at='now', merge_sha=NEW)
        for field, value in mutations.items():
            with self.subTest(field=field), self.assertRaises(g.Denied):
                self.validate(dict(receipt(), **{field: value}))

    def test_distinct_known_vendors_required(self):
        for builder, reviewer in [('openai', 'openai'), ('google', 'gemini_aistudio'),
                                   ('gemini_vertex_eu', 'gemini_aistudio'), ('openai', 'azure_openai'),
                                   ('openai', 'unknown'), ('unknown', 'anthropic'), ('openai', 'qodo')]:
            with self.subTest(builder=builder, reviewer=reviewer), self.assertRaises(g.Denied):
                self.validate(dict(receipt(), byggare_leverantor=builder, granskare_leverantor=reviewer))

    def test_missing_models_or_policy(self):
        for field in ('byggare_modell', 'granskare_modell', 'policy_version'):
            with self.subTest(field=field), self.assertRaises(g.Denied):
                self.validate(dict(receipt(), **{field: ' '}))

    def test_receipt_must_cover_entire_diff(self):
        for files in ([], [{'filename': 'ship/vercel.json'}],
                      [{'filename': 'admin/vercel.json'}, {'filename': '.github/workflows/new.yml'}]):
            with self.subTest(files=files), self.assertRaises(g.Denied):
                self.validate(files=files)

    def test_receipt_url_is_bound_to_current_pr(self):
        for url in ('https://example.com/review', URL.replace('/643#', '/644#'),
                    URL.replace('github.com', 'github.com.evil.invalid'), None):
            with self.subTest(url=url), self.assertRaises(g.Denied):
                self.validate(dict(receipt(), granskning_url=url))

    def test_deleted_dismissed_or_wrong_sha_evidence_blocks(self):
        for comments in ([], [comment(state='DISMISSED')], [comment(body='Oberoende granskning: ACK ' + NEW)],
                         [comment(author_association='NONE')], [comment(body='````\nOberoende granskning: ACK ' + HEAD + '\n````')]):
            with self.subTest(comments=comments), self.assertRaises(g.Denied):
                self.validate(comments=comments)

    def test_comment_without_receipt_never_authorizes(self):
        with self.assertRaises(g.Denied):
            g.validate(643, HEAD, [], [{'filename': 'admin/vercel.json'}], [comment()], [])

    def test_nack_overrules_existing_receipt(self):
        with self.assertRaises(g.Denied):
            self.validate(comments=[comment(), comment(html_url=URL + '4', body='Oberoende granskning: NACK ' + HEAD)])

    def test_requested_changes_block(self):
        with self.assertRaises(g.Denied):
            self.validate(reviews=[comment(commit_id=HEAD, state='CHANGES_REQUESTED')])

    def test_github_approved_review_with_explicit_ack_supported(self):
        url = URL.replace('issuecomment', 'pullrequestreview')
        self.validate(dict(receipt(), granskning_url=url), comments=[],
                      reviews=[comment(html_url=url, commit_id=HEAD, state='APPROVED')])


class FakeGitHub:
    def __init__(self):
        self.patches = []
        self.posts = []
        self.reads = 0
        self.new_head = HEAD
        self.comments = [comment()]

    def repo(self, path, method='GET', body=None):
        if method == 'POST':
            self.posts.append(body)
            return {'id': 99}
        if method == 'PATCH':
            self.patches.append(body)
            return {}
        self.reads += 1
        return pr(HEAD if self.reads == 1 else self.new_head)

    def pages(self, path):
        if '/files' in path:
            return [{'filename': 'admin/vercel.json'}]
        return self.comments if '/comments' in path else []


class PublishingTests(unittest.TestCase):
    def setUp(self):
        self.gh = FakeGitHub()

    def test_success_is_posted_to_exact_head(self):
        with patch.object(g, 'receipts', return_value=[receipt()]):
            self.assertTrue(g.check_pr(self.gh, 643, 'not-a-real-key'))
        self.assertEqual(self.gh.posts[0]['head_sha'], HEAD)
        self.assertEqual(self.gh.posts[0]['name'], g.CONTEXT)
        self.assertEqual(self.gh.patches[-1]['conclusion'], 'success')

    def test_updated_head_never_gets_old_ack(self):
        self.gh.new_head = NEW
        with patch.object(g, 'receipts', return_value=[receipt()]):
            self.assertFalse(g.check_pr(self.gh, 643, 'fixture'))
        self.assertEqual(self.gh.patches[-1]['conclusion'], 'failure')

    def test_duplicate_heads_cannot_share_an_authorization(self):
        with patch.object(g, 'receipts') as read:
            self.assertFalse(g.check_pr(self.gh, 643, 'fixture', {HEAD}))
            read.assert_not_called()
        self.assertEqual(self.gh.patches[-1]['conclusion'], 'failure')

    def test_database_errors_fail_and_do_not_leak(self):
        with patch.object(g, 'receipts', side_effect=RuntimeError('sensitive-secret')):
            self.assertFalse(g.check_pr(self.gh, 643, 'fixture'))
        self.assertNotIn('sensitive-secret', json.dumps(self.gh.patches))

    def test_incomplete_github_evidence_fails(self):
        self.gh.comments = []
        with patch.object(g, 'receipts', return_value=[receipt()]):
            self.assertFalse(g.check_pr(self.gh, 643, 'fixture'))

    def test_non_main_closed_or_invalid_pr_is_rejected_before_publishing(self):
        for bad in [dict(pr(), state='closed'), dict(pr(), head={'sha': 'abc'}),
                    dict(pr(), base={'ref': 'other'}), dict(pr(), base={'ref': 'main', 'repo': {'full_name': 'other/repo'}})]:
            with self.subTest(pr=bad), self.assertRaises(g.Denied):
                g.head_of(bad)


class CredentialTests(unittest.TestCase):
    def test_wrong_app_rejected_before_installation_token(self):
        with patch.object(g, 'app_jwt', return_value='fixture-jwt'), patch.object(g, 'request', return_value={'id': 12, 'slug': 'builder'}) as request:
            with self.assertRaises(g.Denied):
                g.installation('12', 'fixture')
            self.assertEqual(request.call_count, 1)

    def test_installation_token_is_repo_scoped_and_has_no_merge_or_admin_permissions(self):
        with patch.object(g, 'app_jwt', return_value='fixture-jwt'), patch.object(g, 'request', side_effect=[
                {'id': 12, 'slug': g.APP_SLUG}, {'id': 23, 'account': {'login': 'Carneteg'}}, {'token': 'fixture-token'}]) as request:
            self.assertEqual(g.installation('12', 'fixture'), 'fixture-token')
        body = request.call_args.args[3]
        self.assertEqual(body['repositories'], ['Project-Zeus'])
        self.assertEqual(body['permissions'], {'checks': 'write', 'issues': 'read', 'pull_requests': 'read', 'metadata': 'read'})

    def test_database_is_read_with_get_only(self):
        with patch.object(g, 'request', return_value=[]) as request:
            g.receipts(643, HEAD, 'fixture')
        args = request.call_args.args
        self.assertEqual(len(args), 2)
        self.assertIn('pr_nummer=eq.643', args[0])
        self.assertIn('head_sha=eq.' + HEAD, args[0])
        self.assertIn('ersatt_at=is.null', args[0])

    def test_redirects_are_never_followed(self):
        self.assertIsNone(g.NoRedirect().redirect_request(None, None, 302, '', {}, 'https://evil.invalid'))

    def test_pagination_cannot_silently_truncate(self):
        gh = g.GitHub('fixture')
        with patch.object(gh, 'repo', return_value=[{}] * 100):
            with self.assertRaises(g.Denied):
                gh.pages('/pulls')


class WorkflowTests(unittest.TestCase):
    def test_only_trusted_main_runs_with_secrets(self):
        root = Path(__file__).resolve().parents[1]
        text = (root / '.github/workflows/zeus-oberoende-granskning.yml').read_text()
        self.assertIn('pull_request_target:', text)
        self.assertIn('ref: refs/heads/main', text)
        self.assertIn("github.ref == 'refs/heads/main'", text)
        self.assertIn('environment: zeus-granskning', text)
        self.assertIn('persist-credentials: false', text)
        self.assertIn('cancel-in-progress: false', text)
        self.assertIn('python3 -I scripts/oberoende_granskning.py', text)
        for denied in ('head.sha', 'download-artifact', 'actions/cache', 'statuses: write', 'checks: write', 'pull_request:'):
            self.assertNotIn(denied, text)
        relay = (root / '.github/workflows/zeus-review-event.yml').read_text()
        self.assertIn('permissions: {}', relay)
        for denied in ('secrets.', 'checkout', 'environment:'):
            self.assertNotIn(denied, relay)
