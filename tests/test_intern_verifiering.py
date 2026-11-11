"""#681: adversarial tests for the internal receipt path, no model/API access."""
import copy
import types
import unittest
from unittest import mock
from cloud import intern_verifiering as v
from scripts import kvalitet as k

TASK = '11111111-1111-4111-8111-111111111111'
WORKER = '22222222-2222-4222-8222-222222222222'
RECEIPT = '33333333-3333-4333-8333-333333333333'
HEAD = 'a'*40


def source():
    return {'version': 1, 'policy_version': v.VERSION, 'task_id': TASK, 'kravversion': 1,
            'kravhash': 'b'*64, 'kriterier': ['Kunden kan spara.', 'Andra projekt nekas.'],
            'riskklass_min': 'hog', 'tidigare_fynd': []}


def proof():
    return {'version': 1, 'verifierare_version': v.VERSION, 'task_id': TASK, 'head_sha': HEAD,
            'kravversion': 1, 'kravhash': 'b'*64,
            'filer': ['app.py'],
            'kvalitet': {'version': 1, 'policy_version': k.POLICY, 'head_sha': HEAD, 'riskklass': 'hog',
                         'kontroller': {x: True for x in k.KRAV['hog']}, 'blockerande_fynd': False,
                         'riskdokumentation': 'Sparning och projektisolering prövade med negativa kontrollfall.'},
            'tester': [{'id': 'tests.Save.test_save', 'ok': True, 'kord': True},
                       {'id': 'tests.Security.test_other_project', 'ok': True, 'kord': True}],
            'kriterier': [{'kriterium': 'Kunden kan spara.', 'prov_ids': ['tests.Save.test_save']},
                         {'kriterium': 'Andra projekt nekas.', 'prov_ids': ['tests.Security.test_other_project']}],
            'verifierade_tillagg': []}


class Client:
    def __init__(self):
        self.calls = [];self.claim_valid = True;self.requirements_valid = True
        self.result = {'granskning_id': RECEIPT, 'godkand': True, 'oberoende': False, 'verifieringssatt': 'intern'}
    def rpc(self, name, args):
        self.calls.append((name, args))
        def execute():
            if name.endswith('_underlag'):
                return types.SimpleNamespace(data=source())
            if not self.claim_valid or not self.requirements_valid:
                raise PermissionError('claim/requirements changed')
            return types.SimpleNamespace(data=copy.deepcopy(self.result))
        return types.SimpleNamespace(execute=execute)


class Tree:
    base = 'c'*40
    def git(self, *args):
        if args != ('diff', '--no-renames', '--name-only', '-z', self.base, HEAD):
            raise AssertionError('Diff must include old and new rename paths')
        return 'app.py\0'


