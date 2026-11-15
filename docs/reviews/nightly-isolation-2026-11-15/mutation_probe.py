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
    function = '''create or replace function public.zeus_selftest_00_one()
      returns table(test text,ok boolean,detalj text) language plpgsql as $$begin
      insert into side_effects values('fixture');
      return query select 'one'::text,true,'ok'::text;end$$;'''
    changed = '''create or replace function public.zeus_selftest_00_one()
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
        ('finish completeness', "    when not complete then 'failed'\n", '', 'partial'),
        ('finish failed suite', "    when not ordinary_ok or groups->'maintenance'->'expected' is distinct from '1'::jsonb then 'failed'\n", '', 'failed'),
        ('runtime context re-read', '  context_current := zeus_natt.context();', '  context_current := r.context_before;', 'context'),
        ('watchdog admission', "if clock_timestamp() + interval '120 seconds' > r.deadline then", 'if false then', 'watchdog'),
        ('libpq mode', "if current_setting('cron.use_background_workers',true) is distinct from 'off' then", 'if false then', 'mode'),
        ('empty catalog', 'if jsonb_array_length(targets) < 1 or jsonb_array_length(targets) > 512 then', 'if false then', 'capacity'),
        ('API execute ACL', 'revoke all on all functions in schema zeus_natt from public, anon, authenticated, service_role;', '', 'api'),
        ('fixture rollback', "raise exception using errcode='ZX001',message='nightly_fixture_rollback';", "state := case when total>0 and passed=total then 'passed' else 'failed' end;", 'rollback'),
        ('NULL assertion', 'count(*) filter(where ok is true)', 'count(*) filter(where ok is not false)', 'null'),
        ('empty suite receipt', 'if total=0 then', 'if false then', 'empty'),
        ('cutover active run', "if exists(select 1 from cron.job_run_details where jobid=j.jobid and status in ('starting','running','sending','connecting')) then", 'if false then', 'cutover'),
        ('paused classification', "when r.cloud_before='false'::jsonb then 'paused'", "when r.cloud_before='false'::jsonb then 'passed'", 'm1_paused'),
        ('activation receipt required', "activation_ok := coalesce(groups->'activation'->'expected'='1'::jsonb and\n    groups->'activation'->'passed'='1'::jsonb,false);", 'activation_ok := true;', 'm1_activation'),
        ('worker version required', "    when r.context_before->'cloud_worker'->>'version' is null\n      or r.context_before->'cloud_worker'->>'version' !~ '^[0-9a-f]{7,40}$'\n      or r.context_before->'cloud_worker'->'enabled' is distinct from 'true'::jsonb then 'not_verified'\n", '', 'm1_worker'),
        ('maintenance not a green night', "'green_night',outcome='passed'", "'green_night',outcome in ('passed','maintenance_passed')", 'm1_maintenance'),
        ('receipt assertion identity', '(l.funktion,l.ok,l.totalt,l.fel) is distinct from (x.funktion,x.ok,x.totalt,x.fel)', 'false', 'm1_log'),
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
                  insert into public.zeus_installningar values('exekverare.molnet','true');
          create table public.agent_workers(name text primary key,enabled boolean,version text);
          insert into public.agent_workers values('zeus-cloud',true,repeat('a',40));
          create function public.zeus_selftest_utforska_226() returns table(test text,ok bool,detalj text)
            language sql as $$select 'maintenance'::text,true,'ok'::text$$;
          create function public.zeus_selftest_molnet_299() returns table(test text,ok bool,detalj text)
            language sql as $$select 'activation'::text,true,'ok'::text$$;

                  create table public.zeus_selftest_logg(id uuid primary key default gen_random_uuid(),
                    kord_at timestamptz,funktion text,ok int,totalt int,fel jsonb);
                  create table public.side_effects(value text);''' + function)
                # A malformed or un-installable mutant is a harness failure,
                # never evidence that the scenario detected its missing guard.
                sql(text)
                if scenario in ('source', 'acl', 'owner'):
                    change = {'source': changed,
                              'acl': 'grant execute on function public.zeus_selftest_00_one() to anon;',
                              'owner': 'alter function public.zeus_selftest_00_one() owner to nightly_fixture_owner;'}[scenario]
                    sql(prefix + change + step + finish, ok=False)
                    receipt = value("select status||':'||ok||'/'||totalt from zeus_natt.result where funktion='zeus_selftest_00_one'")
                    require(receipt == 'catalog_changed:0/1', 'drift must be rejected before the suite: ' + receipt)
                elif scenario == 'late_source':
                    r = sql(prefix + step * 3 + changed + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'catalog_changed', 'late catalog change became green')
                elif scenario == 'partial':
                    r = sql(prefix + step * 3 + 'update zeus_natt.pass set next_index=0;' + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'failed', 'inconsistent progress became green')
                elif scenario in ('failed', 'null', 'empty'):
                    expression = {'failed': "false", 'null': 'null::boolean', 'empty': 'true'}[scenario]
                    sql("create or replace function public.zeus_selftest_00_one() returns table(test text,ok boolean,detalj text) language sql as $$select 'one'::text," + expression + ",'failure'::text" + (' where false' if scenario == 'empty' else '') + '$$;')
                    r = sql(prefix + step * 3 + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'failed', 'failed assertion became green')
                    require(value("select ok||'/'||totalt from zeus_natt.result where funktion='zeus_selftest_00_one'") == '0/1', 'missing/NULL assertion lost its failing receipt')
                elif scenario == 'context':
                    r = sql(prefix + step * 3 + "insert into zeus_installningar values('changed.config','42');" + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'failed', 'owner pause change was not detected')
                elif scenario in ('m1_paused','m1_worker','m1_activation','m1_log'):
                    if scenario == 'm1_paused':
                        sql("update zeus_installningar set varde='false';")
                    elif scenario == 'm1_worker':
                        sql('update agent_workers set version=null;')
                    elif scenario == 'm1_activation':
                        sql("create or replace function zeus_selftest_molnet_299()returns table(test text,ok bool,detalj text)language sql as $$select 'activation',false,'actual failure'$$;")
                    change = "update zeus_selftest_logg set ok=0 where funktion='zeus_selftest_00_one';" if scenario == 'm1_log' else ''
                    r = sql(prefix + step * 3 + change + finish, ok=False)
                    expected = 'paused' if scenario == 'm1_paused' else 'failed'
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == expected, scenario + ' invalid evidence became green')
                elif scenario == 'm1_maintenance':
                    r = sql(prefix.replace("SET statement_timeout=", "SET zeus_natt.profile='maintenance';SET statement_timeout=") + step * 3 + finish)
                    require(r.returncode == 0 and value("select zeus_natt.assessment(id)->>'green_night'from zeus_natt.pass") == 'false', 'maintenance became green night')
                elif scenario == 'watchdog':
                    r = sql(prefix + "update zeus_natt.pass set deadline=clock_timestamp()+interval '1 second';" + step + finish, ok=False)
                    require(r.returncode != 0 and value('select status from zeus_natt.pass') == 'watchdog' and value('select count(*) from zeus_natt.result') == '0', 'watchdog admitted another suite')
                elif scenario == 'mode':
                    sql('alter database ' + database + " set cron.use_background_workers='on';")
                    r = sql(prefix + step * 3 + finish, ok=False)
                    require(r.returncode != 0 and 'nightly_requires_libpq_cron_mode' in r.stderr, 'background-worker mode was accepted')
                elif scenario == 'capacity':
                    sql('drop function public.zeus_selftest_00_one();drop function public.zeus_selftest_molnet_299();drop function public.zeus_selftest_utforska_226();')
                    r = sql(prefix + finish, ok=False)
                    require(r.returncode != 0 and 'nightly_catalog_capacity' in r.stderr, 'empty catalog was accepted')
                elif scenario == 'api':
                    require(value("select bool_or(has_function_privilege(r,'zeus_natt.start()','execute')) from unnest(array['anon','authenticated','service_role'])r") == 'f', 'API roles retained EXECUTE')
                elif scenario == 'rollback':
                    sql(prefix + step * 3 + finish)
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
