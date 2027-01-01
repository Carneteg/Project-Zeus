"""Hash/order/rollback regressions for the existing deployment path. Offline."""
import hashlib
import json
import re
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest import mock
from unittest.mock import patch

from scripts import zeus_drift_godkand as z
from tests.test_zeus_drift_godkand import FakeApi, korning

ROOT = Path(__file__).resolve().parents[1]


class Package699(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        (self.root / 'scripts/driftpaket').mkdir(parents=True)
        (self.root / 'supabase/migrations').mkdir(parents=True)
        self.testfile = self.root / 'scripts/driftpaket/scheduler_278_281.sql'
        shutil.copyfile(ROOT / 'scripts/driftpaket/scheduler_278_281.sql', self.testfile)
        self.sql = 'select 1;\n'
        (self.root / 'supabase/migrations/278_fixture.sql').write_text(self.sql)
        self.entry = {'sql_sha256': hashlib.sha256(self.sql.encode()).hexdigest(), 'kraver': [],
                      'testfil': 'scripts/driftpaket/scheduler_278_281.sql',
                      'test_sha256': hashlib.sha256(self.testfile.read_bytes()).hexdigest(),
                      'sjalvtester': ['zeus_selftest_drift_scheduler_278'],
                      'antal': {'zeus_selftest_drift_scheduler_278': 12}}
        self.save()

    def save(self):
        (self.root / 'scripts/driftpaket/699.json').write_text(json.dumps({'migrationer': {'278': self.entry}}))

    def test_split_option_is_strict_and_hash_bound(self):
        old = self.plan()[0]['paket_sha256']
        self.entry['delade_sjalvtester'] = True
        self.save()
        p = self.plan()[0]
        self.assertTrue(p['delade_sjalvtester'])
        self.assertNotEqual(old, p['paket_sha256'])
        for invalid in ('true', 1, [], None):
            self.entry['delade_sjalvtester'] = invalid
            self.save()
            with self.assertRaises(z.Stopp): self.plan()

    def split_plan(self):
        p = self.plan()[0]
        p.update(sjalvtester=['zeus_selftest_first', 'zeus_selftest_second', 'zeus_selftest_last'],
                 antal=None, testtext='', delade_sjalvtester=True)
        return p

    def test_per_request_budget_reproduces_batch_failure_then_all_suites_pass(self):
        class BoundedApi(FakeApi):
            def __call__(self, url, method='GET', headers=None, body=None, timeout=0):
                if url.endswith('/database/query') and len(re.findall(
                        r'from public\.zeus_selftest_\w+\(\)', body['query'])) > 1:
                    return 0, {'message': 'TimeoutError'}
                return super().__call__(url, method, headers, body, timeout)
        p = self.split_plan()
        api = BoundedApi()
        runner, _ = korning(api)
        p['delade_sjalvtester'] = False
        with self.assertRaisesRegex(z.Stopp, 'torrkörningen'):
            runner.en(p, 'fixture', (13, 0, 145, 1, 0), {})
        self.assertFalse(api.applicerat)
        p['delade_sjalvtester'] = True
        api = BoundedApi()
        runner, _ = korning(api)
        runner.en(p, 'fixture', (13, 0, 145, 1, 0), {})
        self.assertEqual(len(api.applicerat), 1)
        queries = [b['query'] for url, _, _, b in api.anrop if url.endswith('/database/query')
                   and 'from public.zeus_selftest_' in b['query']]
        self.assertEqual(len(queries), 6)
        for q in queries:
            self.assertTrue(q.startswith('begin;\n' + z.TX_SPARA))
            self.assertTrue(q.endswith('rollback;'))
            self.assertEqual(len(re.findall(r'from public\.zeus_selftest_\w+\(\)', q)), 1)
            self.assertNotIn('statement_timeout', q)
        self.assertTrue(all(p['text'] in q for q in queries[:3]))
        self.assertEqual(api.applicerat[0][0]['query'], z.korttext(p['text'], '278', runner.run_id))
        self.assertTrue(z.alla_godkanda(runner.kvitton[0]['sjalvtest'], p['sjalvtester']))

    def test_split_failure_stops_later_suites_and_apply(self):
        class FailingApi(FakeApi):
            def __call__(self, url, method='GET', headers=None, body=None, timeout=0):
                if url.endswith('/database/query') and 'from public.zeus_selftest_second()' in body['query']:
                    self.torr_fel = 'zeus_selftest_second'
                return super().__call__(url, method, headers, body, timeout)
        api = FailingApi()
        runner, _ = korning(api)
        with self.assertRaisesRegex(z.Stopp, 'torrkörningen'):
            runner.en(self.split_plan(), 'fixture', (13, 0, 145, 1, 0), {})
        self.assertFalse(api.applicerat)
        self.assertFalse(any('from public.zeus_selftest_last()' in str(b) for _, _, _, b in api.anrop))

    def test_split_broken_transaction_remains_unknown_and_never_applies(self):
        api = FakeApi()
        api.torr_tx_bruten = True
        runner, _ = korning(api)
        with self.assertRaisesRegex(z.Stopp, 'bröt sin transaktion'):
            runner.en(self.split_plan(), 'fixture', (13, 0, 145, 1, 0), {})
        self.assertFalse(api.applicerat)
        self.assertTrue(runner.kvitton[0]['utfall_okant'])

    def test_split_postflight_failure_records_installed_but_not_verified(self):
        class PostFailure(FakeApi):
            def __call__(self, url, method='GET', headers=None, body=None, timeout=0):
                if url.endswith('/database/query'):
                    sql = body['query']
                    if 'zeus_drift_sjalvtest_' in sql and 'from public.zeus_selftest_second()' in sql:
                        self.torr_fel = 'zeus_selftest_second'
                return super().__call__(url, method, headers, body, timeout)
        api = PostFailure()
        runner, _ = korning(api)
        with self.assertRaisesRegex(z.Stopp, 'självtesterna i drift'):
            runner.en(self.split_plan(), 'fixture', (13, 0, 145, 1, 0), {})
        self.assertEqual(len(api.applicerat), 1)
        self.assertTrue(runner.kvitton[0]['md5_ok'])
        self.assertFalse(runner.kvitton[0].get('sjalvtest_ok', False))
        self.assertTrue(runner.kvitton[0]['stopp'])
        self.assertFalse(any('zeus_drift_sjalvtest_' in str(b) and
                             'from public.zeus_selftest_last()' in str(b)
                             for _, _, _, b in api.anrop))

    def plan(self, installed=()):
        # Approval fixture only; no DRIFT_JA file is created or altered.
        with patch.object(z, 'las_drift_ja', return_value={'278': 'fixture'}):
            return z.forbered(['278'], {'i_drift': list(installed), 'ej_i_drift': ['278']}, self.root)

    def test_preparation_binds_tests_and_expected_count(self):
        p = self.plan()[0]
        self.assertEqual(p['sjalvtester'], ['zeus_selftest_drift_scheduler_278'])
        self.assertEqual(p['antal'], {'zeus_selftest_drift_scheduler_278': 12})
        self.assertEqual(p['text'], self.sql)
        self.assertIn('test_sha256', z.plan_till_json([p]))
        self.assertIn('paket_sha256', z.plan_till_json([p]))

    def test_sql_or_test_hash_mismatch_stops(self):
        for field in ('sql_sha256', 'test_sha256'):
            with self.subTest(field=field):
                old = self.entry[field]
                self.entry[field] = '0' * 64
                self.save()
                with self.assertRaises(z.Stopp): self.plan()
                self.entry[field] = old

    def test_package_requires_dependencies(self):
        self.entry['kraver'] = ['277']
        self.save()
        with self.assertRaisesRegex(z.Stopp, '278 kräver 277'): self.plan()
        self.assertEqual(self.plan(installed=['277'])[0]['kraver'], ['277'])

    def test_sidecar_commit_or_unbound_function_stops(self):
        self.testfile.write_text('commit;\n' + self.testfile.read_text())
        self.entry['test_sha256'] = hashlib.sha256(self.testfile.read_bytes()).hexdigest()
        self.save()
        with self.assertRaisesRegex(z.Stopp, 'transaktionskontroll'): self.plan()
        shutil.copyfile(ROOT / 'scripts/driftpaket/scheduler_278_281.sql', self.testfile)
        self.entry['test_sha256'] = hashlib.sha256(self.testfile.read_bytes()).hexdigest()
        self.entry['sjalvtester'] = ['zeus_selftest_not_defined']
        self.save()
        with self.assertRaises(z.Stopp): self.plan()

    def test_path_escape_and_symlink_stop(self):
        self.entry['testfil'] = 'scripts/driftpaket/../../../outside.sql'
        self.save()
        with self.assertRaises(z.Stopp): self.plan()
        self.entry['testfil'] = 'scripts/driftpaket/scheduler_278_281.sql'
        self.save()
        self.testfile.unlink()
        self.testfile.symlink_to(ROOT / 'scripts/driftpaket/scheduler_278_281.sql')
        with self.assertRaises(z.Stopp): self.plan()

    def test_expected_count_is_exact_and_validated(self):
        p = self.plan()[0]
        sql = z.torrkorning_sql(p['testtext'], p['sjalvtester'], 'ok', 'fel', forvantat=p['antal'])
        self.assertIn('if n <> 12 then', sql)
        for n in (0, True, '12', 1001):
            self.entry['antal']['zeus_selftest_drift_scheduler_278'] = n
            self.save()
            with self.assertRaises(z.Stopp): self.plan()

    def test_real_execution_path_keeps_sidecar_out_of_apply(self):
        p = self.plan()[0]
        api = FakeApi()
        runner, _ = korning(api)
        runner.en(p, 'Carneteg', (13, 0, 145, 1, 0), {})
        self.assertEqual(len(api.applicerat), 1)
        self.assertEqual(api.applicerat[0][0]['query'], z.korttext(self.sql, '278', runner.run_id))
        queries = [body['query'] for url, method, headers, body in api.anrop if url.endswith('/database/query')]
        wrapped = [q for q in queries if 'create function public.zeus_drift_scheduler_probe_699' in q]
        self.assertEqual(len(wrapped), 2)  # rollback dry-run AND rollback post-test
        for sql in wrapped:
            self.assertTrue(sql.startswith('begin;'))
            self.assertTrue(sql.endswith('rollback;'))
            self.assertIn(z.TX_SPARA, sql)
            self.assertIn('if n <> 12 then', sql)
        receipts = z.kvitton_till_json(runner.kvitton)
        self.assertEqual(z.kvitton_fran_json(receipts)[0]['test_sha256'], p['test_sha256'])
        self.assertIn(p['test_sha256'], z.status_rad(runner.kvitton[0]))
        broken = json.loads(receipts)
        broken[0]['test_sha256'] = 'untrusted fixture'
        with self.assertRaisesRegex(z.Stopp, 'test_sha256'):
            z.kvitton_fran_json(json.dumps(broken))

    def test_frozen_dependency_order(self):
        package = json.loads((ROOT / 'scripts/driftpaket/699.json').read_text())['migrationer']
        self.assertEqual(package['279']['kraver'], ['278'])
        self.assertEqual(package['280']['kraver'], ['279'])
        self.assertEqual(package['281']['kraver'], ['278', '279', '280'])
        self.assertEqual(z.driftpaket('278', hashlib.sha256(z.migrationsfil('278').read_bytes()).hexdigest(), ROOT)['antal'],
                         {'zeus_selftest_drift_scheduler_278': 12})

    def test_baseline_270_has_hash_bound_probe_and_actual_recovery(self):
        # Paketkontraktet ska prövas även efter att driftkvittot flyttat 270.
        status = json.loads((ROOT / 'supabase/migrations/STATUS.json').read_text(encoding='utf-8'))
        status['i_drift'] = [n for n in status.get('i_drift') or [] if n != '270']
        status['ej_i_drift'] = sorted(set(status.get('ej_i_drift') or []) | {'270'})
        plan = z.forbered(['270'], status=status)[0]
        self.assertEqual(plan['sha256'], 'fa8319fa453c049271cd4cbb15b22cbc32079e4f4e8dfd750dc4cea1ee41ba7e')
        self.assertEqual(plan['kraver'], ['237', '265'])
        self.assertEqual(plan['sjalvtester'], ['zeus_selftest_drift_baslinje_270'])
        self.assertEqual(plan['antal'], {'zeus_selftest_drift_baslinje_270': 12})
        self.assertFalse(z.transaktionskontroll(plan['testtext']))
        self.assertNotRegex(plan['testtext'], r'(?im)^\s*set\s+(?:local\s+)?session\s+authorization')
        recovery = json.loads((ROOT / 'docs/reviews/RECOVERY-270-2026-11-11.json').read_text(encoding='utf-8'))
        self.assertEqual(hashlib.sha256(recovery['query'].encode()).hexdigest(), recovery['query_sha256'])
        self.assertFalse(z.transaktionskontroll(recovery['query']))
        self.assertIn('unknown installed body', recovery['query'])
        self.assertIn('unknown metadata', recovery['query'])
        self.assertIn('changed trigger definition', recovery['query'])
        self.assertNotRegex(recovery['query'].lower(), r'\b(?:delete|truncate)\b')

    def test_454_engangsrattning_har_hashbundet_lasprov(self):
        # 454 skapar inget eget självtest; paketet ger ett rollbackbundet läsprov utan att SQL-filen (och drift-ja:t) ändras.
        status = json.loads((ROOT / 'supabase/migrations/STATUS.json').read_text(encoding='utf-8'))
        status['i_drift'] = [n for n in status.get('i_drift') or [] if n != '454']
        status['ej_i_drift'] = sorted(set(status.get('ej_i_drift') or []) | {'454'})
        plan = z.forbered(['454'], status=status)[0]
        self.assertEqual(plan['sha256'], 'b64d4da912bb32b944f46a1e181f085bc1bfb9a349ad3ad4f21361f988a3887d')
        self.assertEqual(plan['kraver'], ['431', '433'])
        self.assertEqual(plan['sjalvtester'], ['zeus_selftest_pro_forslag_454'])
        self.assertEqual(plan['antal'], {'zeus_selftest_pro_forslag_454': 3})
        self.assertFalse(z.transaktionskontroll(plan['testtext']))
        self.assertNotRegex(plan['testtext'].lower(), r'\b(?:insert|update|delete|truncate|session\s+authorization)\b')

    def test_487_rapport_har_hashbundet_lasprov(self):
        # 487 skapar inget eget självtest; paketet ger ett rollbackbundet katalogprov utan att SQL-filen (och drift-ja:t)
        # ändras. Provet anropar inte rapporten och skriver inget.
        # Läget läses som i flödet, utan 487 i drift (487 i drift 2026-12-19, kvitto run 50528421974).
        status = z.migrationsstatus.las(ROOT)
        status['i_drift'] = [n for n in status.get('i_drift') or [] if n != '487']
        status['ej_i_drift'] = sorted(set(status.get('ej_i_drift') or []) | {'487'})
        plan = z.forbered(['487'], status=status)
        self.assertEqual(plan[0]['sha256'], hashlib.sha256((ROOT / 'supabase/migrations/487_besok_utan_prov.sql').read_bytes()).hexdigest())
        self.assertEqual(plan[0]['sjalvtester'], ['zeus_selftest_rapport_487'])
        self.assertEqual(plan[0]['antal'], {'zeus_selftest_rapport_487': 4})
        self.assertNotRegex(plan[0]['testtext'].lower(), r'\b(?:insert|update|delete|truncate|perform)\b')

    def test_536_supportprov_har_hashbundet_prov(self):
        # 536 skapar inget eget självtest; paketet ger fyra kontroller i provtransaktionen utan att SQL-filen (och
        # drift-ja:t) ändras.
        status = z.migrationsstatus.las(ROOT)
        status['i_drift'] = [n for n in status.get('i_drift') or [] if n != '536']
        status['ej_i_drift'] = sorted(set(status.get('ej_i_drift') or []) | {'536'})
        plan = z.forbered(['536'], status=status)[0]
        self.assertEqual(plan['kraver'], ['531'])
        self.assertEqual(plan['sjalvtester'], ['zeus_selftest_supportprov_godkannande_536'])
        self.assertEqual(plan['antal'], {'zeus_selftest_supportprov_godkannande_536': 4})
        self.assertNotIn('zeus_selftest_supportprov_godkannande_536', plan['text'])
        ja = json.loads((ROOT / 'supabase/migrations/DRIFT_JA.json').read_text(encoding='utf-8'))['migrationer']['536']
        self.assertEqual(plan['sha256'], ja['sql_sha256'])
        self.assertEqual(hashlib.sha256((ROOT / 'supabase/rollback/536_supportprov_godkannande.sql').read_bytes()).hexdigest(),
                         ja['rollback_sha256'])

    def test_537_supportprov_har_hashbundet_prov(self):
        rad = json.loads((ROOT / 'scripts/driftpaket/699.json').read_text(encoding='utf-8'))['migrationer']['537']
        self.assertEqual(rad['kraver'], ['531', '536'])
        self.assertEqual(rad['antal'], {'zeus_selftest_supportprov_svarstext_537': 4})
        for fil, summa in (('supabase/migrations/537_supportprov_svarstext.sql', rad['sql_sha256']), (rad['testfil'], rad['test_sha256'])):
            self.assertEqual(hashlib.sha256((ROOT / fil).read_bytes()).hexdigest(), summa)
        ja = json.loads((ROOT / 'supabase/migrations/DRIFT_JA.json').read_text(encoding='utf-8'))['migrationer']
        self.assertEqual(ja['537']['sql_sha256'], rad['sql_sha256'])
        self.assertEqual(hashlib.sha256((ROOT / 'supabase/rollback/537_supportprov_svarstext.sql').read_bytes()).hexdigest(),
                         ja['537']['rollback_sha256'])
        status = z.migrationsstatus.las(ROOT)
        status['i_drift'] = [n for n in status.get('i_drift') or [] if n != '537']
        status['ej_i_drift'] = sorted(set(status.get('ej_i_drift') or []) | {'537'})
        plan = z.forbered(['537'], status=status)[0]
        self.assertEqual(plan['sjalvtester'], ['zeus_selftest_supportprov_svarstext_537'])
        self.assertEqual(plan['antal'], rad['antal'])

    def test_469_panel_har_hashbundet_lasprov(self):
        # 469 skapar inget eget självtest (470:s kräver 470); paketet ger ett rollbackbundet läsprov utan att SQL-filen
        # (och drift-ja:t) ändras.
        # Läget läses som i flödet (STATUS.json plus supabase/migrations/vantar), utan 469 och 470 i drift.
        status = z.migrationsstatus.las(ROOT)
        status['i_drift'] = [n for n in status.get('i_drift') or [] if n not in ('469', '470')]
        status['ej_i_drift'] = sorted(set(status.get('ej_i_drift') or []) | {'469', '470'})
        plan = z.forbered(['469', '470'], status=status)
        self.assertEqual(plan[0]['sha256'], 'e084e75c0c1f9979035aff172c064d6a9d3e8dbd49f2d6cd337d93d8f086b2a9')
        self.assertEqual(plan[0]['sjalvtester'], ['zeus_selftest_panel_469'])
        self.assertEqual(plan[0]['antal'], {'zeus_selftest_panel_469': 4})
        self.assertEqual(plan[1]['sjalvtester'], ['zeus_selftest_panel_470'])
        self.assertFalse(z.transaktionskontroll(plan[0]['testtext']))
        self.assertNotRegex(plan[0]['testtext'].lower(), r'\b(?:insert|update|delete|truncate|alter|drop|grant|revoke|session\s+authorization)\b')

    def test_budget_fixture_285_runs_all_26_cases_and_preserves_approved_271(self):
        # Paketets koppling prövas oavsett om 285 redan hunnit i drift: förbered
        # stannar annars på att numret står under i_drift i STATUS.json.
        status = json.loads((ROOT / 'supabase/migrations/STATUS.json').read_text(encoding='utf-8'))
        status['i_drift'] = [n for n in status.get('i_drift') or [] if n != '285']
        status['ej_i_drift'] = sorted(set(status.get('ej_i_drift') or []) | {'285'})
        # 285 står med byggarens lågriskpost, men filen ersätter befintliga självtester och kör dynamisk
        # SQL. Lågriskgrinden (#555) släpper därför inte igenom den: utan Tobias eget ja körs inget.
        # (Skälet beror på hur mycket historik utcheckningen har; att den stoppar gör det inte.)
        self.assertIn('285', z.lagrisk_nummer(ROOT))
        with self.assertRaises(z.Stopp):
            z.forbered(['285'], status=status)
        # Paketets koppling prövas som när Tobias eget ja gäller, alltså utan lågriskgrinden.
        with mock.patch.object(z, 'lagrisk_nummer', return_value=set()):
            plan = z.forbered(['285'], status=status)[0]
        self.assertFalse(plan['lagrisk'])
        self.assertEqual(plan['kraver'], ['280'])
        self.assertEqual(plan['sjalvtester'], ['zeus_selftest_drift_budget_285'])
        self.assertEqual(plan['antal'], {'zeus_selftest_drift_budget_285': 26})
        self.assertTrue(plan['delade_sjalvtester'])
        self.assertEqual(plan['destruktiva'], [])
        self.assertFalse(z.transaktionskontroll(plan['text']))
        self.assertEqual(hashlib.sha256(z.migrationsfil('271').read_bytes()).hexdigest(),
                         'ca6239c1177d6e532d0dad6f309e64eb57d664e5b5806069b29894ebc685472e')

    def test_recovery_package_integrity_and_transaction_compatibility(self):
        package = json.loads((ROOT / 'scripts/driftpaket/699-recovery.json').read_text())
        self.assertFalse(package['production_applied'])
        self.assertTrue(package['requires_fresh_baseline'])
        for nr, entry in package['steps'].items():
            data = (ROOT / entry['file']).read_bytes()
            self.assertEqual(hashlib.sha256(data).hexdigest(), entry['sha256'])
            self.assertFalse(z.transaktionskontroll(data.decode()))
            self.assertIn('source state changed; stop', data.decode())


if __name__ == '__main__': unittest.main()
