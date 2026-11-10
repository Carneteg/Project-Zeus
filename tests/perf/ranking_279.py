"""Opt-in, network-none PostgreSQL proof; uses the existing 699 clone fixture.

ZEUS_699_CONTAINER, ZEUS_699_SQL_DIR and ZEUS_699_BASELINE are required as
documented by tests.test_drift_package_699_postgres. No URL/key is accepted.
Run: python3 -m tests.perf.ranking_279 > /tmp/ranking-279-proof.json
"""
import json
import os
from pathlib import Path
import subprocess
import time

from scripts import zeus_drift_godkand as z
from tests import test_drift_package_699_postgres as pg


def main():
    fixture = pg.PostgreSQL699()
    report = {}
    try:
        fixture.setUp()  # Asserts Docker NetworkMode=none; creates disposable DB.
        fixture.sql((fixture.directory / '278.sql').read_text())
        # Entirely synthetic rows in a disposable network-isolated clone.
        # Trigger bypass is ONLY for fixture population, never for tested calls.
        fixture.sql("""begin; set local session_replication_role=replica;
insert into zeus_vaxel_log
select (jsonb_populate_record(null::zeus_vaxel_log,to_jsonb(l)||jsonb_build_object(
 'id',gen_random_uuid(),'idempotency_key','perf:279:sample:'||g,
 'klass',case when g<=576 then 'koda-stor' when g<=759 then 'koda-liten'
   when g<=2281 then 'research' when g<=3524 then 'skriva' else 'granska' end,
 'prompt_version',case when g<=759 then 'zeus_projektbygge_perf' else null end,
 'tokens_in',10000,'tokens_out',1000,'created_at',now()-interval '2 hours','kostnad_sek',0))).*
from (select * from zeus_vaxel_log limit 1) l cross join generate_series(1,3800) g;
commit; analyze zeus_vaxel_log;""")
        count = int(fixture.sql('select count(*) from zeus_vaxel_log')[0])
        assert count >= 3800, 'fixture requires at least one seed receipt'
        tables = json.loads(fixture.sql("select json_agg(tablename order by tablename) from pg_tables where schemaname='public'")[0])
        fingerprint_sql = ' union all '.join(
            "select '%s',md5(coalesce(string_agg(to_jsonb(t)::text,chr(10) order by to_jsonb(t)::text),'')) from public.\"%s\" t"
            % (t, t.replace('"', '""')) for t in tables)

        def fingerprint():
            # UNION ALL may use Parallel Append; compare rows by table identity.
            return fixture.sql(pg.CATALOG)[0], sorted(fixture.sql(fingerprint_sql)[0].splitlines())

        class Adapter:
            def __init__(self):
                self.calls = []

            def fraga(self, sql):
                start = time.monotonic()
                p = subprocess.run(['docker', 'exec', '-i', '-e', 'PGUSER=postgres', fixture.container,
                    'psql', '-XqAt', '-v', 'ON_ERROR_STOP=1', '-d', fixture.db,
                    '-c', "set statement_timeout='45s'", '-f', '-'], input=sql,
                    text=True, capture_output=True, timeout=60)
                elapsed = time.monotonic()-start
                self.calls.append({'seconds': round(elapsed, 3), 'returncode': p.returncode})
                assert p.returncode != 0, 'rollback success must reach final raise'
                return 400, {'message': p.stderr}

        sql = (fixture.directory / '279.sql').read_text()
        package = fixture.package['279']
        assert z.sha256(sql) == package['sql_sha256']
        plan = {'sjalvtester': z.sjalvtester(sql), 'delade_sjalvtester': False}
        before = fingerprint()
        old = Adapter()
        ok, result = z.kor_sjalvtestprov(old, plan, 'zeus_drift_torr_ok_perf',
                                       'zeus_drift_torr_fel_perf', kortext=sql)
        assert not ok and 'timeout' in result.lower(), result
        assert fingerprint() == before, 'failed original batch leaked changes'
        report.update(receipts=count, original=old.calls, original_result=result)
        plan['delade_sjalvtester'] = True
        dry = Adapter()
        ok, result = z.kor_sjalvtestprov(dry, plan, 'zeus_drift_torr_ok_perf',
                                       'zeus_drift_torr_fel_perf', kortext=sql)
        assert ok and z.alla_godkanda(result, plan['sjalvtester']), result
        assert len(dry.calls) == 5
        assert fingerprint() == before, 'split preflight leaked changes'
        report.update(preflight=dry.calls, preflight_result=result)
        fixture.sql(sql)  # Real forward apply, disposable clone only.
        installed = fingerprint()
        post = Adapter()
        ok, result = z.kor_sjalvtestprov(post, plan, 'zeus_drift_sjalvtest_ok_perf',
                                       'zeus_drift_sjalvtest_fel_perf')
        assert ok and z.alla_godkanda(result, plan['sjalvtester']), result
        assert len(post.calls) == 5
        assert fingerprint() == installed, 'split postflight leaked changes'
        report.update(postflight=post.calls, postflight_result=result,
                      full_public_catalog_and_data_unchanged=True)
        print(json.dumps(report, indent=2))
    finally:
        fixture.doCleanups()  # Drops only its generated zeus699_* clone.


if __name__ == '__main__':
    for name in ('ZEUS_699_CONTAINER', 'ZEUS_699_SQL_DIR', 'ZEUS_699_BASELINE'):
        if not os.environ.get(name):
            raise SystemExit(name + ' is required')
    main()
