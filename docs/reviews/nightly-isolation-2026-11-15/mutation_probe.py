"""Behavioural counterexamples for individual nightly guards, local DBs only.

Every scenario must pass against the unchanged candidate before the same
scenario may count its weakened guard as detected. Installation errors do not
count as caught mutations. Called inside the networkless regression container.
"""
import re


class Counterexample(AssertionError):
    """A scenario assertion, distinct from a broken SQL/test fixture."""


def exercise(query, package):
    runner = (package / 'runner.sql').read_text()
    cutover = (package / 'cutover.sql').read_text()
    legacy = re.search(
        r'CREATE OR REPLACE FUNCTION public\.zeus_kor_sjalvtester_natt\(\).*?end \$\$;',
        (package.parents[2] / 'supabase/migrations/145_nightly_selftests.sql').read_text(),
        re.S)[0]
    query('create role nightly_fixture_owner;')
    prefix = "SET statement_timeout='1s';BEGIN;SELECT zeus_natt.start();COMMIT;"
    step = 'BEGIN;SELECT zeus_natt.step();COMMIT;'
    finish = 'BEGIN;SELECT zeus_natt.finish();COMMIT;SELECT zeus_natt.assert_passed();'
    function = '''create or replace function public.zeus_selftest_one()
      returns table(test text,ok boolean,detalj text) language plpgsql as $$begin
      insert into side_effects values('fixture');
      return query select 'one'::text,true,'ok'::text;end$$;'''
    changed = '''create or replace function public.zeus_selftest_one()
      returns table(test text,ok boolean,detalj text) language sql as
      $$select 'different'::text,true,'changed'::text$$;'''

    def replace_once(text, before, after):
        if text.count(before) != 1:
            raise AssertionError('mutation must identify exactly one guard: ' + before)
        return text.replace(before, after)

    cases = [
        ('step source hash', "and md5(pg_get_functiondef(p.oid))=target->>'md5'", 'and true', 'source'),
        ('step ACL', "and p.proacl::text is not distinct from target->>'acl'", 'and true', 'acl'),
        ('step owner', "and p.proowner=(target->>'owner')::oid", 'and true', 'owner'),
        ('finish catalog', "    when r.targets is distinct from zeus_natt.catalog() then 'catalog_changed'\n", '', 'late_source'),
        ('finish completeness', "    when r.next_index<>jsonb_array_length(r.targets) then 'failed'\n", '', 'partial'),
        ('finish failed suite', "    when exists(select 1 from zeus_natt.result where pass_id=r.id and status<>'passed') then 'failed'\n", '', 'failed'),
        ('finish owner pause', "    when r.cloud_before is distinct from (select varde from public.zeus_installningar where nyckel='exekverare.molnet') then 'failed'\n", '', 'pause'),
        ('watchdog admission', "if clock_timestamp() + interval '120 seconds' > r.deadline then", 'if false then', 'watchdog'),
        ('libpq mode', "if current_setting('cron.use_background_workers',true) is distinct from 'off' then", 'if false then', 'mode'),
        ('empty catalog', 'if jsonb_array_length(targets) < 1 or jsonb_array_length(targets) > 512 then', 'if false then', 'capacity'),
        ('API execute ACL', 'revoke all on all functions in schema zeus_natt from public, anon, authenticated, service_role;', '', 'api'),
        ('fixture rollback', "raise exception using errcode='ZX001',message='nightly_fixture_rollback';", "state := case when total>0 and passed=total then 'passed' else 'failed' end;", 'rollback'),
        ('NULL assertion', 'count(*) filter(where ok is true)', 'count(*) filter(where ok is not false)', 'null'),
        ('empty suite receipt', 'if total=0 then', 'if false then', 'empty'),
        ('cutover active run', "if exists(select 1 from cron.job_run_details where jobid=j.jobid and status in ('starting','running','sending','connecting')) then", 'if false then', 'cutover'),
    ]
    results = []
    for index, (label, before, after, scenario) in enumerate(cases):
        weakened_runner = runner if scenario == 'cutover' else replace_once(runner, before, after)
        weakened_cutover = replace_once(cutover, before, after) if scenario == 'cutover' else cutover

        def perform(text, cutover_text, suffix):
            database = 'nightly_mutation_' + str(index) + '_' + suffix
            query('create database ' + database + ';')

            def sql(statement, ok=True):
                return query(statement, ok=ok, db=database)

            def value(statement):
                return sql(statement).stdout.strip()

            def require(condition, reason):
                if not condition:
                    raise Counterexample(reason)

            try:
                sql("alter database " + database + " set cron.use_background_workers='off';")
                sql('''create table public.zeus_installningar(nyckel text primary key,varde jsonb);
                  insert into public.zeus_installningar values('exekverare.molnet','false');
                  create table public.zeus_selftest_logg(id uuid primary key default gen_random_uuid(),
                    kord_at timestamptz,funktion text,ok int,totalt int,fel jsonb);
                  create table public.side_effects(value text);''' + function)
                # A malformed or un-installable mutant is a harness failure,
                # never evidence that the scenario detected its missing guard.
                sql(text)
                if scenario in ('source', 'acl', 'owner'):
                    change = {'source': changed,
                              'acl': 'grant execute on function public.zeus_selftest_one() to anon;',
                              'owner': 'alter function public.zeus_selftest_one() owner to nightly_fixture_owner;'}[scenario]
                    sql(prefix + change + step + finish, ok=False)
                    receipt = value("select status||':'||ok||'/'||totalt from zeus_natt.result")
                    require(receipt == 'catalog_changed:0/1', 'drift must be rejected before the suite: ' + receipt)
                elif scenario == 'late_source':
                    r = sql(prefix + step + changed + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'catalog_changed', 'late catalog change became green')
                elif scenario == 'partial':
                    r = sql(prefix + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'failed', 'unfinished pass became green')
                elif scenario in ('failed', 'null', 'empty'):
                    expression = {'failed': "false", 'null': 'null::boolean', 'empty': 'true'}[scenario]
                    sql("create or replace function public.zeus_selftest_one() returns table(test text,ok boolean,detalj text) language sql as $$select 'one'::text," + expression + ",'failure'::text" + (' where false' if scenario == 'empty' else '') + '$$;')
                    r = sql(prefix + step + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'failed', 'failed assertion became green')
                    require(value("select ok||'/'||totalt from zeus_natt.result") == '0/1', 'missing/NULL assertion lost its failing receipt')
                elif scenario == 'pause':
                    r = sql(prefix + step + "update zeus_installningar set varde='true';" + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'failed', 'owner pause change was not detected')
                elif scenario == 'watchdog':
                    r = sql(prefix + "update zeus_natt.pass set deadline=clock_timestamp()+interval '1 second';" + step + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'watchdog' and value('select count(*) from zeus_natt.result') == '0', 'watchdog admitted another suite')
                elif scenario == 'mode':
                    sql('alter database ' + database + " set cron.use_background_workers='on';")
                    r = sql(prefix + step + finish, ok=False)
                    require(r.returncode != 0 and 'nightly_requires_libpq_cron_mode' in r.stderr, 'background-worker mode was accepted')
                elif scenario == 'capacity':
                    sql('drop function public.zeus_selftest_one();')
                    r = sql(prefix + finish, ok=False)
                    require(r.returncode != 0 and 'nightly_catalog_capacity' in r.stderr, 'empty catalog was accepted')
                elif scenario == 'api':
                    require(value("select bool_or(has_function_privilege(r,'zeus_natt.start()','execute')) from unnest(array['anon','authenticated','service_role'])r") == 'f', 'API roles retained EXECUTE')
                elif scenario == 'rollback':
                    sql(prefix + step + finish)
                    require(value('select count(*) from side_effects') == '0', 'suite effect persisted outside its fixture')
                elif scenario == 'cutover':
                    sql("create schema cron;create table cron.job(jobid bigint,jobname text,schedule text,active bool,username text,database text,command text);create table cron.job_run_details(jobid bigint,status text);create function cron.alter_job(job_id bigint,command text)returns void language sql as $$update cron.job set command=$2 where jobid=$1$$;insert into cron.job values(3,'zeus-sjalvtester','15 2 * * *',true,'postgres',current_database(),'select public.zeus_kor_sjalvtester_natt()');insert into cron.job_run_details values(3,'running');" + legacy)
                    r = sql('BEGIN;' + cutover_text + 'COMMIT;', ok=False)
                    require(r.returncode != 0 and 'nightly_cutover_active_run' in r.stderr, 'cutover accepted an active run')
                    require(value('select command from cron.job') == 'select public.zeus_kor_sjalvtester_natt()', 'cutover changed an active job')
            finally:
                query('drop database ' + database + ';')

        perform(runner, cutover, 'baseline')
        detected = False
        try:
            perform(weakened_runner, weakened_cutover, 'mutant')
        except Counterexample as error:
            detected = True
            reason = str(error)
        results.append({'guard': label, 'baseline_passed': True, 'detected': detected,
                        'counterexample': reason if detected else 'SURVIVED'})
        if not detected:
            raise AssertionError('surviving nightly mutation: ' + label)
    return results
