"""The actual pre/postflight executor must bound maintenance locks server-side."""
from types import SimpleNamespace
import unittest

from scripts import zeus_drift_godkand as z


class MaintenanceBounds(unittest.TestCase):
    def test_each_pre_and_postflight_batch_is_bounded_without_changing_other_packages(self):
        for number in ('279', '280', '281'):
            for preflight in (False, True):
                for split in (False, True):
                    with self.subTest(number=number, preflight=preflight, split=split):
                        queries = []
                        names = ['zeus_selftest_first', 'zeus_selftest_second']

                        def query(sql):
                            queries.append(sql)
                            return 400, {'message': 'ok718: ' + ' '.join(n + ' 1/1' for n in names)}

                        plan = {'nr': number, 'sjalvtester': names, 'delade_sjalvtester': split}
                        ok, _ = z.kor_sjalvtestprov(SimpleNamespace(fraga=query), plan,
                                                   'ok718', 'fel718', kortext='select 1;' if preflight else None)
                        self.assertTrue(ok)
                        self.assertEqual(len(queries), 2 if split else 1)
                        for sql in queries:
                            if number in ('279', '280'):
                                self.assertTrue(sql.startswith("begin;\nset local statement_timeout='90s';\n"))
                                self.assertIn("set local lock_timeout='1s';", sql)
                                self.assertTrue(sql.endswith('rollback;'))
                                self.assertIn('selftest226_requires_quiescent_maintenance', sql)
                                if preflight:
                                    self.assertLess(sql.index("lock_timeout"), sql.index(z.TX_SPARA))
                            else:
                                self.assertNotIn('statement_timeout', sql)
                                self.assertNotIn('lock_timeout', sql)

    def test_apply_fences_maintenance_before_candidate_ddl_and_tracks_exact_sql(self):
        for number in ('279', '280'):
            text = z.korttext('create index fixture on fixture_table(id);\n', number, '718')
            self.assertTrue(text.startswith(z.MARKORRAD % z.marke(number, '718') + '\n'))
            self.assertLess(text.index('selftest226_requires_quiescent_maintenance'),
                            text.index('create index fixture'))
            self.assertIn("set local lock_timeout='1s'", text)
            self.assertEqual(text.count('create index fixture'), 1)
        self.assertNotIn('maintenance_718', z.korttext('select 1;\n', '281', '718'))

    def test_server_timeout_stops_without_attempting_later_batches(self):
        queries = []

        def query(sql):
            queries.append(sql)
            return 400, {'message': '57014: canceling statement due to statement timeout'}

        plan = {'nr': '279', 'sjalvtester': ['zeus_selftest_first', 'zeus_selftest_second'],
                'delade_sjalvtester': True}
        ok, _ = z.kor_sjalvtestprov(SimpleNamespace(fraga=query), plan, 'ok718', 'fel718', kortext='select 1;')
        self.assertFalse(ok)
        self.assertEqual(len(queries), 1)


if __name__ == '__main__':
    unittest.main()
