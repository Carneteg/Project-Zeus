"""278 contracts and opt-in real concurrent PostgreSQL checks.

Default: python -m unittest discover -s tests -p test_m3m4_scheduler_contract.py
Real PG16: python tests/test_m3m4_scheduler_contract.py --postgres-container NAME
Requires a completed tests/db/selftest.sh baseline in zeus_selftest. Clones it
into zeus_m4a_278; fixture doubles eligibility/context and the external dispatch
sink, never the scheduler, row locks, global budget or parallel/run guards.
"""
from pathlib import Path
import hashlib
import json
import os
import select
import subprocess
import sys
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIGRATION = ROOT / 'supabase/migrations/278_moln_byggko_vid_korning.sql'
FIXTURE = ROOT / 'tests/db/m3m4_scheduler.sql'


def legacy():
    s = (ROOT / 'supabase/migrations/252_inga_smatak.sql').read_text()
    return s[s.index('create or replace function zeus_moln_begar_intern()'):s.index('-- 212:s byggbegäran')]


class SchedulerContract(unittest.TestCase):
    def test_only_existing_scheduler_is_replaced_and_api_grants_are_not_added(self):
        s = MIGRATION.read_text().lower()
        self.assertEqual(s.count('create or replace function'), 1)
        self.assertIn('function zeus_moln_begar_intern()', s)
        self.assertNotIn('grant execute', s)
        self.assertIn('revoke all on function zeus_moln_begar_intern()', s)

    def test_only_delta_is_pre_budget_build_probe(self):
        s = MIGRATION.read_text()
        start = s.index('create or replace function')
        actual = s[start:]
        left = actual.index('  -- 278:')
        right = actual.index('  v_hinder := zeus_moln_hinder();', left)
        restored = actual[:left] + '  perform zeus_budget_globalt_lasa();  -- 252\n' + actual[right:]
        self.assertEqual(restored.strip(), legacy().strip())
        self.assertLess(actual.index("if zeus_moln_hinder() = 'korning_pagar'"),
                        actual.index('perform zeus_budget_globalt_lasa()'))

    def test_fixture_refuses_other_databases_and_restores_real_guards(self):
        s = FIXTURE.read_text()
        self.assertIn("current_database() <> 'zeus_m4a_278'", s)
        self.assertLess(s.index('SET session_replication_role = origin'),
                        s.index('CREATE OR REPLACE FUNCTION'))
        for name in ('zeus_moln_begar_intern', 'zeus_moln_begar_bygge_intern',
                     'zeus_moln_nasta_bygge', 'zeus_budget_globalt_lasa',
                     'zeus_moln_z_parallel_guard'):
            self.assertNotIn('CREATE OR REPLACE FUNCTION ' + name + '(', s)


class PG:
    def __init__(self, container): self.container = container

    def cmd(self, db='zeus_m4a_278', app='m4a-observer'):
        return ['docker','exec','-i','-e','PGAPPNAME='+app,self.container,
                'psql','-X','-q','-A','-t','-v','ON_ERROR_STOP=1','-U','postgres','-d',db]

    def sql(self, sql, db='zeus_m4a_278', check=True):
        p = subprocess.run(self.cmd(db), input=sql, text=True, capture_output=True, timeout=30)
        if check and p.returncode:
            raise AssertionError(p.stderr)
        return p

    def value(self, sql): return self.sql(sql).stdout.strip()

    def start(self, sql, app):
        return subprocess.Popen(self.cmd(app=app), stdin=subprocess.PIPE,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, bufsize=1)

    def marker(self, p, sql, marker):
        p.stdin.write(sql+'\n\\echo '+marker+'\n'); p.stdin.flush()
        deadline=time.monotonic()+10
        while time.monotonic()<deadline:
            ready,_,_=select.select([p.stdout],[],[],0.1)
            if ready and p.stdout.readline().strip()==marker: return
            if p.poll() is not None: break
        raise AssertionError('Session did not reach barrier: '+marker)

    def wait_blocked(self, app):
        deadline=time.monotonic()+8
        while time.monotonic()<deadline:
            if self.value("select count(*) from pg_stat_activity where application_name='"+app+"' and wait_event_type='Lock'")=='1': return
            time.sleep(0.02)
        raise AssertionError('No observed PostgreSQL lock wait for '+app)

    def close(self, p):
        if p.poll() is None:
            p.kill()
        p.communicate(timeout=5)


