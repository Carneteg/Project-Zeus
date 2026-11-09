"""#681 acceptance: quality readiness and owner authority are different gates."""
import copy
import unittest
from scripts import kvalitet as k

HEAD = 'a' * 40


def receipt(risk='lag'):
    return {'version': 1, 'policy_version': k.POLICY, 'head_sha': HEAD, 'riskklass': risk,
            'kontroller': {name: True for name in k.KRAV['kritisk']},
            'riskdokumentation': 'Isolerat prov med återställningsbevis; ägarbeslut prövas separat.',
            'blockerande_fynd': False}


def runs():
    return [{'id': i + 1, 'head_sha': HEAD, 'name': name, 'app': {'id': 15368},
             'status': 'completed', 'conclusion': 'success'}
            for i, name in enumerate((*k.REQUIRED, k.ANALYS))]


class RiskbaseradKvalitet(unittest.TestCase):
    def test_four_classes_pass_without_any_ai_field(self):
        for risk in k.RISKER:
            with self.subTest(risk=risk):
                r = receipt(risk)
                self.assertTrue(k.giltig(r, HEAD))
                self.assertEqual(k.tillaten(r, HEAD), risk != 'kritisk')
                self.assertTrue(k.tillaten(r, HEAD, agarbeslut=True))

    def test_every_required_check_really_blocks(self):
        for risk in k.RISKER:
            for check in k.KRAV[risk]:
                for bad in (False, None, 0, 1, 'true', [], {}):
                    with self.subTest(risk=risk, check=check, bad=bad):
                        r = receipt(risk);r['kontroller'][check] = bad
                        self.assertFalse(k.giltig(r, HEAD))

    def test_red_ci_high_critical_wrong_head_unknown_policy_block(self):
        for patch in ({'head_sha': 'b'*40}, {'policy_version': 'old'}, {'version': True}, {'version': 1.0},
                      {'blockerande_fynd': True}, {'blockerande_fynd': None}, {'riskklass': 'BK-A'}):
            self.assertFalse(k.giltig({**receipt(), **patch}, HEAD))
        for risk in ('hog', 'kritisk'):
            self.assertFalse(k.giltig({**receipt(risk), 'riskdokumentation': ''}, HEAD))
            self.assertFalse(k.giltig({**receipt(risk), 'riskdokumentation': '\t123456789\t'}, HEAD))

    def test_critical_owner_and_existing_owner_gate_cannot_be_skipped(self):
        self.assertFalse(k.tillaten(receipt('kritisk'), HEAD, agarbeslut=False))
        self.assertFalse(k.tillaten(receipt('lag'), HEAD, agare_kravs=True))
        self.assertFalse(k.tillaten(receipt('kritisk'), HEAD, agarbeslut='ja'))
        self.assertTrue(k.tillaten(receipt('lag'), HEAD, agare_kravs=True, agarbeslut=True))

    def test_risk_floor_preserves_protected_paths_and_renames(self):
        for files, protected, expected in [
            ([{'filename': 'docs/usage.md'}], [], 'lag'),
            ([{'filename': 'tests/test_flow.py'}], [], 'medel'),
            ([{'filename': 'sites-admin/app.js'}], [], 'hog'),
            ([{'filename': 'AGENTS.md'}], ['AGENTS.md'], 'kritisk'),
            ([], [], 'kritisk'), ([{'filename': '../README.md'}], [], 'kritisk'),
            ([{'filename': 'docs/x.md', 'status': 'renamed'}], [], 'kritisk'),
            ([{'filename': 'docs/x.md', 'previous_filename': 'unknown/executable'}], [], 'kritisk')]:
            self.assertEqual(k.riskklass(files, protected), expected)

    def test_ci_producer_requires_same_head_real_actions_and_all_checks(self):
        files = [{'filename': 'sites-admin/main.js'}]
        r = k.fran_ci(files, runs(), HEAD, ci_gron=True)
        self.assertTrue(k.giltig(r, HEAD))
        self.assertFalse(r['kontroller']['isolerad_provning'])
        for mutation in ('red', 'wrong_head', 'fake_app', 'missing', 'pending'):
            rs = copy.deepcopy(runs())
            if mutation == 'red': rs[0]['conclusion'] = 'failure'
            if mutation == 'wrong_head': rs[0]['head_sha'] = 'b'*40
            if mutation == 'fake_app': rs[0]['app']['id'] = 42
            if mutation == 'missing': rs.pop()
            if mutation == 'pending': rs[0]['status'] = 'in_progress'
            self.assertFalse(k.giltig(k.fran_ci(files, rs, HEAD, ci_gron=True), HEAD), mutation)

    def test_ai_ack_never_substitutes_a_missing_test_or_rollback(self):
        r = k.fran_ci([{'filename': 'AGENTS.md'}], runs(), HEAD, protected=['AGENTS.md'], ci_gron=True)
        r['ack_sha'] = HEAD;r['granskning'] = 'klar';r['agarbeslut'] = True
        self.assertFalse(k.giltig(r, HEAD))
        self.assertFalse(k.tillaten(r, HEAD, agarbeslut=True))

    def test_newer_failed_job_wins_over_old_success(self):
        rs = runs();rs.append({**rs[0], 'id': 1000, 'conclusion': 'failure'})
        self.assertFalse(k.giltig(k.fran_ci([{'filename': 'docs/x.md'}], rs, HEAD, ci_gron=True), HEAD))

if __name__ == '__main__':
    unittest.main()
