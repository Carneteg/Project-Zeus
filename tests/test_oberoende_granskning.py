"""Fail-closed tests for the trusted receipt-to-required-check bridge."""
from copy import deepcopy
from datetime import datetime, timezone
import json
import re
import subprocess
import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch
from scripts import oberoende_granskning as g
from scripts import review_attestation as proof

HEAD = 'a' * 40
NEW = 'b' * 40
ISSUED = int(datetime.now(timezone.utc).timestamp()) - 5
def utc(epoch):
    return datetime.fromtimestamp(epoch, timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
URL = 'https://github.com/Carneteg/Project-Zeus/pull/643#issuecomment-123'
KEYS = tempfile.TemporaryDirectory(prefix='zeus-review-test-only-')
KEY_ROOT = Path(KEYS.name)
for keyname in ('reviewer', 'other'):
    subprocess.run(['openssl', 'genpkey', '-algorithm', 'ED25519', '-out', str(KEY_ROOT / keyname)],
                   check=True, capture_output=True)
PUBLIC_KEY = subprocess.check_output(['openssl', 'pkey', '-in', str(KEY_ROOT / 'reviewer'), '-pubout']).decode()
OTHER_KEY = subprocess.check_output(['openssl', 'pkey', '-in', str(KEY_ROOT / 'other'), '-pubout']).decode()


def setUpModule():
    global GENERATION_ENV
    GENERATION_ENV = patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_GENERATION='1')
    GENERATION_ENV.start()


def tearDownModule():
    GENERATION_ENV.stop()
    KEYS.cleanup()


def receipt():
    return dict(id=12, mandat_id=25, repo=g.REPO, pr_nummer=643, head_sha=HEAD, granskning_sha=HEAD,
                ci_sha=HEAD, atgard='merge', ci_slutsats='gron', ersatt_at=None, merge_sha=None,
                byggare_leverantor='openai', byggare_modell='codex', granskare_leverantor='anthropic',
                granskare_modell='claude', policy_version='253', filer=['admin/vercel.json'],
                c_lista=['admin/vercel.json'], granskning_url=URL,
                reviewed_at=utc(ISSUED), expires_at=utc(ISSUED + 3600), review_generation='1')


def sign(row):
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        (root / 'message').write_bytes(proof.message(row))
        raw = subprocess.check_output(['openssl', 'pkeyutl', '-sign', '-inkey', str(KEY_ROOT / 'reviewer'),
                                       '-rawin', '-in', str(root / 'message')])
        return proof.format_validity(row) + '\n' + proof.format_generation(row) + '\n' + proof.format_signature(raw)


SIGNED = sign(receipt())


def comment(**overrides):
    return dict(dict(html_url=URL, author_association='OWNER', created_at='2026-11-07T15:00:00Z',
                     body='Oberoende granskning: ACK ' + HEAD + '\n' + SIGNED), **overrides)


def pr(head=HEAD):
    return dict(number=643, state='open', head=dict(sha=head), base=dict(ref='main', repo=dict(full_name=g.REPO)))


class ReceiptTests(unittest.TestCase):
    def validate(self, row=None, comments=None, reviews=None, files=None):
        return g.validate(643, HEAD, [receipt() if row is None else row],
                          [{'filename': 'admin/vercel.json'}] if files is None else files,
                          [comment()] if comments is None else comments, reviews or [], reviewer_key=PUBLIC_KEY)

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

    def test_incomplete_or_duplicate_file_records_never_count_as_complete_coverage(self):
        for files in ([{'previous_filename': 'admin/vercel.json'}],
                      [{'filename': 'admin/vercel.json', 'previous_filename': 7}],
                      [{'filename': 'admin/vercel.json'}] * 2):
            with self.subTest(files=files), self.assertRaises(g.Denied):
                self.validate(files=files)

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
        self.inline_comments = []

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
        return self.comments if path.startswith('/issues/') else self.inline_comments if '/comments' in path else []