def oid(n): return '27820000-0000-4000-8000-'+str(n).zfill(12)
def tid(n): return '27810000-0000-4000-8000-'+str(n).zfill(12)


class RealSessions(unittest.TestCase):
    pg = None
    def setUp(self):
        self.pg.sql(FIXTURE.read_text())
        self.pg.sql(MIGRATION.read_text())
        self.addCleanup(self.pg.sql, 'select pg_advisory_unlock_all();')

    def active(self, n=1, ordinary=False):
        order='NULL' if ordinary else "'"+oid(n)+"'::uuid"
        return self.pg.value("set zeus.moln_korning_fn='1'; insert into zeus_moln_korningar(task_id,forsok,byggorder_id) values('"+tid(n)+"',0,"+order+") returning id;")

    def test_01_baseline_head_of_line_failure_then_candidate(self):
        self.active()
        self.pg.sql(legacy())
        self.assertEqual(self.pg.value('select zeus_moln_begar_intern()'), '')
        self.assertEqual(self.pg.value('select count(*) from zeus_moln_korningar'), '1')
        self.pg.sql(MIGRATION.read_text())
        self.assertTrue(self.pg.value('select zeus_moln_begar_intern()'))
        self.assertEqual(self.pg.value('select count(*) from zeus_moln_korningar'), '2')
        self.assertEqual(self.pg.value('select count(*) from m4a_dispatch'), '1')

    def test_02_other_hindrances_and_active_control_still_block(self):
        for key,value in [('nodstopp','true'),('exekverare.via_vaxel','false'),('exekverare.molnet','false')]:
            with self.subTest(key=key):
                self.pg.sql(FIXTURE.read_text()); self.active()
                self.pg.sql("update zeus_installningar set varde='"+value+"' where nyckel='"+key+"';")
                self.assertEqual(self.pg.value('select zeus_moln_begar_intern()'), '')
                self.assertEqual(self.pg.value('select count(*) from m4a_dispatch'),'0')
        self.pg.sql(FIXTURE.read_text()); self.active(n=0,ordinary=True)
        self.assertEqual(self.pg.value('select zeus_moln_begar_intern()'), '')
        self.assertEqual(self.pg.value('select count(*) from m4a_dispatch'),'0')

    def test_03_four_global_two_per_project_no_duplicate_attempt(self):
        self.active()
        for _ in range(8): self.pg.sql('select zeus_moln_begar_intern();')
        self.assertEqual(self.pg.value('select count(*) from zeus_moln_korningar'), '4')
        self.assertEqual(self.pg.value('select max(n) from(select count(*) n from zeus_moln_korningar k join zeus_byggorder o on o.id=k.byggorder_id group by project_id)s'),'2')
        self.assertEqual(self.pg.value('select count(*) from(select task_id,forsok,count(*) from zeus_moln_korningar group by task_id,forsok having count(*)>1)s'),'0')
        self.assertEqual(self.pg.value('select max(calls) from m4a_dispatch'),'1')

    def test_04_path_conflict_blocks_only_its_project(self):
        self.active()
        self.pg.sql("set session_replication_role=replica; update zeus_byggorder set sokvagar=array['src/part1.py'] where id in ('"+oid(2)+"','"+oid(3)+"'); set session_replication_role=origin;")
        self.assertTrue(self.pg.value('select zeus_moln_begar_intern()'))
        self.assertEqual(self.pg.value("select count(*) from zeus_moln_korningar where byggorder_id in ('"+oid(2)+"','"+oid(3)+"')"),'0')
        self.assertEqual(self.pg.value("select count(*) from zeus_moln_korningar where byggorder_id='"+oid(4)+"'"),'1')

    def test_05_simultaneous_requests_dispatch_once(self):
        self.active()
        self.pg.sql("set session_replication_role=replica; update agent_tasks set status='cancelled' where id in (select task_id from zeus_byggorder where del_nr>2); set session_replication_role=origin;")
        sessions=[]
        gate=self.pg.start('', 'm4a-request-gate')
        try:
            self.pg.marker(gate, "begin; do $$begin perform pg_advisory_xact_lock(hashtext('zeus_moln_begar')); end$$;", 'GATE_HELD')
            for i in range(3):
                p=self.pg.start('', 'm4a-race-'+str(i)); sessions.append(p)
                p.stdin.write("set statement_timeout='10s'; select zeus_moln_begar_intern();\n"); p.stdin.close();p.stdin=None
            for i in range(3): self.pg.wait_blocked('m4a-race-'+str(i))
            print('278 simultaneous request barrier: 3 real backends observed waiting', flush=True)
            gate.stdin.write('rollback;\n');gate.stdin.close();gate.stdin=None
            go,ge=gate.communicate(timeout=10);self.assertEqual(gate.returncode,0,ge)
            for p in sessions:
                out,err=p.communicate(timeout=15); self.assertEqual(p.returncode,0,err)
            self.assertEqual(self.pg.value('select count(*) from m4a_dispatch'),'1')
            self.assertEqual(self.pg.value("select count(*) from zeus_moln_korningar where byggorder_id='"+oid(2)+"'"),'1')
        finally:
            for p in sessions+[gate]:
                if p.poll() is None:self.pg.close(p)

    def barrier(self, unsafe=False):
        self.active()
        if unsafe:
            s=legacy().replace("  if v_hinder is not null then", "  if v_hinder = 'korning_pagar' then return zeus_moln_begar_bygge_intern(); end if;\n  if v_hinder is not null then",1)
            self.pg.sql(s)
        a=self.pg.start('', 'm4a-holder'); b=self.pg.start('', 'm4a-scheduler')
        try:
            self.pg.marker(a,"set deadlock_timeout='100ms'; set statement_timeout='8s'; begin; do $$begin perform id from zeus_byggorder where id='"+oid(2)+"' for update; end$$;",'ROW_HELD')
            b.stdin.write("set deadlock_timeout='100ms'; set statement_timeout='8s'; select zeus_moln_begar_intern();\n"); b.stdin.close();b.stdin=None
            self.pg.wait_blocked('m4a-scheduler')
            print('278 row/budget barrier: real scheduler backend blocked on held order; unsafe='+str(unsafe), flush=True)
            a.stdin.write('select zeus_budget_globalt_lasa(); rollback;\n');a.stdin.close();a.stdin=None
            ao,ae=a.communicate(timeout=12);bo,be=b.communicate(timeout=12)
            if unsafe:
                self.assertIn('deadlock detected',ae+be)
                self.assertTrue(a.returncode or b.returncode)
            else:
                self.assertEqual(a.returncode,0,ae);self.assertEqual(b.returncode,0,be)
                self.assertNotIn('deadlock',ae+be)
                self.assertEqual(self.pg.value('select count(*) from m4a_dispatch'),'1')
        finally:
            for p in (a,b):
                if p.poll() is None:self.pg.close(p)

    def test_06_naive_post_budget_delta_reproduces_deadlock(self): self.barrier(unsafe=True)
    def test_07_candidate_row_budget_barrier_has_no_deadlock(self): self.barrier()

    def test_08_budget_reservation_blocks_before_second_dispatch(self):
        self.active()
        # Actual ledger is populated in a disposable clone only. Retain the
        # actual budget computation/lock and scheduler reservation accounting.
        self.pg.sql("set session_replication_role=replica; insert into zeus_moln_korningar(task_id,forsok,status,klar_at,sekunder,kostnad_sek) values('"+tid(0)+"',99,'klar',now(),0,4997.60); set session_replication_role=origin;")
        self.assertEqual(self.pg.value('select zeus_budget_globalt_tak()'),'5000')
        self.assertEqual(self.pg.value('select zeus_moln_begar_intern()'),'')
        self.assertEqual(self.pg.value('select count(*) from m4a_dispatch'),'0')

    def test_09_rollback_removes_run_and_local_dispatch(self):
        self.active()
        self.pg.sql('begin; select zeus_moln_begar_intern(); rollback;')
        self.assertEqual(self.pg.value('select count(*) from zeus_moln_korningar'),'1')
        self.assertEqual(self.pg.value('select count(*) from m4a_dispatch'),'0')



    def test_10_concurrent_reservations_cannot_overbook_5000(self):
        self.active()
        self.pg.sql("set session_replication_role=replica; insert into zeus_moln_korningar(task_id,forsok,status,klar_at,sekunder,kostnad_sek) values('"+tid(0)+"',99,'klar',now(),0,4995.20); set session_replication_role=origin;")
        gate=self.pg.start('', 'm4a-budget-gate'); sessions=[]
        try:
            self.pg.marker(gate, "begin; do $$begin perform pg_advisory_xact_lock(hashtext('zeus_moln_begar')); end$$;", 'BUDGET_GATE')
            for i in range(2):
                p=self.pg.start('', 'm4a-budget-race-'+str(i));sessions.append(p)
                p.stdin.write("set statement_timeout='10s'; select zeus_moln_begar_intern();\n");p.stdin.close();p.stdin=None
            for i in range(2):self.pg.wait_blocked('m4a-budget-race-'+str(i))
            print('278 budget barrier: 2 real backends; remaining capacity is one 2.40 SEK reservation',flush=True)
            gate.stdin.write('rollback;\n');gate.stdin.close();gate.stdin=None
            go,ge=gate.communicate(timeout=10);self.assertEqual(gate.returncode,0,ge)
            for p in sessions:
                out,err=p.communicate(timeout=15);self.assertEqual(p.returncode,0,err)
            self.assertEqual(self.pg.value('select count(*) from m4a_dispatch'),'1')
            self.assertEqual(self.pg.value('select zeus_budget_global_total()<=5000'),'t')
            self.assertEqual(self.pg.value('select zeus_moln_begar_intern()'),'')
        finally:
            for p in sessions+[gate]:
                if p.poll() is None:self.pg.close(p)



    def test_11_migration_is_repeatable_and_transactionally_reversible(self):
        self.pg.sql(legacy())
        before=self.pg.value("select md5(prosrc) from pg_proc where oid='zeus_moln_begar_intern()'::regprocedure")
        self.pg.sql('begin; '+MIGRATION.read_text()+' rollback;')
        self.assertEqual(self.pg.value("select md5(prosrc) from pg_proc where oid='zeus_moln_begar_intern()'::regprocedure"),before)
        self.pg.sql(MIGRATION.read_text())
        after=self.pg.value("select md5(prosrc) from pg_proc where oid='zeus_moln_begar_intern()'::regprocedure")
        self.assertNotEqual(before,after)
        self.pg.sql(MIGRATION.read_text())
        self.assertEqual(self.pg.value("select md5(prosrc) from pg_proc where oid='zeus_moln_begar_intern()'::regprocedure"),after)
        for role in ('anon','authenticated','service_role'):
            self.assertEqual(self.pg.value("select has_function_privilege('"+role+"','zeus_moln_begar_intern()','execute')"),'f')


