"""M1 behavioural acceptance cases in a disposable, networkless PostgreSQL.

All suites/worker versions here are explicit synthetic fixtures. They prove
classification, receipt binding and isolation, never cloud delivery/activation.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import time
import uuid
from midnight_probe import exercise as exercise_midnight

PACKAGE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--image', choices=('postgres:16-alpine', 'postgres:17.6-alpine'),
                        default='postgres:17.6-alpine')
    parser.add_argument('--evidence', type=Path, required=True)
    args = parser.parse_args()
    name = 'zeus-nightly-m1-' + uuid.uuid4().hex[:10]
    report = {'image': args.image, 'network': 'none', 'production_calls': 0,
              'synthetic_suites': True, 'checks': [], 'scenarios': {},
              'candidate_sha256': hashlib.sha256((PACKAGE / 'runner.sql').read_bytes()).hexdigest()}

    def run(argv, **kwargs):
        return subprocess.run(argv, text=True, capture_output=True, timeout=90, **kwargs)

    def sql(text, ok=True):
        result = run(['docker', 'exec', name, 'psql', '-U', 'postgres', '-XqAt',
                      '-v', 'ON_ERROR_STOP=1', '-c', text])
        if ok and result.returncode:
            raise AssertionError(result.stderr[-4000:])
        return result

    def value(text):
        return sql(text).stdout.strip()

    def check(label, condition):
        if not condition:
            raise AssertionError(label)
        report['checks'].append(label)

    fixture = """
      create table zeus_installningar(nyckel text primary key,varde jsonb);
      insert into zeus_installningar values('exekverare.molnet','true');
      create table agent_workers(name text primary key,enabled bool,version text);
      insert into agent_workers values('zeus-cloud',true,repeat('a',40));
      create table zeus_selftest_logg(id uuid primary key default gen_random_uuid(),
        kord_at timestamptz,funktion text,ok int,totalt int,fel jsonb);
      create table fixture(mode text);
      insert into fixture values('passed');
      create table side_effects(v text);
      create function zeus_selftest_00_ordinary() returns table(test text,ok bool,detalj text)
      language plpgsql as $$begin
        insert into side_effects values('must roll back');
        return query select 'ordinary'::text,(select mode<>'ordinary_failed' from fixture),'ok'::text;
      end$$;
      create function zeus_selftest_utforska_226() returns table(test text,ok bool,detalj text)
      language sql as $$select 'maintenance'::text,(select mode<>'maintenance_failed' from fixture),'assertion'::text$$;
      create function zeus_selftest_molnet_299() returns table(test text,ok bool,detalj text)
      language sql as $$
        select '1. exekverare.molnet är på',varde='true','av'
          from zeus_installningar where nyckel='exekverare.molnet'
        union all select '2. molnets hinder är inte längre molnet_av',varde='true','molnet_av'
          from zeus_installningar where nyckel='exekverare.molnet'
        union all select 'actual activation error',false,'unexpected failure'
          where (select mode from fixture)='activation_failed'$$;
    """
    latest = '(select id from zeus_natt.pass order by started_at desc limit 1)'
    prefix = "SET statement_timeout='1s';SET zeus_natt.profile='ordinary';BEGIN;SELECT zeus_natt.start();COMMIT;"
    step = 'BEGIN;SELECT zeus_natt.step();COMMIT;'
    finish = 'BEGIN;SELECT zeus_natt.finish();COMMIT;SELECT zeus_natt.assert_passed();'

    def install(runner=None):
        sql('drop schema if exists zeus_natt cascade;drop schema public cascade;create schema public;' + fixture)
        sql(runner or (PACKAGE / 'runner.sql').read_text())

    def mutant(before, after):
        text = (PACKAGE / 'runner.sql').read_text()
        if text.count(before) != 1:
            raise AssertionError('mutation anchor must occur exactly once: ' + before[:60])
        return text.replace(before, after)

    def sites_window():
        return json.loads(value("""with recent as (
          select * from zeus_selftest_logg order by kord_at desc limit 200
        ), latest as (
          select distinct on(funktion) * from recent order by funktion,kord_at desc
        ) select jsonb_build_object('rows',(select count(*)from recent),
          'controls',(select count(*)from latest where funktion='zeus_natt_pass'),
          'red',(select count(*)from latest where ok<totalt),
          'early_failure_visible',exists(select 1 from recent where funktion='zeus_selftest_00_ordinary'))"""))

    def growth():
        sql("""do $$begin for n in 1..203 loop
          execute format('create function public.zeus_selftest_10_growth_%s() returns table(test text,ok bool,detalj text) language sql as %L',
            lpad(n::text,3,'0'), 'select ''growth fixture'',true,''ok''');
          end loop;end$$;""")

    def observe(label, command=None, status='failed', green=False):
        result = sql(command or value('select zeus_natt.command()'), ok=False)
        assessment = json.loads(value('select zeus_natt.assessment(' + latest + ')'))
        report['scenarios'][label] = assessment
        check(label + ' status', assessment['status'] == status)
        check(label + ' green eligibility', assessment['green_night'] is green
              and assessment['stable_day_eligible'] is green)
        expected_exit = status in ('passed', 'maintenance_passed')
        check(label + ' command exit', (result.returncode == 0) is expected_exit)
        if assessment['profile'] == 'maintenance':
            check(label + ' no legacy day evidence', value('select count(*)from zeus_selftest_logg') == '0')
        else:
            check(label + ' legacy guard', value("select bool_and(ok=totalt) from zeus_selftest_logg where funktion='zeus_natt_pass'") == ('t' if green else 'f'))
        return assessment

    try:
        result = run(['docker', 'run', '-d', '--rm', '--network', 'none', '--name', name,
                      '-e', 'POSTGRES_HOST_AUTH_METHOD=trust', args.image,
                      '-c', 'jit=off', '-c', 'listen_addresses='])
        check('networkless local database started', result.returncode == 0)
        deadline = time.monotonic() + 25
        while True:
            logs = run(['docker', 'logs', name])
            if 'PostgreSQL init process complete' in logs.stdout + logs.stderr:
                if sql('select 1', ok=False).returncode == 0:
                    break
            if time.monotonic() > deadline:
                raise AssertionError('readiness timeout')
            time.sleep(.15)
        sql("create role anon;create role authenticated;create role service_role;alter database postgres set cron.use_background_workers='off';")
        install()
        a = observe('ordinary_positive', status='passed', green=True)
        check('three separate summaries', all(group in a for group in ('ordinary', 'maintenance', 'activation')))
        check('maintenance inventoried without execution', a['maintenance']['status'] == 'not_scheduled'
              and a['maintenance']['expected'] == 1 and a['maintenance']['executed'] == 0)
        check('fresh activation from this pass', a['activation']['status'] == 'passed'
              and a['activation']['executed'] == 1 and a['context_unchanged'])
        check('positive does not assert 24h delivery', a['continuous_delivery_verified'] is False)
        check('suite writes rolled back', value('select count(*) from side_effects') == '0')
        for label, update, status in (
            ('paused', "update zeus_installningar set varde='false';", 'paused'),
            ('paused_ordinary_error', "update zeus_installningar set varde='false';update fixture set mode='ordinary_failed';", 'failed'),
            ('paused_mixed_activation_error', "update zeus_installningar set varde='false';update fixture set mode='activation_failed';", 'failed'),
            ('activation_error', "update fixture set mode='activation_failed';", 'failed'),
            ('ordinary_error', "update fixture set mode='ordinary_failed';", 'failed'),
            ('unknown_worker_version', "update agent_workers set version=null;", 'failed'),
            ('malformed_worker_version', "update agent_workers set version='unknown';", 'failed'),
            ('disabled_worker', "update agent_workers set enabled=false;", 'failed'),
            ('missing_worker', 'delete from agent_workers;', 'failed'),
            ('missing_cloud_flag', 'delete from zeus_installningar;', 'failed'),
            ('unknown_cloud_flag', "update zeus_installningar set varde='null';", 'failed'),
            ('missing_activation_suite', 'drop function zeus_selftest_molnet_299();', 'failed'),
            ('missing_maintenance_inventory', 'drop function zeus_selftest_utforska_226();', 'failed'),
            ('maintenance_error_not_run_nightly', "update fixture set mode='maintenance_failed';", 'passed'),
        ):
            install()
            sql(update)
            a = observe(label, status=status, green=status == 'passed')
            if status == 'paused':
                check('paused explicit label and unverified activation', a['label'] == 'Pausad'
                      and a['activation']['label'] == 'ej verifierad' and a['ordinary']['passed'] == 1)
        for label, update in (
            ('runtime_changes_during_pass', "create function runtime_revision()returns int language sql as $$select 2$$;"),
            ('config_changes_during_pass', "insert into zeus_installningar values('test.config','42');"),
            ('worker_changes_during_pass', "update agent_workers set version=repeat('b',40);"),
            ('pause_changes_during_pass', "update zeus_installningar set varde='false';"),
        ):
            install()
            observe(label, prefix + step * 3 + update + finish)
        for label, update in (
            ('missing_result', "delete from zeus_natt.result where funktion='zeus_selftest_00_ordinary';"),
            ('missing_activation_result', "delete from zeus_natt.result where funktion='zeus_selftest_molnet_299';"),
            ('missing_log', "update zeus_natt.result set logg_id=(select id from zeus_selftest_logg where funktion='zeus_natt_pass') where funktion='zeus_selftest_00_ordinary';"),
            ('receipt_assertion_mismatch', "update zeus_selftest_logg set ok=0 where funktion='zeus_selftest_00_ordinary';"),
            ('stale_config', "insert into zeus_installningar values('changed','1');"),
            ('stale_runtime', "create function runtime_revision()returns int language sql as $$select 3$$;"),
            ('stale_worker', "update agent_workers set version=repeat('c',40);"),
        ):
            install()
            sql(value('select zeus_natt.command()'))
            sql(update)
            a = json.loads(value('select zeus_natt.assessment(' + latest + ')'))
            check(label + ' historical green not reusable', a['status'] == 'failed' and not a['green_night'])
            check(label + ' assertion refuses stale receipt', sql('select zeus_natt.assert_passed()', ok=False).returncode != 0)
            sql('select zeus_natt.legacy_guard(' + latest + ')')
            check(label + ' control refreshed red', value("select ok from zeus_selftest_logg where funktion='zeus_natt_pass'") == '0')
        for count in (0, 1, 3):
            install()
            a = observe('interrupted_' + str(count), prefix + step * count + 'select 1/0;', status='running')
            check('no finish never green_' + str(count), not a['green_night'])
        install()
        sql("update fixture set mode='ordinary_failed';update zeus_installningar set varde='false';")
        a = observe('separate_maintenance', value('select zeus_natt.maintenance_command()'), status='maintenance_passed')
        check('maintenance only executes 226', a['maintenance']['executed'] == 1
              and a['ordinary']['executed'] == 0 and a['activation']['executed'] == 0)
        install()
        sql(value('select zeus_natt.command()'))
        original_legacy = value('select jsonb_agg(to_jsonb(l)order by id)from zeus_selftest_logg l')
        sql(value('select zeus_natt.maintenance_command()'))
        check('maintenance preserves previous ordinary legacy evidence', value('select jsonb_agg(to_jsonb(l)order by id)from zeus_selftest_logg l') == original_legacy)
        install()
        sql("update fixture set mode='maintenance_failed';")
        observe('maintenance_actual_error', value('select zeus_natt.maintenance_command()'))
        install()
        observe('watchdog', prefix + "update zeus_natt.pass set deadline=clock_timestamp()+interval '1 second';" + step * 3 + finish, status='watchdog')
        install()
        check('unknown profile rejected', 'nightly_unknown_profile' in sql("set zeus_natt.profile='arbitrary';select zeus_natt.start();", ok=False).stderr)
        # Sites requests only the newest 200 log rows, then keeps the first
        # row per function. Reproduce S1 with 206 catalog entries: the early
        # failing suite and an unrefreshed pass control both leave that window.
        report['window_growth'] = {}
        for label, mode, command_kind, status in (
            ('failed_206', 'ordinary_failed', 'finish', 'failed'),
            ('unfinished_206', 'passed', 'abort', 'running'),
            ('cross_day_206', 'ordinary_failed', 'cross_day', 'failed'),
            ('passed_206', 'passed', 'finish', 'passed'),
        ):
            install()
            sql("""do $$begin for n in 1..203 loop
              execute format('create function public.zeus_selftest_10_growth_%s() returns table(test text,ok bool,detalj text) language sql as %L',
                lpad(n::text,3,'0'), 'select ''growth fixture'',true,''ok''');
              end loop;end$$;""")
            check(label + ' catalog size', value('select jsonb_array_length(zeus_natt.catalog())') == '206')
            sql("update fixture set mode='" + mode + "';")
            message = prefix
            if command_kind == 'cross_day':
                message += "update zeus_selftest_logg set kord_at=kord_at-interval '1 day' where funktion='zeus_natt_pass';"
            message += step * 206 + ('select 1/0;' if command_kind == 'abort' else finish)
            observe(label, message, status=status, green=status == 'passed')
            window = json.loads(value("""with recent as (
              select * from zeus_selftest_logg order by kord_at desc limit 200
            ), latest as (
              select distinct on(funktion) * from recent order by funktion,kord_at desc
            ) select jsonb_build_object('rows',(select count(*)from recent),
              'controls',(select count(*)from latest where funktion='zeus_natt_pass'),
              'red',(select count(*)from latest where ok<totalt),
              'early_failure_visible',exists(select 1 from recent where funktion='zeus_selftest_00_ordinary'))"""))
            report['window_growth'][label] = window
            check(label + ' actual bounded window', window['rows'] == 200)
            check(label + ' early suite really outside window', not window['early_failure_visible'])
            check(label + ' current pass control visible in Sites window', window['controls'] == 1)
            check(label + ' Sites window classification', (window['red'] == 0) is (status == 'passed'))
            if command_kind == 'cross_day':
                check('cross-day refresh preserves both Stockholm dates', value("""select
                  count(distinct(kord_at at time zone 'Europe/Stockholm')::date)=2
                  and bool_and(ok<totalt) from zeus_selftest_logg where funktion='zeus_natt_pass'""") == 't')
        # N8 (Claude 5e93b40c, mutant X5): the refresh after each ordinary
        # suite step must itself keep the control inside the Sites window.
        # Interrupt after 205 of 206 steps, before 226's late inventory step
        # and before finish, so no other guard call can hide its removal.
        step_guard = """    status=case when state='catalog_changed' then 'catalog_changed' else status end where id=r.id;
  perform zeus_natt.legacy_guard(r.id);"""
        n8_message = prefix + step * 205 + 'select 1/0;'
        report['step_guard'] = {}
        for label, runner in (('candidate', None),
                              ('mutant_no_guard_after_suite_step',
                               mutant(step_guard, step_guard.replace('\n  perform zeus_natt.legacy_guard(r.id);', '')))):
            install(runner)
            growth()
            observe('n8_' + label, n8_message, status='running')
            check('n8_' + label + ' late inventory not reached',
                  value("select count(*) from zeus_natt.result where funktion='zeus_selftest_utforska_226'") == '0')
            report['step_guard'][label] = sites_window()
        candidate, weakened = report['step_guard']['candidate'], report['step_guard']['mutant_no_guard_after_suite_step']
        check('N8 control visible after ordinary suite steps', candidate['rows'] == 200
              and candidate['controls'] == 1 and candidate['red'] >= 1 and not candidate['early_failure_visible'])
        check('N8 mutant without step guard detected', weakened['controls'] == 0)
        report['step_guard']['mutant_detected'] = True
        # N9: a failed pass followed by a passed pass on the same Stockholm day.
        # Sites keeps the newest row per function; the day stays red there too.
        n9_guard = """          and not exists(select 1 from public.zeus_selftest_logg o
            where o.funktion='zeus_natt_pass' and o.id<>l.id and o.ok<o.totalt
              and (o.kord_at at time zone 'Europe/Stockholm')::date =
                  (l.kord_at at time zone 'Europe/Stockholm')::date) then 1 else 0 end,"""
        report['same_day_rerun'] = {}
        for label, runner in (('candidate', None),
                              ('mutant_rerun_hides_red_pass', mutant(n9_guard, '          then 1 else 0 end,'))):
            install(runner)
            sql("update fixture set mode='ordinary_failed';")
            first = sql(value('select zeus_natt.command()'), ok=False)
            check('n9_' + label + ' first pass fails', first.returncode != 0)
            sql("update fixture set mode='passed';")
            second = sql(value('select zeus_natt.command()'), ok=False)
            a = json.loads(value('select zeus_natt.assessment(' + latest + ')'))
            check('n9_' + label + ' rerun itself passes', a['status'] == 'passed' and second.returncode == 0)
            report['same_day_rerun'][label] = {
                'window': sites_window(),
                'controls': json.loads(value("select jsonb_agg(jsonb_build_object('ok',ok,'same_day_red_pass',fel->0->'same_day_red_pass') order by kord_at) from zeus_selftest_logg where funktion='zeus_natt_pass'")),
                'day_all_green': value('select bool_and(ok=totalt) from zeus_selftest_logg') == 't'}
        rerun = report['same_day_rerun']['candidate']
        check('N9 rerun keeps Sites red like the day consumers', rerun['window']['red'] >= 1
              and rerun['controls'] == [{'ok': 0, 'same_day_red_pass': False}, {'ok': 0, 'same_day_red_pass': True}]
              and not rerun['day_all_green'])
        check('N9 mutant detected', report['same_day_rerun']['mutant_rerun_hides_red_pass']['window']['red'] == 0)
        report['same_day_rerun']['mutant_detected'] = True
        # Gemini on #844: a reused connection keeps the temp session marker. A
        # finished pass may be followed by a new pass in the same session; an
        # unfinished pass in the same session still refuses a second start.
        guard = """    if exists(select 1 from pg_temp.zeus_natt_session s left join zeus_natt.pass p on p.id=s.id
              where p.finished_at is null) then"""
        report['session_reuse'] = {}
        for label, runner in (('candidate', None),
                              ('mutant_marker_always_refuses', mutant(guard, '    if true then')),
                              ('mutant_no_session_guard', mutant(guard, '    if false then'))):
            install(runner)
            command = value('select zeus_natt.command()')
            twice = sql(command + ' ' + command, ok=False)
            passes = value("select string_agg(status, ',' order by started_at) from zeus_natt.pass")
            install(runner)
            restart = sql(prefix + step + "SET zeus_natt.profile='ordinary';BEGIN;SELECT zeus_natt.start();COMMIT;", ok=False)
            report['session_reuse'][label] = {
                'reused_session_two_passes': twice.returncode == 0 and passes == 'passed,passed',
                'unfinished_restart_refused': restart.returncode != 0 and 'nightly_session_already_started' in restart.stderr,
                'passes_after_restart': value('select count(*) from zeus_natt.pass')}
        reuse = report['session_reuse']
        check('reused session runs a second full pass', reuse['candidate']['reused_session_two_passes'])
        check('unfinished pass blocks a second start in its session', reuse['candidate']['unfinished_restart_refused']
              and reuse['candidate']['passes_after_restart'] == '1')
        check('mutant refusing every reused session detected', not reuse['mutant_marker_always_refuses']['reused_session_two_passes'])
        check('mutant without session guard detected', not reuse['mutant_no_session_guard']['unfinished_restart_refused'])
        # Review P3-3 on #844: a second finish() in the same session never
        # re-assesses a finished pass (here a later runtime change would turn it failed).
        early_return = '  if r.finished_at is not null then return; end if;\n'
        report['second_finish'] = {}
        for label, runner in (('candidate', None), ('mutant_reassesses', mutant(early_return, ''))):
            install(runner)
            sql(prefix + step * 3 + 'BEGIN;SELECT zeus_natt.finish();COMMIT;'
                + 'create function runtime_revision()returns int language sql as $$select 4$$;'
                + 'BEGIN;SELECT zeus_natt.finish();COMMIT;', ok=False)
            report['second_finish'][label] = value('select status from zeus_natt.pass')
        check('second finish keeps the recorded outcome', report['second_finish']['candidate'] == 'passed')
        check('mutant re-assessing on second finish detected', report['second_finish']['mutant_reassesses'] == 'failed')
        install()
        report['midnight'] = exercise_midnight(sql, PACKAGE)
        check('H2 midnight scenarios and separate-clock mutant', report['midnight']['passed']
              and report['midnight']['mutant']['detected'])
        report['passed'] = True
    finally:
        run(['docker', 'rm', '-f', name])
        report['container_removed'] = name not in run(['docker', 'ps', '-a', '--format', '{{.Names}}']).stdout.splitlines()
        args.evidence.write_text(json.dumps(report, indent=2) + '\n')
        print(json.dumps({k: v for k, v in report.items() if k != 'scenarios'}, indent=2))


if __name__ == '__main__':
    main()