class PublishingTests(unittest.TestCase):
    def setUp(self):
        self.gh = FakeGitHub()
        env = patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_PUBLIC_KEY=PUBLIC_KEY)
        env.start()
        self.addCleanup(env.stop)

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

    def test_proof_expiring_during_the_final_api_read_is_not_published_green(self):
        with patch.object(g, 'receipts', return_value=[receipt()]), \
                patch.object(proof, 'now_epoch', side_effect=[ISSUED+1, ISSUED+1, ISSUED+3600]):
            self.assertFalse(g.check_pr(self.gh, 643, 'fixture'))
        self.assertEqual(self.gh.patches[-1]['conclusion'], 'failure')

    def test_proof_must_still_be_valid_after_crypto_verification(self):
        with patch.object(g, 'receipts', return_value=[receipt()]), \
                patch.object(proof, 'now_epoch', side_effect=[ISSUED+3599, ISSUED+3600]):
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

    def test_inline_nack_blocks_a_valid_signed_ack(self):
        self.gh.inline_comments = [comment(html_url=URL + '5', body='Oberoende granskning: NACK ' + HEAD)]
        with patch.object(g, 'receipts', return_value=[receipt()]):
            self.assertFalse(g.check_pr(self.gh, 643, 'fixture'))
        self.assertEqual(self.gh.patches[-1]['conclusion'], 'failure')

    def test_generation_changed_during_crypto_or_final_read_blocks_publication(self):
        for sequence in (['1', '2'], ['1', '1', '2']):
            self.gh = FakeGitHub()
            with self.subTest(sequence=sequence), patch.object(g, 'receipts', return_value=[receipt()]), \
                    patch.object(proof, 'configured_generation', side_effect=sequence):
                self.assertFalse(g.check_pr(self.gh, 643, 'fixture'))
            self.assertEqual(self.gh.patches[-1]['conclusion'], 'failure')

    def test_restored_signature_is_rejected_on_retry_after_generation_revocation(self):
        real_repo = self.gh.repo
        def revoke_then_retry(path, method='GET', body=None):
            result = real_repo(path, method, body)
            if method == 'PATCH' and len(self.gh.patches) == 1:
                g.os.environ['ZEUS_CLAUDE_REVIEW_GENERATION'] = '2'
                raise g.Denied('fixture retry')
            return result
        with patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_GENERATION='1'), \
                patch.object(self.gh, 'repo', side_effect=revoke_then_retry), \
                patch.object(g, 'receipts', return_value=[receipt()]), patch.object(g.time, 'sleep'):
            self.assertFalse(g.check_pr(self.gh, 643, 'fixture'))
        self.assertEqual([p['conclusion'] for p in self.gh.patches], ['success', 'failure'])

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