def load_tests(loader, tests, pattern):
    # The explicit CLI below runs every real-DB case; ordinary discovery has
    # no container permission or disposable DB and runs only source contracts.
    return loader.loadTestsFromTestCase(SchedulerContract)


if __name__ == '__main__':
    if '--postgres-container' in sys.argv:
        i=sys.argv.index('--postgres-container');container=sys.argv[i+1]
        pg=PG(container)
        pg.sql('drop database if exists zeus_m4a_278;','postgres')
        source_db=os.environ.get('ZEUS_M4A_BASE_DB','zeus_selftest')
        if source_db not in ('zeus_selftest','zeus_278_base'): raise SystemExit('Unsupported disposable baseline')
        pg.sql('create database zeus_m4a_278 template '+source_db+';','postgres')
        RealSessions.pg=pg
        suite=unittest.defaultTestLoader.loadTestsFromTestCase(RealSessions)
        result=unittest.TextTestRunner(verbosity=2).run(suite)
        print(json.dumps({'tests':result.testsRun,'failures':len(result.failures),'errors':len(result.errors),
              'migration_sha256':hashlib.sha256(MIGRATION.read_bytes()).hexdigest(),
              'postgres':pg.value('show server_version'),'fixture':'real PG sessions; synthetic eligibility, task mapping and local dispatch sink; no live provider'},ensure_ascii=False))
        sys.exit(not result.wasSuccessful())
    unittest.main()