class InternVerifiering(unittest.TestCase):
    def test_complete_real_test_mapping_reaches_only_service_receipt_rpc(self):
        client = Client()
        callback = v.make_verifierare(client, TASK, WORKER, lambda *a: proof())
        self.assertEqual(callback(Tree(), HEAD, ['app.py'], {'ok': True})['granskning_id'], RECEIPT)
        self.assertEqual([c[0] for c in client.calls], ['zeus_intern_verifiering_underlag', 'zeus_intern_verifiering_spara'])
        self.assertNotIn('p_godkand', client.calls[-1][1])

    def test_green_aggregate_does_not_prove_a_missing_locked_criterion(self):
        for change in ('missing', 'renamed', 'duplicate', 'unknown_test', 'not_run', 'failed', 'true_string'):
            p = proof()
            if change == 'missing': p['kriterier'].pop()
            if change == 'renamed': p['kriterier'][0]['kriterium'] = 'Nästan samma mål'
            if change == 'duplicate': p['kriterier'][1] = p['kriterier'][0]
            if change == 'unknown_test': p['kriterier'][0]['prov_ids'] = ['not.executed']
            if change == 'not_run': p['tester'][0]['kord'] = False
            if change == 'failed': p['tester'][0]['ok'] = False
            if change == 'true_string': p['tester'][0]['ok'] = 'true'
            with self.subTest(change=change), self.assertRaises(v.Verifieringsfel):
                v.validate_manifest(p, source(), HEAD)

    def test_wrong_task_sha_requirement_version_hash_cannot_be_reused(self):
        for field, value in [('task_id', WORKER), ('head_sha', 'c'*40), ('kravversion', 2),
                             ('kravversion', True), ('kravhash', 'c'*64), ('version', True),
                             ('verifierare_version', 'unknown')]:
            p = proof();p[field] = value
            with self.subTest(field=field), self.assertRaises(v.Verifieringsfel):
                v.validate_manifest(p, source(), HEAD)

    def test_owner_and_ai_assertions_cannot_replace_critical_proof(self):
        p = proof();p['kvalitet']['riskklass'] = 'kritisk'
        p['kvalitet']['kontroller'].update({'isolerad_provning': True, 'rollback': True})
        with self.assertRaises(v.Verifieringsfel): v.validate_manifest(p, source(), HEAD)
        p = proof();p['agarbeslut'] = True
        with self.assertRaises(v.Verifieringsfel): v.validate_manifest(p, source(), HEAD)

    def test_low_risk_cannot_override_database_risk_floor(self):
        p = proof();p['kvalitet']['riskklass'] = 'lag'
        with self.assertRaises(v.Verifieringsfel): v.validate_manifest(p, source(), HEAD)

    def test_method_change_does_not_clear_old_findings_or_confirm_additions(self):
        s = source();s['tidigare_fynd'] = ['Old security flaw']
        with self.assertRaises(v.Verifieringsfel): v.validate_underlag(s, TASK)
        p = proof();p['verifierade_tillagg'] = [1]
        with self.assertRaises(v.Verifieringsfel): v.validate_manifest(p, source(), HEAD)

    def test_changed_claim_or_requirements_is_checked_again_by_database(self):
        for field in ('claim_valid', 'requirements_valid'):
            client = Client()
            def run(*args):
                setattr(client, field, False)
                return proof()
            callback = v.make_verifierare(client, TASK, WORKER, run)
            with self.assertRaises(PermissionError): callback(Tree(), HEAD, [], {'ok': True})

    def test_no_database_write_on_incomplete_proof_or_absent_runner(self):
        with self.assertRaises(v.Verifieringsfel): v.make_verifierare(Client(), TASK, WORKER, None)
        client = Client()
        cb = v.make_verifierare(client, TASK, WORKER, lambda *a: {'ok': True})
        with self.assertRaises(v.Verifieringsfel): cb(Tree(), HEAD, [], {'ok': True})
        self.assertEqual(len(client.calls), 1)

    def test_database_never_masquerades_as_independent_ai(self):
        for patch in ({'oberoende': True}, {'verifieringssatt': 'ai'}, {'godkand': False}, {'granskning_id': 'bad'}):
            client = Client();client.result.update(patch)
            cb = v.make_verifierare(client, TASK, WORKER, lambda *a: proof())
            with self.assertRaises(v.Verifieringsfel): cb(Tree(), HEAD, [], {})

    def test_invalid_scope_duplicate_ids_and_extra_fields_are_rejected(self):
        for change in ('duplicate_test', 'extra', 'nan', 'empty_refs'):
            p = proof()
            if change == 'duplicate_test': p['tester'].append(p['tester'][0])
            if change == 'extra': p['sammanfattning'] = 'unverified model prose'
            if change == 'nan': p['version'] = float('nan')
            if change == 'empty_refs': p['kriterier'][0]['prov_ids'] = []
            with self.subTest(change=change), self.assertRaises(v.Verifieringsfel):
                v.validate_manifest(p, source(), HEAD)

    def test_existing_worker_delivery_accepts_internal_receipt_without_a_model(self):
        # Import the repository's standard dependency stubs, then exercise the
        # actual worker delivery function, not a reimplementation of it.
        from tests.test_granskning import worker
        client = Client()
        original_rpc = client.rpc
        def rpc(name, args):
            if name == 'zeus_sidoeffekt_borja': data = {'forsta': False}
            elif name == 'zeus_leverans_kvittera': data = {'levererad': True, 'kvitto_id': RECEIPT}
            else: return original_rpc(name, args)
            return types.SimpleNamespace(execute=lambda: types.SimpleNamespace(data=data))
        client.rpc = rpc
        class Delivery(Tree):
            branch = 'zeus/b-' + TASK[:8]
            def commit(self): return HEAD, ['app.py']
            def run_tests(self): return {'ok': True, 'antal': 2, 'misslyckade': 0}
        callback = worker.make_intern_verifierare(client, {'id': TASK}, WORKER, lambda *a: proof())
        with mock.patch.object(worker, 'registrera_utfall'), \
             mock.patch.object(worker, 'mutationstest_bygge', side_effect=lambda c,t,l,s,test,st: test):
            result = worker.leverera_bygge(client, TASK, Delivery(), granskare=callback)
        self.assertIn('intern verifiering', result)
        self.assertNotIn('samma leverantör', result)
        self.assertNotIn('oberoende', result)

    def test_changed_files_and_protected_renames_cannot_be_hidden(self):
        p = proof()
        with self.assertRaises(v.Verifieringsfel): v.validate_manifest(p, source(), HEAD, ['other.py'])
        for path in ('AGENTS.md', 'docs/zeus/KVALITET.md', 'scripts/merge_vakt.py', '../app.py'):
            p = proof();p['filer'] = [path]
            with self.subTest(path=path), self.assertRaises(v.Verifieringsfel):
                v.validate_manifest(p, source(), HEAD)
        class Renamed(Tree):
            def git(self, *args): return 'AGENTS.md\0app.py\0'
        client = Client()
        cb = v.make_verifierare(client, TASK, WORKER, lambda *a: proof())
        with self.assertRaises(v.Verifieringsfel): cb(Renamed(), HEAD, ['app.py'], {})
        self.assertEqual(len(client.calls), 1)

if __name__ == '__main__': unittest.main()