class SignedReviewTests(unittest.TestCase):
    def validate(self, row=None, body=None, key=PUBLIC_KEY):
        row = receipt() if row is None else row
        url = f"https://github.com/{g.REPO}/pull/{row['pr_nummer']}#issuecomment-123"
        row = dict(row, granskning_url=url)
        c = comment(html_url=url, body=body if body is not None else
                    'Oberoende granskning: ACK ' + row['head_sha'] + '\n' + SIGNED)
        return g.validate(row['pr_nummer'], row['head_sha'], [row],
                          [{'filename': f} for f in row['filer']], [c], [], reviewer_key=key)

    def test_shared_account_and_forged_database_receipt_are_insufficient(self):
        # All the previous receipt and OWNER/ACK conditions hold. A SQL writer
        # still cannot manufacture the reviewer's detached signature.
        with self.assertRaisesRegex(g.Denied, 'signerat granskningsbevis'):
            self.validate(body='Oberoende granskning: ACK ' + HEAD)
        self.assertIn('anthropic', self.validate())

    def test_expired_signature_cannot_be_reused_after_nack_is_deleted(self):
        # Same head and no visible NACK; an old signed approval must still expire.
        row = dict(receipt(), reviewed_at=utc(0), expires_at=utc(3600))
        with self.assertRaises(g.Denied):
            self.validate(row, body='Oberoende granskning: ACK ' + HEAD + '\n' + sign(row))

    def test_withdrawal_survives_restoring_the_original_comment_before_expiry(self):
        # The trusted operator advances a protected generation outside PR/SQL.
        # The attacker can restore every original comment/receipt byte, but
        # cannot roll back that separately controlled configuration.
        row = dict(receipt(), review_generation='1')
        original = 'Oberoende granskning: ACK ' + HEAD + '\n' + sign(row)
        with patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_GENERATION='1'):
            self.validate(row, body=original)
        with patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_GENERATION='2'):
            with self.assertRaises(g.Denied):
                self.validate(row, body=original)

    def test_window_has_strict_utc_format_and_bounded_lifetime(self):
        for change in (dict(reviewed_at=None), dict(expires_at=None),
                       dict(reviewed_at=utc(ISSUED).replace('Z', '+00:00')),
                       dict(reviewed_at='2026-02-30T00:00:00Z'),
                       dict(expires_at=utc(ISSUED)), dict(expires_at=utc(ISSUED-1)),
                       dict(expires_at=utc(ISSUED+proof.MAX_REVIEW_AGE+1))):
            with self.subTest(change=change), self.assertRaises(proof.InvalidProof):
                proof.message(dict(receipt(), **change))

    def test_expiry_and_not_before_boundaries_are_checked_when_read(self):
        for instant, allowed in ((ISSUED-0.1, False), (ISSUED, True),
                                 (ISSUED+3600-0.1, True), (ISSUED+3600, False)):
            with self.subTest(instant=instant), patch.object(proof, 'now_epoch', return_value=instant):
                if allowed:
                    self.validate()
                else:
                    with self.assertRaises(g.Denied):
                        self.validate()

    def test_existing_database_schema_needs_no_new_timestamp_columns(self):
        row = receipt()
        del row['reviewed_at'], row['expires_at'], row['review_generation']
        self.assertIn('anthropic', self.validate(row))

    def test_generation_is_required_and_has_no_untrusted_or_malformed_default(self):
        for value in ('', '0', '-1', '01', '+1', '1.0', ' 1', '1\n', '１', '1'*19):
            with self.subTest(value=value), patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_GENERATION=value):
                with self.assertRaises(g.Denied):
                    self.validate()
        with patch.dict(g.os.environ, {}, clear=True):
            with self.assertRaises(g.Denied):
                self.validate()
        for value in (None, True, 1, '', '01'):
            with self.subTest(value=value), self.assertRaises(proof.InvalidProof):
                proof.message(dict(receipt(), review_generation=value))

    def test_generation_line_is_signed_and_cannot_be_hidden_or_relabelled(self):
        row = receipt()
        del row['review_generation']  # the existing 253 DB row has no new column
        line = proof.format_generation(receipt())
        for replacement in ('', '```\n'+line+'\n```', '<!--\n'+line+'\n-->',
                            '    '+line, line+'\n'+line):
            with self.subTest(replacement=replacement), self.assertRaises(g.Denied):
                self.validate(row, body=comment()['body'].replace(line, replacement))
        with patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_GENERATION='2'):
            with self.assertRaisesRegex(g.Denied, 'signaturen'):
                self.validate(row, body=comment()['body'].replace(line, proof.GENERATION_PREFIX+'2'))

    def test_new_signature_in_new_generation_requires_a_new_signing_action(self):
        row = dict(receipt(), review_generation='2')
        original = 'Oberoende granskning: ACK ' + HEAD + '\n' + sign(row)
        with patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_GENERATION='1'):
            with self.assertRaises(g.Denied):
                self.validate(row, body=original)
        with patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_GENERATION='2'):
            self.validate(row, body=original)

    def test_validity_line_cannot_be_missing_hidden_duplicated_or_extended(self):
        row = receipt()
        del row['reviewed_at'], row['expires_at']
        validity = proof.format_validity(receipt())
        for line in ('', '```\n'+validity+'\n```', '<!--\n'+validity+'\n-->',
                     '    '+validity, validity+'\n'+validity,
                     proof.format_validity(dict(receipt(), reviewed_at=utc(ISSUED-1), expires_at=utc(ISSUED+3599)))):
            with self.subTest(line=line[:30]), self.assertRaises(g.Denied):
                self.validate(row, body=comment()['body'].replace(validity, line))

    def test_public_fingerprint_is_stable_and_private_keys_are_rejected(self):
        import hashlib
        expected = 'SHA256:' + hashlib.sha256(proof.public_der(PUBLIC_KEY)).hexdigest()
        self.assertEqual(proof.fingerprint(PUBLIC_KEY), expected)
        self.assertNotEqual(proof.fingerprint(OTHER_KEY), expected)
        with self.assertRaises(proof.InvalidProof):
            proof.fingerprint((KEY_ROOT / 'reviewer').read_text())
        import sys
        with tempfile.TemporaryDirectory() as directory:
            public_file = Path(directory) / 'reviewer.pub.pem'
            public_file.write_text(PUBLIC_KEY)
            result = subprocess.check_output([sys.executable, '-I', str(Path(proof.__file__).resolve()),
                                              'fingerprint', str(public_file)]).decode().strip()
        self.assertEqual(result, expected)

    def test_signed_proof_cannot_be_replayed_for_changed_receipt_decisions(self):
        mutations = [dict(pr_nummer=644), dict(head_sha=NEW, ci_sha=NEW, granskning_sha=NEW),
                     dict(byggare_leverantor='mistral'), dict(byggare_modell='other-model'),
                     dict(granskare_modell='other-reviewer-model'), dict(policy_version='other-policy'),
                     dict(filer=['.github/workflows/new.yml']), dict(c_lista=[]), dict(mandat_id=26)]
        for change in mutations:
            with self.subTest(change=change), self.assertRaisesRegex(g.Denied, 'signaturen'):
                self.validate(dict(receipt(), **change))

    def test_renames_require_signed_coverage_of_both_old_and_new_paths(self):
        row = dict(receipt(), filer=['docs/new.txt'], c_lista=['supabase/old.sql'])
        files = [{'filename': 'docs/new.txt', 'previous_filename': 'supabase/old.sql'}]
        for covered in (['docs/new.txt'], ['docs/new.txt', 'supabase/old.sql']):
            row['filer'] = covered
            signed = comment(body='Oberoende granskning: ACK ' + HEAD + '\n' + sign(row))
            if len(covered) == 1:
                with self.assertRaisesRegex(g.Denied, 'samtliga'):
                    g.validate(643, HEAD, [row], files, [signed], [], reviewer_key=PUBLIC_KEY)
            else:
                g.validate(643, HEAD, [row], files, [signed], [], reviewer_key=PUBLIC_KEY)

    def test_only_the_pinned_reviewer_public_key_can_verify(self):
        for key in ('', OTHER_KEY, '-----BEGIN PRIVATE KEY-----\nnot-a-key\n-----END PRIVATE KEY-----'):
            with self.subTest(key=key[:25]), self.assertRaises(g.Denied):
                self.validate(key=key)

    def test_commented_fenced_indented_and_duplicate_signatures_are_not_evidence(self):
        ack = 'Oberoende granskning: ACK ' + HEAD + '\n'
        for body in ('```\n' + SIGNED + '\n```', '<!--\n' + SIGNED + '\n-->',
                     '    ' + SIGNED, SIGNED + '\n' + SIGNED):
            with self.subTest(body=body[:20]), self.assertRaises(g.Denied):
                self.validate(body=ack + body)

    def test_unavailable_crypto_tool_fails_closed_without_provider_text(self):
        with patch.object(proof.subprocess, 'run', side_effect=RuntimeError('sensitive fixture')):
            with self.assertRaises(g.Denied) as error:
                self.validate()
        self.assertNotIn('sensitive fixture', str(error.exception))

    def test_trusted_prepare_and_format_cli_interoperate_with_openssl(self):
        import sys
        helper = Path(proof.__file__).resolve()
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'receipt.json').write_text(json.dumps(receipt()))
            subprocess.run([sys.executable, '-I', str(helper), 'prepare', str(root / 'receipt.json'),
                            str(root / 'message')], check=True, capture_output=True)
            self.assertEqual((root / 'message').read_bytes(), proof.message(receipt()))
            subprocess.run(['openssl', 'pkeyutl', '-sign', '-inkey', str(KEY_ROOT / 'reviewer'),
                            '-rawin', '-in', str(root / 'message'), '-out', str(root / 'signature')],
                           check=True, capture_output=True)
            signature = subprocess.check_output([sys.executable, '-I', str(helper), 'format',
                                                 str(root / 'signature'), '--receipt', str(root / 'receipt.json')]).decode().strip()
            self.validate(body='Oberoende granskning: ACK ' + HEAD + '\n' + signature)


