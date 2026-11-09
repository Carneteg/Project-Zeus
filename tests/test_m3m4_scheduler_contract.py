"""M4-A integration tests. Opt-in disposable Postgres; never a production URL.

ZEUS_M4A_CONTAINER=zeus-m4a-278 ZEUS_M4A_TEMPLATE=zeus_m4a_278 \
  python3 -m unittest tests.test_m3m4_scheduler_contract -v

The container must have network mode 'none' and a main-schema template.
Codex 1 wires the SQL matrix into the shared CI starter during integration.
"""
import concurrent.futures
import json
import os
from pathlib import Path
import subprocess
import select
import time
import unittest
import uuid

ROOT = Path(__file__).resolve().parents[1]
MIGRATION = 'supabase/migrations/278_moln_byggko_vid_korning.sql'
MATRIX = 'tests/db/m3m4_scheduler.sql'


@unittest.skipUnless(os.environ.get('ZEUS_M4A_CONTAINER'), 'isolated M4-A Postgres not configured')
class Scheduler278(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.container = os.environ['ZEUS_M4A_CONTAINER']
        cls.template = os.environ.get('ZEUS_M4A_TEMPLATE', 'zeus_m4a_278')
        if not cls.template.startswith('zeus_m4a_') or not cls.template.replace('_', '').isalnum():
            raise AssertionError('only dedicated M4-A test databases are allowed')
        info = json.loads(subprocess.check_output(['docker', 'inspect', cls.container], text=True))[0]
        if info['HostConfig']['NetworkMode'] != 'none':
            raise AssertionError('M4-A container must have no network')

    def sql(self, sql, db=None):
        result = subprocess.run(['docker', 'exec', '-i', '-e', 'PGUSER=postgres', self.container,
                                 'psql', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-d', db or self.db],
                                input=sql, capture_output=True, text=True, timeout=90)
        if result.returncode:
            self.fail(result.stderr)
        return result.stdout.strip(), result.stderr

    def setUp(self):
        self.db = 'zeus_m4a_case_' + uuid.uuid4().hex[:12]
        self.sql('CREATE DATABASE ' + self.db + ' TEMPLATE ' + self.template, 'postgres')
        self.sql((ROOT / MIGRATION).read_text(encoding='utf-8'))

    def tearDown(self):
        self.sql('DROP DATABASE ' + self.db + ' WITH (FORCE)', 'postgres')

    def seed(self):
        script = (ROOT / MATRIX).read_text(encoding='utf-8')
        out, _ = self.sql('\\set M4_SETUP_ONLY 1\n' + script)
        return next(json.loads(line) for line in reversed(out.splitlines()) if line.startswith('{'))

    def request(self, hold=0):
        out, _ = self.sql("BEGIN; SET statement_timeout='10s'; SET lock_timeout='8s'; "
                          "SELECT set_config('zeus.moln_dispatch_av','1',true); "
                          "SELECT zeus_moln_begar_intern(); "
                          f"SELECT pg_sleep({hold}); COMMIT;")
        return next((line for line in out.splitlines() if len(line) == 36), None)

    def test_scheduler_security_and_budget_matrix(self):
        _, log = self.sql((ROOT / MATRIX).read_text(encoding='utf-8'))
        self.assertGreaterEqual(log.count('M4-A OK:'), 20)
        self.assertNotIn('FAILED', log)

    def interactive(self):
        return subprocess.Popen(['docker', 'exec', '-i', '-e', 'PGUSER=postgres', self.container,
                                 'psql', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-d', self.db],
                                stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, bufsize=0)

    def send(self, process, sql):
        process.stdin.write((sql + '\n').encode())
        process.stdin.flush()

    def ready(self, process, marker):
        lines = []
        deadline = time.monotonic() + 15
        while time.monotonic() < deadline:
            if not select.select([process.stdout], [], [], 0.2)[0]:
                continue
            line = process.stdout.readline().decode().strip()
            if line == marker:
                return lines
            if not line and process.poll() is not None:
                self.fail(process.stderr.read().decode())
            lines.append(line)
        process.kill()
        self.fail('missing SQL checkpoint: ' + marker)

    def wait_for_blocker(self, blocker):
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            count, _ = self.sql("SELECT count(*) FROM pg_stat_activity WHERE datname=current_database() "
                                "AND pid<>pg_backend_pid() AND " + str(blocker) +
                                "=ANY(pg_blocking_pids(pid)) AND wait_event_type='Lock'")
            if int(count) > 0:
                return
        self.fail('contender did not actually wait on held lock')

    def close_interactive(self, process):
        try:
            process.stdin.close()
            try:
                process.wait(timeout=20)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)
        finally:
            process.stdout.close()
            process.stderr.close()

    def test_simultaneous_requests_have_distinct_runs_and_no_duplicate_effect(self):
        self.seed()
        self.sql("BEGIN; SELECT set_config('zeus.moln_dispatch_av','1',true); "
                 "SELECT zeus_moln_begar_bygge_intern(); COMMIT;")
        first = self.interactive()
        try:
            self.send(first, "BEGIN; SET statement_timeout='15s'; "
                      "SELECT set_config('zeus.moln_dispatch_av','1',true); "
                      "SELECT 'PID:'||pg_backend_pid(); SELECT zeus_moln_begar_intern(); SELECT 'RUN_READY';")
            lines = self.ready(first, 'RUN_READY')
            pid = next(int(x[4:]) for x in lines if x.startswith('PID:'))
            run = next(x for x in lines if len(x) == 36)
            with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
                second = pool.submit(self.request)
                # The first insert is still uncommitted and the second request
                # is OBSERVED waiting on the first transaction's scheduler lock.
                self.wait_for_blocker(pid)
                self.send(first, "COMMIT; SELECT 'COMMITTED';")
                self.ready(first, 'COMMITTED')
                other = second.result()
            self.assertTrue(other)
            self.assertNotEqual(run, other)
        finally:
            self.close_interactive(first)
        out, _ = self.sql("SELECT count(*)||':'||count(distinct task_id)||':'||"
                          "count(distinct byggorder_id) FROM zeus_moln_korningar "
                          "WHERE status IN ('begard','startad')")
        self.assertEqual(out, '3:3:3')
        self.assertIsNotNone(self.request())
        self.assertIsNone(self.request())
        out, _ = self.sql("SELECT count(*) FROM zeus_moln_korningar WHERE status IN ('begard','startad')")
        self.assertEqual(out, '4')

    def test_reversed_lock_order_mutation_is_detected(self):
        src = (ROOT / 'supabase/migrations/252_inga_smatak.sql').read_text(encoding='utf-8')
        start = src.index('create or replace function zeus_moln_begar_intern()')
        end = src.index('\n-- 212:', start)
        needle = '  perform zeus_budget_globalt_lasa();  -- 252\n'
        mutant = src[start:end].replace(needle, needle +
            "  if zeus_moln_hinder() = 'korning_pagar' then\n"
            '    return zeus_moln_begar_bygge_intern();\n  end if;\n')
        self.sql(mutant)
        with self.assertRaisesRegex(AssertionError, 'deadlock detected'):
            self.test_fallback_does_not_hold_budget_while_waiting_for_order()

    def test_fallback_does_not_hold_budget_while_waiting_for_order(self):
        data = self.seed()
        self.sql("BEGIN; SELECT set_config('zeus.moln_dispatch_av','1',true); "
                 "SELECT zeus_moln_begar_bygge_intern(); COMMIT;")
        next_order, _ = self.sql('SELECT zeus_moln_nasta_bygge()')
        self.assertIn(next_order, data['orders'])
        owner = self.interactive()
        try:
            self.send(owner, "BEGIN; SET statement_timeout='15s'; SELECT 'PID:'||pg_backend_pid(); "
                      f"SELECT id FROM zeus_byggorder WHERE id='{next_order}' FOR UPDATE; "
                      "SELECT 'ORDER_READY';")
            lines = self.ready(owner, 'ORDER_READY')
            pid = next(int(x[4:]) for x in lines if x.startswith('PID:'))
            with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
                scheduler = pool.submit(self.request)
                self.wait_for_blocker(pid)
                # Only now, after the scheduler is demonstrably waiting for the
                # order, request budget. Reversed lock order MUST deadlock.
                self.send(owner, "SELECT zeus_budget_globalt_lasa(); COMMIT; SELECT 'BUDGET_READY';")
                self.ready(owner, 'BUDGET_READY')
                self.assertIsNotNone(scheduler.result())
        finally:
            self.close_interactive(owner)


if __name__ == '__main__':
    unittest.main()
