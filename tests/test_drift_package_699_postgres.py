"""Opt-in real PostgreSQL proof, using an existing network-none test container.

ZEUS_699_CONTAINER=... ZEUS_699_SQL_DIR=... ZEUS_699_BASELINE=... \
 python3 -m unittest tests.test_drift_package_699_postgres -v

SQL_DIR contains exact hash-bound 278.sql..281.sql from #699, not rewritten
historical migrations. BASELINE is a read-only catalog snapshot. No URL/key is
accepted. Full-schema fingerprints detect scope omissions and fixture leaks.
"""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import uuid

from scripts import drift_aterstallning as recovery, zeus_drift_godkand as z

ROOT = Path(__file__).resolve().parents[1]
CATALOG = """select coalesce(jsonb_agg(jsonb_build_array(p.proname,pg_get_function_identity_arguments(p.oid),
 md5(pg_get_functiondef(p.oid)),pg_get_userbyid(p.proowner),p.proacl::text) order by p.proname,
 pg_get_function_identity_arguments(p.oid)),'[]') from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.prokind='f';"""


@unittest.skipUnless(os.environ.get('ZEUS_699_CONTAINER'), 'opt-in isolated PostgreSQL proof')
class PostgreSQL699(unittest.TestCase):
    def setUp(self):
        self.container = os.environ['ZEUS_699_CONTAINER']
        info = json.loads(subprocess.check_output(['docker', 'inspect', self.container], text=True))[0]
        self.assertEqual(info['HostConfig']['NetworkMode'], 'none')
        self.db = 'zeus699_' + uuid.uuid4().hex[:12]
        self.sql('create database ' + self.db + ' template zeus_m4a_template', db='postgres')
        self.addCleanup(lambda: self.sql('drop database ' + self.db + ' with (force)', db='postgres'))
        self.directory = Path(os.environ['ZEUS_699_SQL_DIR'])
        self.package = json.loads((ROOT / 'scripts/driftpaket/699.json').read_text())['migrationer']
        self.baseline = json.loads(Path(os.environ['ZEUS_699_BASELINE']).read_text())
        self.baseline['database'] = self.db
        self.target = self.baseline['scope']
        self.sidecar = (ROOT / self.package['278']['testfil']).read_text()
        # Reconstruct real production function sources/ACL in the disposable clone.
        self.sql('begin;\n' + recovery.restore_sql(self.baseline, self.snapshot()) + '\ncommit;')
        self.assertEqual(self.snapshot(), self.baseline)

    def sql(self, text, db=None, expected=None):
        p = subprocess.run(['docker', 'exec', '-i', '-e', 'PGUSER=postgres', self.container,
                            'psql', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-d', db or self.db],
                           input=text, text=True, capture_output=True, timeout=120)
        if expected:
            self.assertNotEqual(p.returncode, 0)
            if expected == 'reject':
                self.assertNotIn('zeus_drift_torr_ok_probe:', p.stderr)
            else:
                self.assertIn(expected, p.stderr)
        else:
            self.assertEqual(p.returncode, 0, p.stderr[-1500:])
        return p.stdout.strip(), p.stderr

    def snapshot(self):
        return json.loads(self.sql(recovery.snapshot_sql(self.target))[0])

    def probe(self, nr, prefix='', sidecar=None, expected='zeus_drift_torr_ok_probe'):
        post = self.package[nr]
        text = prefix + '\n' + (self.sidecar if sidecar is None else sidecar)
        return self.sql(z.torrkorning_sql(text, post['sjalvtester'], 'zeus_drift_torr_ok_probe',
                                        'zeus_drift_torr_fel_probe', forvantat=post['antal']), expected=expected)

    def test_exact_forward_and_reverse_and_negative_guards(self):
        whole_before = self.sql(CATALOG)[0]
        steps = []
        for nr in ('278', '279', '280', '281'):
            sql = (self.directory / (nr + '.sql')).read_text()
            self.assertEqual(z.sha256(sql), self.package[nr]['sql_sha256'])
            before = self.snapshot()
            if nr in ('278', '281'):
                self.probe(nr, sql)
                self.assertEqual(self.snapshot(), before)
            self.sql('begin;\n' + sql + '\ncommit;')
            after = self.snapshot()
            if nr not in ('278', '281'):
                self.sql(z.sjalvtest_block(z.sjalvtester(sql), 'zeus_drift_torr_ok_probe', 'zeus_drift_torr_fel_probe'),
                         expected='zeus_drift_torr_ok_probe')
                self.assertEqual(self.snapshot(), after)
            if nr in ('278', '281'):
                self.probe(nr)
                self.assertEqual(self.snapshot(), after)
                # Restoring old starvation, taking budget before build, or
                # truncating the suite must fail the actual database probe.
                blocked = sql.replace('return zeus_moln_begar_bygge_intern();', 'return null;')
                self.probe(nr, blocked, expected='zeus_drift_torr_fel_probe')
                budget = sql.replace('return zeus_moln_begar_bygge_intern();',
                    'perform zeus_budget_globalt_lasa(); return zeus_moln_begar_bygge_intern();')
                self.probe(nr, budget, expected='zeus_drift_torr_fel_probe')
                short = self.sidecar.replace('probe_699(false)', 'probe_699(false) limit 11').replace('probe_699(true)', 'probe_699(true) limit 13')
                self.probe(nr, sidecar=short, expected='zeus_drift_torr_fel_probe')
                if nr == '281':
                    idle = sql.replace('if v_hinder is null and exists', 'if false and exists')
                    # This mutant may fail in the real uniqueness guard before
                    # a counter can be returned; either way it must never pass.
                    self.probe(nr, idle, expected='reject')
                self.assertEqual(self.snapshot(), after)
            steps.append((nr, before, after, recovery.restore_sql(before, after)))

        # A changed source state must stop before recovery writes anything.
        final = steps[-1][2]
        self.sql('begin; grant execute on function public.zeus_moln_begar_intern() to anon;\n' + steps[-1][3],
                 expected='source state changed; stop')
        self.assertEqual(self.snapshot(), final)

        for nr, before, after, restore in reversed(steps):
            self.assertFalse(z.transaktionskontroll(restore))
            if nr == '280':
                # RESTRICT refuses an unaccounted incoming dependency. The
                # caller's whole transaction is rolled back, not partly restored.
                self.sql('begin; create view public.drift699_unaccounted as select '
                         'public.zeus_byggorder_krav_niva_280(null::uuid);\n' + restore,
                         expected='external dependencies; stop')
                self.assertEqual(self.snapshot(), after)
            self.sql('begin;\n' + restore + '\ncommit;')
            self.assertEqual(self.snapshot(), before)
        self.assertEqual(self.snapshot(), self.baseline)
        self.assertEqual(self.sql(CATALOG)[0], whole_before)
        self.assertEqual(self.sql("select count(*) from pg_proc where proname like 'zeus_selftest_drift_scheduler_%' or proname='zeus_drift_scheduler_probe_699'")[0], '0')


if __name__ == '__main__': unittest.main()