class WorkflowTests(unittest.TestCase):
    @staticmethod
    def validate_workflow(text):
        # Scoped indentation parsing; comments cannot satisfy executable guards.
        clean = '\n'.join(line for line in text.splitlines() if not line.lstrip().startswith('#'))
        jobs = re.split(r'^jobs:\s*$', clean, flags=re.M)
        assert len(jobs) == 2
        headers = re.findall(r'^  ([a-zA-Z0-9_-]+):\s*$', jobs[1], flags=re.M)
        assert headers == ['kontrollera']
        job = jobs[1]
        before_steps, steps_text = job.split('    steps:', 1)
        assert re.search(r"^    if: github.repository == 'Carneteg/Project-Zeus' && github.ref == 'refs/heads/main'$", before_steps, re.M)
        assert re.search(r'^    environment: zeus-granskning$', before_steps, re.M)
        assert 'secrets.' not in before_steps
        steps = re.split(r'^      - ', steps_text, flags=re.M)[1:]
        assert len(steps) == 3
        assert steps[0].startswith('uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262')
        assert re.search(r'^          ref: refs/heads/main$', steps[0], re.M)
        assert re.search(r'^          persist-credentials: false$', steps[0], re.M)
        assert all('secrets.' not in step for step in steps[:-1])
        env, run = steps[-1].split('        run:', 1)
        assert re.search(r'^        env:$', env, re.M)
        assert re.search(r'^          ZEUS_CLAUDE_REVIEW_PUBLIC_KEY: \$\{\{ vars.ZEUS_CLAUDE_REVIEW_PUBLIC_KEY \}\}$', env, re.M)
        assert re.search(r'^          ZEUS_CLAUDE_REVIEW_GENERATION: \$\{\{ vars.ZEUS_CLAUDE_REVIEW_GENERATION \}\}$', env, re.M)
        assert re.findall(r'^          ([A-Z_]+): \$\{\{ secrets\.([A-Z_]+) \}\}$', env, re.M) == [
            ('ZEUS_REVIEW_APP_KEY', 'ZEUS_REVIEW_APP_KEY'), ('SUPABASE_SERVICE_ROLE_KEY', 'SUPABASE_SERVICE_ROLE_KEY')]
        assert run.strip() == 'python3 -I scripts/oberoende_granskning.py'
        assert 'secrets.' not in run
        for denied in ('head.sha', 'download-artifact', 'actions/cache', 'statuses: write', 'checks: write', 'pull_request:'):
            assert denied not in clean

    def source(self):
        return (Path(__file__).resolve().parents[1] / '.github/workflows/zeus-oberoende-granskning.yml').read_text()

    def test_only_trusted_main_runs_with_secrets(self):
        self.validate_workflow(self.source())
        relay = (Path(__file__).resolve().parents[1] / '.github/workflows/zeus-review-event.yml').read_text()
        job = relay.split('jobs:', 1)[1]
        self.assertIn('permissions: {}', relay.split('jobs:', 1)[0])
        for denied in ('secrets.', 'checkout', 'environment:'):
            self.assertNotIn(denied, job)

    def test_workflow_guard_mutations_cannot_be_satisfied_by_comments(self):
        text = self.source()
        guards = ['          persist-credentials: false', '          ref: refs/heads/main',
                  '    environment: zeus-granskning',
                  "    if: github.repository == 'Carneteg/Project-Zeus' && github.ref == 'refs/heads/main'"]
        for guard in guards:
            with self.subTest(guard=guard), self.assertRaises(AssertionError):
                self.validate_workflow(text.replace(guard, '# ' + guard))
        with self.assertRaises(AssertionError):
            self.validate_workflow(text.replace('    steps:', "    steps:\n      - run: 'true'\n        env:\n          KEY: ${{ secrets.ZEUS_REVIEW_APP_KEY }}"))
        with self.assertRaises(AssertionError):
            self.validate_workflow(text + "\n  other:\n    env:\n      KEY: ${{ secrets.ZEUS_REVIEW_APP_KEY }}\n")


