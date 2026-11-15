"""H2 counterexample using only a deterministic local clock in the copied guard.

Called inside the disposable acceptance database. SQL errors are fixture failures,
not caught mutations. Neither the installed candidate nor production is edited.
"""
import json


class Counterexample(AssertionError):
    """A behavioural mismatch, distinct from a broken SQL fixture."""


def exercise(query, package):
    source = (package / 'runner.sql').read_text()
    start = source.index('create function zeus_natt.legacy_guard(')
    end = source.index('end $$;', start) + len('end $$;')
    guard = source[start:end].replace('create function', 'create or replace function', 1)
    declaration = '  guard_at timestamptz := clock_timestamp();\n'
    if guard.count(declaration) != 1:
        raise AssertionError('H2 mutation must identify the captured time exactly once')
    # Reintroduce precisely H2: the day comparison and timestamp write use
    # separate clock readings. Candidate must pass before this mutant counts.
    mutant = guard.replace(declaration, '').replace('guard_at', 'clock_timestamp()')

    def observe(text, before_reads, calls=1):
        # Only this fixture redirects time; all predicates and writes remain
        # the candidate guard's actual SQL. Each query is a fresh psql session.
        timed_guard = text.replace('clock_timestamp()', 'pg_temp.boundary_clock()')
        fixture = '''
          truncate zeus_natt.result,zeus_natt.pass,zeus_selftest_logg cascade;
          insert into zeus_natt.pass(id,targets,cloud_before,profile,context_before)
            values('11111111-1111-1111-1111-111111111111','[]','true','ordinary','{}');
          insert into zeus_selftest_logg(kord_at,funktion,ok,totalt,fel) values
            ('2026-11-14T22:59:30Z','zeus_selftest_fixture',1,1,'[]'),
            ('2026-11-14T22:59:40Z','zeus_natt_pass',0,1,
             '[{"pass_id":"11111111-1111-1111-1111-111111111111"}]');
          create temp sequence boundary_calls;
          create function pg_temp.boundary_clock() returns timestamptz language plpgsql as $$
          declare n int:=nextval('pg_temp.boundary_calls');begin
            return case when n<=BEFORE_READS then '2026-11-14T22:59:59.999999Z'::timestamptz
              else '2026-11-14T23:00:00Z'::timestamptz end;
          end$$;
        '''.replace('BEFORE_READS', str(before_reads))
        invoke = "select zeus_natt.legacy_guard('11111111-1111-1111-1111-111111111111');"
        sql = fixture + timed_guard + invoke * calls + '''
          select jsonb_build_object(
            'previous_day_controls',(select count(*)from zeus_selftest_logg where funktion='zeus_natt_pass'
              and (kord_at at time zone 'Europe/Stockholm')::date='2026-11-14'),
            'previous_day_all_green',(select bool_and(ok=totalt)from zeus_selftest_logg
              where (kord_at at time zone 'Europe/Stockholm')::date='2026-11-14'),
            'control_days',(select count(distinct(kord_at at time zone 'Europe/Stockholm')::date)
              from zeus_selftest_logg where funktion='zeus_natt_pass'),
            'all_controls_red',(select bool_and(ok<totalt)from zeus_selftest_logg where funktion='zeus_natt_pass'),
            'clock_reads',(select last_value from pg_temp.boundary_calls));
        '''
        return json.loads(query(sql).stdout.strip().splitlines()[-1])

    def require_safe(label, observation, days):
        if not (observation['previous_day_controls'] == 1
                and observation['previous_day_all_green'] is False
                and observation['control_days'] == days
                and observation['all_controls_red'] is True):
            raise Counterexample(label + ': ' + json.dumps(observation))

    report = {'scenarios': {}, 'time_fixture_only': True, 'production_calls': 0}
    for label, before_reads, calls, days in (
        ('same_day', 999, 1, 1),
        ('midnight_between_old_separate_reads', 2, 1, 1),
        ('first_call_after_midnight', 0, 1, 2),
        ('two_calls_straddling_midnight', 1, 2, 2),
    ):
        result = observe(guard, before_reads, calls)
        require_safe(label, result, days)
        report['scenarios'][label] = result
    before = observe(mutant, 2)
    try:
        require_safe('separate-clock mutant', before, 1)
    except Counterexample as error:
        report['mutant'] = {'baseline_passed': True, 'detected': True,
                            'counterexample': str(error), 'observation': before}
    else:
        raise AssertionError('H2 separate-clock mutant survived')
    # Leave the real candidate function installed, not the clock-fixture body.
    query(guard)
    report['passed'] = True
    return report