class SharedRepositoryTests(unittest.TestCase):
    REPOSITORY = 'Carneteg/Another-Project'

    def foreign_receipt(self):
        return dict(receipt(), repo=self.REPOSITORY, mandat_id=None)

    def evidence(self, row=None):
        row = self.foreign_receipt() if row is None else row
        return comment(html_url=f"https://github.com/{row['repo']}/pull/643#issuecomment-123",
                       body='Oberoende granskning: ACK ' + HEAD + '\n' +
                       proof.format_receipt(row) + '\n' + sign(row))

    def test_same_public_key_verifies_independent_repo_without_zeus_database(self):
        gh = FakeGitHub()
        gh.repository = self.REPOSITORY
        gh.branch = 'trunk'
        gh.repo_original = gh.repo
        gh.comments = [self.evidence()]

        def repo(path, method='GET', body=None):
            if method == 'GET':
                return dict(pr(), base=dict(ref=gh.branch, repo=dict(full_name=gh.repository)))
            return gh.repo_original(path, method, body)

        gh.repo = repo
        with patch.object(g, 'receipts') as database, patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_PUBLIC_KEY=PUBLIC_KEY):
            self.assertTrue(g.check_pr(gh, 643, None))
            database.assert_not_called()
        self.assertEqual(gh.posts[0]['external_id'], self.REPOSITORY + '#643@' + HEAD)

    def test_receipt_is_bound_to_repo_and_not_zeus_mandate(self):
        row = self.foreign_receipt()
        evidence = self.evidence(row)
        rows = g.comment_receipts(643, HEAD, [evidence], self.REPOSITORY)
        self.assertEqual(len(rows), 1)
        self.assertIn(self.REPOSITORY, g.validate(643, HEAD, rows, [{'filename': 'admin/vercel.json'}],
                                                [evidence], [], PUBLIC_KEY, self.REPOSITORY))
        # Even with the same PR number, head, paths and reviewer key, a repo
        # substitution cannot reuse the cryptographic evidence.
        other = 'Carneteg/Third-Project'
        url = evidence['html_url'].replace(self.REPOSITORY, other)
        with self.assertRaisesRegex(g.Denied, 'signaturen'):
            g.validate(643, HEAD, [dict(rows[0], repo=other, granskning_url=url)],
                       [{'filename': 'admin/vercel.json'}], [dict(evidence, html_url=url)], [], PUBLIC_KEY, other)
        for change in (dict(repo='OtherOwner/repo'), dict(mandat_id=25), dict(mandat_id=False)):
            with self.subTest(change=change), self.assertRaises(proof.InvalidProof):
                proof.message(dict(row, **change))

    def test_unrelated_head_pr_or_repo_receipts_are_not_candidates(self):
        evidence = self.evidence()
        for number, head, repo in ((644, HEAD, self.REPOSITORY), (643, NEW, self.REPOSITORY),
                                   (643, HEAD, g.REPO)):
            self.assertEqual(g.comment_receipts(number, head, [evidence], repo), [])

    def test_fenced_commented_duplicate_or_noncanonical_receipts_are_not_candidates(self):
        evidence = self.evidence()
        line = proof.format_receipt(self.foreign_receipt())
        for replacement in ('```\n' + line + '\n```', '<!--\n' + line + '\n-->',
                            '    ' + line, line + '\n' + line):
            with self.subTest(replacement=replacement[:20]):
                c = dict(evidence, body=evidence['body'].replace(line, replacement))
                self.assertEqual(g.comment_receipts(643, HEAD, [c], self.REPOSITORY), [])
        import base64
        raw = json.dumps(self.foreign_receipt()).encode()  # extra/noncanonical fields
        with self.assertRaises(proof.InvalidProof):
            proof.parse_receipt(proof.RECEIPT_PREFIX + base64.urlsafe_b64encode(raw).decode().rstrip('='))

    def test_signature_is_still_required_for_comment_receipts(self):
        evidence = self.evidence()
        evidence['body'] = evidence['body'].split(proof.PREFIX)[0]
        rows = g.comment_receipts(643, HEAD, [evidence], self.REPOSITORY)
        with self.assertRaisesRegex(g.Denied, 'signerat granskningsbevis'):
            g.validate(643, HEAD, rows, [{'filename': 'admin/vercel.json'}], [evidence], [], PUBLIC_KEY, self.REPOSITORY)

    def test_revoked_generation_does_not_compete_with_a_new_independent_repo_review(self):
        old = self.evidence()
        old['html_url'] += '4'
        current = self.evidence(dict(self.foreign_receipt(), review_generation='2'))
        with patch.dict(g.os.environ, ZEUS_CLAUDE_REVIEW_GENERATION='2'):
            rows = g.comment_receipts(643, HEAD, [old, current], self.REPOSITORY)
            self.assertEqual(len(rows), 1)
            self.assertEqual(rows[0]['review_generation'], '2')
            self.assertIn(self.REPOSITORY, g.validate(643, HEAD, rows, [{'filename': 'admin/vercel.json'}],
                                                     [old, current], [], PUBLIC_KEY, self.REPOSITORY))

    def test_expired_receipt_does_not_block_a_fresh_review_of_the_same_head(self):
        old = dict(self.foreign_receipt(), reviewed_at=utc(0), expires_at=utc(3600))
        comments = [dict(self.evidence(old), html_url=self.evidence(old)['html_url']+'4'), self.evidence()]
        rows = g.comment_receipts(643, HEAD, comments, self.REPOSITORY)
        self.assertEqual(len(rows), 1)
        g.validate(643, HEAD, rows, [{'filename': 'admin/vercel.json'}], comments, [], PUBLIC_KEY, self.REPOSITORY)

    def test_two_current_signed_receipts_remain_ambiguous(self):
        comments = [self.evidence(), dict(self.evidence(), html_url=self.evidence()['html_url']+'4')]
        rows = g.comment_receipts(643, HEAD, comments, self.REPOSITORY)
        with self.assertRaises(g.Denied):
            g.validate(643, HEAD, rows, [{'filename': 'admin/vercel.json'}], comments, [], PUBLIC_KEY, self.REPOSITORY)

    def test_shared_tokens_and_requests_remain_bound_to_one_owned_repo(self):
        with patch.object(g, 'app_jwt', return_value='fixture-jwt'), patch.object(g, 'request', side_effect=[
                {'id': 12, 'slug': g.APP_SLUG}, {'id': 23, 'account': {'login': 'Carneteg'}},
                {'token': 'fixture-token'}]) as request:
            self.assertEqual(g.installation('12', 'fixture', self.REPOSITORY), 'fixture-token')
        self.assertEqual(request.call_args.args[3]['repositories'], ['Another-Project'])
        with patch.object(g, 'request', return_value={}) as request:
            g.GitHub('fixture', self.REPOSITORY).repo('/pulls/643')
            self.assertEqual(request.call_args.args[0], 'https://api.github.com/repos/' + self.REPOSITORY + '/pulls/643')
        for repository in ('OtherOwner/repo', 'Carneteg/../OtherOwner/repo', 'Carneteg/.', 'Carneteg/x?evil=1'):
            with self.subTest(repository=repository), patch.object(g, 'app_jwt') as jwt:
                with self.assertRaises(g.Denied):
                    g.installation('12', 'fixture', repository)
                jwt.assert_not_called()

    def test_non_main_default_branch_is_queried_as_data(self):
        gh = g.GitHub('fixture', self.REPOSITORY, 'release/x&state=closed')
        with patch.object(gh, 'pages', return_value=[]) as pages:
            g.sweep(gh, None)
        self.assertEqual(pages.call_args.args[0], '/pulls?state=open&base=release%2Fx%26state%3Dclosed')

    def test_cli_can_emit_the_public_receipt_for_another_repo(self):
        import sys
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            row = self.foreign_receipt()
            (root / 'receipt').write_text(json.dumps(row))
            (root / 'signature').write_bytes(b'0' * 64)
            output = subprocess.check_output([sys.executable, '-I', str(Path(proof.__file__).resolve()), 'format',
                                              str(root / 'signature'), '--receipt', str(root / 'receipt')]).decode()
        self.assertEqual(proof.parse_receipt(output)['repo'], self.REPOSITORY)
        self.assertEqual(output.splitlines()[-1], proof.format_signature(b'0' * 64))


class RepositoryDiscoveryTests(unittest.TestCase):
    @staticmethod
    def repo(name, branch='main'):
        return {'full_name': name, 'default_branch': branch, 'owner': {'login': name.split('/')[0]}}

    def discover(self, pages):
        prefix = [{'id': 12, 'slug': g.APP_SLUG}, {'id': 23, 'account': {'login': 'Carneteg'}},
                  {'token': 'fixture-discovery-token'}]
        return patch.object(g, 'request', side_effect=prefix + pages + [{}])

    def test_only_metadata_permission_for_discovery_and_token_revoked(self):
        rows = [self.repo(g.REPO), self.repo('Carneteg/Another-Project', 'trunk')]
        with patch.object(g, 'app_jwt', return_value='fixture'), self.discover([
                {'repositories': rows, 'total_count': 2}]) as request:
            self.assertEqual(g.repositories('12', 'fixture'), [('Carneteg/Another-Project', 'trunk'), (g.REPO, 'main')])
        self.assertEqual(request.call_args_list[2].args[3], {'permissions': {'metadata': 'read'}})
        self.assertEqual(request.call_args.args, ('https://api.github.com/installation/token', 'fixture-discovery-token', 'DELETE', None))

    def test_all_pages_are_required_and_count_must_remain_stable(self):
        first = [self.repo(g.REPO)] + [self.repo('Carneteg/repo-' + str(n)) for n in range(99)]
        second = [self.repo('Carneteg/last')]
        with patch.object(g, 'app_jwt', return_value='fixture'), self.discover([
                {'repositories': first, 'total_count': 101}, {'repositories': second, 'total_count': 101}]) as request:
            self.assertEqual(len(g.repositories('12', 'fixture')), 101)
        self.assertIn('page=2', request.call_args_list[4].args[0])
        with patch.object(g, 'app_jwt', return_value='fixture'), self.discover([
                {'repositories': first, 'total_count': 101}, {'repositories': second, 'total_count': 102}]) as request:
            with self.assertRaises(g.Denied):
                g.repositories('12', 'fixture')
        self.assertIn('/installation/token', request.call_args.args[0])

    def test_partial_foreign_duplicate_or_wrong_central_branch_fails_and_revokes(self):
        for rows, count in (([self.repo(g.REPO)], 2), ([self.repo('OtherOwner/repo')], 1),
                            ([self.repo(g.REPO)] * 2, 2), ([self.repo(g.REPO, 'trunk')], 1),
                            ([self.repo('Carneteg/repo')], 1)):
            with self.subTest(rows=rows), patch.object(g, 'app_jwt', return_value='fixture'), self.discover([
                    {'repositories': rows, 'total_count': count}]) as request:
                with self.assertRaises(g.Denied):
                    g.repositories('12', 'fixture')
                self.assertIn('/installation/token', request.call_args.args[0])

    def test_main_is_central_only_and_continues_after_one_repo_failure(self):
        with patch.dict(g.os.environ, GITHUB_REPOSITORY=g.REPO, GITHUB_REF='refs/heads/main',
                        ZEUS_REVIEW_APP_ID='12', ZEUS_REVIEW_APP_KEY='fixture', SUPABASE_SERVICE_ROLE_KEY='db-fixture',
                        ZEUS_CLAUDE_REVIEW_PUBLIC_KEY=PUBLIC_KEY), \
                patch.object(g, 'repositories', return_value=[('Carneteg/A', 'trunk'), (g.REPO, 'main')]), \
                patch.object(g, 'installation', side_effect=['a-fixture', 'z-fixture']) as install, \
                patch.object(g.GitHub, 'call', return_value={}) as revoke, \
                patch.object(g, 'sweep', side_effect=[g.Denied('sensitive-provider-error'), None]) as sweep:
            with self.assertRaises(g.Denied):
                g.main()
        self.assertEqual(install.call_count, 2)
        self.assertEqual([c.args[1] for c in sweep.call_args_list], [None, 'db-fixture'])
        self.assertEqual([c.args[:2] for c in revoke.call_args_list], [('/installation/token', 'DELETE')] * 2)
        with patch.dict(g.os.environ, GITHUB_REPOSITORY='Carneteg/A', GITHUB_REF='refs/heads/main'), \
                patch.object(g, 'repositories') as discover:
            with self.assertRaises(g.Denied):
                g.main()
            discover.assert_not_called()


class SweepRegressionTests(unittest.TestCase):
    def test_expired_evidence_downgrades_a_retried_success_patch(self):
        gh = FakeGitHub()
        body = {'status': 'completed', 'conclusion': 'success'}
        with patch.object(gh, 'repo', side_effect=[g.Denied('fixture'), {}]) as write, \
                patch.object(g.time, 'sleep'), \
                patch.object(g, 'validate', side_effect=['valid', g.Denied('Beviset löpte ut')]) as validate:
            self.assertEqual(g.complete_check(gh, 99, body, validate), 'failure')
        self.assertEqual(write.call_args_list[0].args[2]['conclusion'], 'success')
        self.assertEqual(write.call_args_list[1].args[2]['conclusion'], 'failure')

    def test_publication_failure_does_not_leave_other_prs_unchecked(self):
        gh = FakeGitHub()
        gh.pages = lambda path: [pr(), dict(pr(NEW), number=644)]
        with patch.object(g, 'check_pr', side_effect=[g.Denied('fixture'), False]) as check:
            with self.assertRaises(g.Denied):
                g.sweep(gh, 'fixture')
        self.assertEqual([call.args[1] for call in check.call_args_list], [643, 644])

    def test_malformed_pr_does_not_abort_other_prs(self):
        gh = FakeGitHub()
        gh.pages = lambda path: [dict(pr(), number=None), dict(pr(NEW), number=644)]
        with patch.object(g, 'check_pr', return_value=False) as check:
            with self.assertRaises(g.Denied):
                g.sweep(gh, 'fixture')
        self.assertEqual(check.call_args.args[1], 644)

    def test_completion_patch_retries_same_check_with_bounded_backoff(self):
        gh = FakeGitHub()
        body = {'status': 'completed', 'conclusion': 'failure'}
        with patch.object(gh, 'repo', side_effect=[g.Denied('fixture'), {}]) as write, patch.object(g.time, 'sleep') as sleep:
            g.complete_check(gh, 99, body)
        self.assertEqual(write.call_count, 2)
        self.assertEqual(write.call_args_list[0], write.call_args_list[1])
        sleep.assert_called_once_with(0.2)

    def test_exhausted_completion_is_reported_without_sensitive_error(self):
        gh = FakeGitHub()
        with patch.object(gh, 'repo', side_effect=RuntimeError('secret')) as write, patch.object(g.time, 'sleep') as sleep:
            with self.assertRaises(g.Denied) as raised:
                g.complete_check(gh, 99, {'status': 'completed', 'conclusion': 'failure'})
        self.assertEqual(write.call_count, 3)
        self.assertEqual(sleep.call_count, 2)
        self.assertNotIn('secret', str(raised.exception))
