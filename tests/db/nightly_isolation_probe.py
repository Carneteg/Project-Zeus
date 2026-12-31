#!/usr/bin/env python3
"""Networkless PostgreSQL regression probe. No connection string or production mode.

Run: python3 tests/db/nightly_isolation_probe.py [--evidence /absolute/file.json]
Exercises one libpq simple-query message, matching cron.use_background_workers=off.
Fixtures here test runner behaviour; they do not replace the real suites.
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import time
import uuid

ROOT = pathlib.Path(__file__).resolve().parents[2]
SQL = ROOT / "docs/reviews/nightly-isolation-2026-11-15"


def rejected_pass(label, run):
    """Only the runner's explicit rejection counts, never a timeout or a previous pass."""
    stderr = run.stderr or ""
    match = re.search(r"nightly_not_passed: pass ([0-9a-f-]{36}), status catalog_changed,", stderr)
    if run.returncode != 0 and match:
        return uuid.UUID(match.group(1))
    raise AssertionError(f"{label} drift: expected catalog_changed; rc={run.returncode}: {stderr[-800:]}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence", type=pathlib.Path)
    parser.add_argument("--image", choices=("postgres:16-alpine", "postgres:17.6-alpine"),
                        default="postgres:17.6-alpine")
    args = parser.parse_args()
    name = "zeus-nightfix-regression-" + uuid.uuid4().hex[:10]
    results = []

    def run(argv, **kw):
        return subprocess.run(argv, capture_output=True, text=True, timeout=45, **kw)

    def query(sql, ok=True, db="postgres"):
        r = run(["docker", "exec", name, "psql", "-XqAt", "-v", "ON_ERROR_STOP=1",
                 "-U", "postgres", "-d", db, "-c", sql])
        if ok and r.returncode:
            raise AssertionError(r.stderr[-3000:])
        return r

    def value(sql):
        return query(sql).stdout.strip()

    def check(label, condition):
        if not condition:
            raise AssertionError(label)
        results.append(label)

    report = {"image": args.image, "network": "none", "checks": results,
              "candidate_sha256": hashlib.sha256((SQL / "runner.sql").read_bytes()).hexdigest()}
    try:
        r = run(["docker", "run", "-d", "--rm", "--network", "none", "--name", name,
                 "-e", "POSTGRES_HOST_AUTH_METHOD=trust", args.image,
                 "-c", "jit=off", "-c", "listen_addresses="])
        if r.returncode:
            raise AssertionError(r.stderr)
        deadline = time.monotonic() + 25
        while True:
            logs = run(["docker", "logs", name])
            if "PostgreSQL init process complete" in logs.stdout + logs.stderr:
                if query("select 1", ok=False).returncode == 0:
                    break
            if time.monotonic() > deadline:
                raise AssertionError("database readiness timeout")
            time.sleep(.15)
        query("""
          create role anon; create role authenticated; create role service_role;
          alter database postgres set cron.use_background_workers='off';
          create table public.zeus_installningar(nyckel text primary key,varde jsonb);
          insert into public.zeus_installningar values('exekverare.molnet','true');
          create table public.agent_workers(name text primary key,enabled boolean,version text);
          insert into public.agent_workers values('zeus-cloud',true,repeat('a',40));
          create or replace function public.zeus_selftest_utforska_226() returns table(test text,ok bool,detalj text)
            language sql as $$select 'maintenance'::text,true,'ok'::text$$;
          create or replace function public.zeus_selftest_molnet_299() returns table(test text,ok bool,detalj text)
            language sql as $$select 'activation'::text,true,'ok'::text$$;

          create table public.zeus_selftest_logg(id uuid primary key default gen_random_uuid(),
            kord_at timestamptz,funktion text,ok int,totalt int,fel jsonb);
          create table public.side_effects(value text);
          create function public.zeus_selftest_01_write() returns table(test text,ok bool,detalj text)
          language plpgsql as $$begin
            insert into side_effects values('must roll back');
            update zeus_installningar set varde='false' where nyckel='exekverare.molnet';
            perform set_config('request.jwt.claims','untrusted',true);
            return query select 'write'::text,true,'ok'::text;
          end $$;
          revoke execute on function public.zeus_selftest_01_write() from public;
          create function public.zeus_selftest_02_role() returns table(test text,ok bool,detalj text)
          language plpgsql as $$begin
            set local role authenticated; reset role;
            return query select 'role'::text,true,'ok'::text;
          end $$;
          create function public.zeus_selftest_03_ok() returns table(test text,ok bool,detalj text)
          language sql as $$select 'ok'::text,true,'ok'::text$$;
          create function public.zeus_selftest_ignore(p int) returns bool language sql as $$select true$$;
        """)
        query((SQL / "runner.sql").read_text())
        original_command = value("select zeus_natt.command()")
        # All 512 steps are sent as ONE message, not psql's per-line execution.
        command = original_command.replace("120s", "200ms")
        check("all-pass message succeeds", query(command).returncode == 0)
        check("all zero-argument suites enumerated", value("select jsonb_array_length(targets)||'/'||next_index from zeus_natt.pass order by started_at desc limit 1") == "5/5")
        check("fixtures rolled back", value("select count(*) from side_effects") == "0")
        check("owner pause preserved", value("select varde from zeus_installningar") == "true")
        check("all inventory receipts", value("select count(*) from zeus_natt.result") == "5")
        for role in ("anon", "authenticated", "service_role"):
            r = query(f"set role {role};select zeus_natt.start();", ok=False)
            check(role + " cannot invoke runner", r.returncode != 0 and "permission denied" in r.stderr)
        query("""
          create function public.zeus_selftest_04_timeout() returns table(test text,ok bool,detalj text)
          language plpgsql as $$begin insert into side_effects values('timeout');
            perform pg_sleep(.6);return query select 'timeout'::text,true,'ok'::text;end$$;
          create function public.zeus_selftest_05_after_timeout() returns table(test text,ok bool,detalj text)
          language sql as $$select 'after'::text,true,'ok'::text$$;
          create function public.zeus_selftest_06_exception() returns table(test text,ok bool,detalj text)
          language plpgsql as $$begin raise exception 'SECRET-MUST-NOT-LEAK';end$$;
          create function public.zeus_selftest_07_null() returns table(test text,ok bool,detalj text)
          language sql as $$select 'null'::text,null::boolean,'null'::text$$;
          create function public.zeus_selftest_08_empty() returns table(test text,ok bool,detalj text)
          language sql as $$select 'empty'::text,true,'empty'::text where false$$;
        """)
        t = time.monotonic()
        r = query(command, ok=False)
        report["timeout_chain_seconds"] = time.monotonic() - t
        check("message outlives one suite timer", report["timeout_chain_seconds"] > .2)
        latest = "(select id from zeus_natt.pass order by started_at desc limit 1)"
        rows = json.loads(value("select jsonb_object_agg(funktion,status) from zeus_natt.result where pass_id=" + latest))
        check("timeout makes cron message fail after commit", r.returncode != 0 and "nightly_not_passed" in r.stderr)
        check("timeout logged", rows["zeus_selftest_04_timeout"] == "timeout")
        check("next suite runs after timeout", rows["zeus_selftest_05_after_timeout"] == "passed")
        check("ordinary exceptions logged", rows["zeus_selftest_06_exception"] == "exception")
        check("exception messages do not leak", "SECRET-MUST-NOT-LEAK" not in value("select fel::text from zeus_selftest_logg"))
        check("null assertion fails", rows["zeus_selftest_07_null"] == "failed")
        check("empty suite not green 0/0", value("select ok||'/'||totalt from zeus_natt.result where pass_id=" + latest + " and funktion='zeus_selftest_08_empty'") == "0/1")
        check("timeout side effects rolled back", value("select count(*) from side_effects") == "0")
        check("timeout chain retains all receipts", len(rows) == 10)
        r = query(command.replace("SELECT zeus_natt.start(); COMMIT;", "SELECT zeus_natt.start(); COMMIT; UPDATE zeus_natt.pass SET deadline=clock_timestamp()+interval '1 second' WHERE status='running';"), ok=False)
        check("watchdog fails full status", r.returncode != 0 and value("select status from zeus_natt.pass order by started_at desc limit 1") == "watchdog")
        check("watchdog leaves remaining suites unrun", value("select next_index from zeus_natt.pass order by started_at desc limit 1") == "0")
        broken = command.replace("SELECT zeus_natt.step(); COMMIT;", "SELECT zeus_natt.step(); COMMIT; SELECT 1/0;", 1)
        check("unexpected outer failure stops message", query(broken, ok=False).returncode != 0)
        interrupted_id = value("select id from zeus_natt.pass order by started_at desc limit 1")
        check("earlier result survives outer failure", value(f"select count(*) from zeus_natt.result where pass_id='{interrupted_id}'") == "1")
        query(command, ok=False)
        check("lost session marked interrupted", value(f"select status from zeus_natt.pass where id='{interrupted_id}'") == "interrupted")
        query("alter database postgres set cron.use_background_workers='on';")
        check("background-worker mode refused", "nightly_requires_libpq_cron_mode" in query(command, ok=False).stderr)
        query("alter database postgres set cron.use_background_workers='off';")
        holder = subprocess.Popen(["docker", "exec", name, "psql", "-XqAt", "-v", "ON_ERROR_STOP=1", "-U", "postgres", "-c",
                                   "BEGIN;SELECT zeus_natt.start();COMMIT;SELECT pg_sleep(2);"],
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        try:
            deadline = time.monotonic() + 4
            while value("select count(*) from zeus_natt.pass where status='running'") != "1":
                if time.monotonic() > deadline:
                    raise AssertionError("holder did not acquire runner lock")
                time.sleep(.05)
            check("overlapping session refused", "nightly_already_running" in query(command, ok=False).stderr)
        finally:
            holder.communicate(timeout=10)
        # The holder's client can exit before the server releases its session lock.
        deadline = time.monotonic() + 4
        while value("select pg_try_advisory_xact_lock(hashtextextended('zeus-nightly-isolation-v1',0))") != "t":
            if time.monotonic() > deadline:
                raise AssertionError("holder did not release runner lock")
            time.sleep(.05)

        # The short timeout above belongs to the timeout fixture. Use the actual
        # runner command for catalogue drift, still one message with all 512 steps.
        marker = "SELECT zeus_natt.start(); COMMIT;"
        if original_command.count(marker) != 1:
            raise AssertionError("expected one committed start before drift")
        fixture = "public.zeus_selftest_01_write()"
        definition = value(f"select pg_get_functiondef('{fixture}'::regprocedure)")
        catalogue = value("select zeus_natt.catalog()")
        for label, change, restore in (
            ("ACL", f"GRANT EXECUTE ON FUNCTION {fixture} TO anon;",
             f"REVOKE EXECUTE ON FUNCTION {fixture} FROM anon;"),
            ("source", f"CREATE OR REPLACE FUNCTION {fixture} "
                       "RETURNS TABLE(test text,ok bool,detalj text) LANGUAGE sql "
                       "AS $$select 'changed',true,'changed'$$;", definition),
        ):
            try:
                drift_result = query(original_command.replace(marker, marker + " " + change), ok=False)
                run_id = rejected_pass(label, drift_result)
                check(label + " drift stops pass", value(
                    f"select status from zeus_natt.pass where id='{run_id}' and finished_at is not null"
                ) == "catalog_changed")
                check(label + " drift rejected before suite invocation", value(
                    f"select status||':'||ok||'/'||totalt from zeus_natt.result where pass_id='{run_id}' "
                    "and funktion='zeus_selftest_01_write' and ordinal=0"
                ) == "catalog_changed:0/1")
            finally:
                query(restore)
                check(label + " fixture restored", value("select zeus_natt.catalog()") == catalogue)
        query("""
          create table public.context_case(mode text);
          insert into context_case values('context');
          create or replace function public.zeus_selftest_utforska_226() returns table(test text,ok bool,detalj text)
          language sql as $$select 'maintenance',false,'selftest226_requires_maintenance'
            union all select 'real assertion',false,'unexpected failure'
              where (select mode from public.context_case)='mixed'$$;
          create or replace function public.zeus_selftest_molnet_299() returns table(test text,ok bool,detalj text)
          language sql as $$select '1. exekverare.molnet är på',false,'av'
            union all select '2. molnets hinder är inte längre molnet_av',false,'molnet_av'
            union all select 'real assertion',false,'unexpected failure'
              where (select mode from public.context_case)='mixed'$$;
        """)
        query("update zeus_installningar set varde='false';")
        for mode, expected in (("context", "blocked_context"), ("mixed", "failed")):
            query("update public.context_case set mode='" + mode + "';")
            query(command, ok=False)
            for suite in ("zeus_selftest_utforska_226", "zeus_selftest_molnet_299"):
                state = value("select status from zeus_natt.result where pass_id=" + latest
                              + " and funktion='" + suite + "'")
                check(suite + " " + mode + " classification", state == ("not_scheduled" if suite.endswith("226") else expected))
        query("update public.context_case set mode='context';")
        query("""create or replace function public.zeus_selftest_molnet_299()
          returns table(test text,ok bool,detalj text) language sql as
          $$select 'unknown assertion',false,null::text$$;""")
        query(command, ok=False)
        check("unknown activation assertion remains failed", value("select status from zeus_natt.result where pass_id="
              + latest + " and funktion='zeus_selftest_molnet_299'") == "failed")
        query("""do $$begin for i in 1..503 loop
          execute format('create function public.zeus_selftest_capacity_%s() returns boolean language sql as %L',i,'select true');
        end loop;end$$;""")
        check("capacity overflow fails closed", "nightly_catalog_capacity" in query(command, ok=False).stderr)
        query("create schema cron; create table cron.job(jobid bigint,jobname text,schedule text,active bool,username text,database text,command text); create table cron.job_run_details(jobid bigint,status text); insert into cron.job values(3,'zeus-sjalvtester','15 2 * * *',true,'postgres','postgres','select public.zeus_kor_sjalvtester_natt()'); create function cron.alter_job(job_id bigint,command text) returns void language sql as $$update cron.job set command=$2 where jobid=$1$$;")
        legacy = re.search(r"CREATE OR REPLACE FUNCTION public\.zeus_kor_sjalvtester_natt\(\).*?end \$\$;",
                           (ROOT / "supabase/migrations/145_nightly_selftests.sql").read_text(), re.S)[0]
        check("cutover refuses unknown legacy source", "nightly_cutover_unknown_legacy_source" in query("BEGIN;" + (SQL / "cutover.sql").read_text(), ok=False).stderr)
        query(legacy)
        query("insert into cron.job_run_details values(3,'running');")
        check("cutover refuses active run", "nightly_cutover_active_run" in query("BEGIN;" + (SQL / "cutover.sql").read_text(), ok=False).stderr)
        check("rejected cutover preserves original job", value("select command from cron.job") == "select public.zeus_kor_sjalvtester_natt()")
        query("delete from cron.job_run_details;")
        query((SQL / "cutover.sql").read_text())
        check("same cron job id and schedule", value("select jobid||'/'||schedule from cron.job") == "3/15 2 * * *")
        check("one cron job", value("select count(*) from cron.job") == "1")
        query("create or replace function public.zeus_kor_sjalvtester_natt() returns table(funktion text,ok integer,totalt integer) language plpgsql security invoker as $$begin return;end$$;")
        check("rollback refuses legacy source drift", "nightly_rollback_legacy_source_changed" in query((SQL / "rollback.sql").read_text(), ok=False).stderr)
        query(legacy)
        query("insert into cron.job_run_details values(3,'running');")
        check("rollback refuses active run", "nightly_rollback_active_run" in query((SQL / "rollback.sql").read_text(), ok=False).stderr)
        query("delete from cron.job_run_details;")
        query((SQL / "rollback.sql").read_text())
        check("rollback restores old command", value("select command from cron.job") == "select public.zeus_kor_sjalvtester_natt()")
        query("update cron.job set command='someone else changed this';")
        check("rollback refuses changed command", query((SQL / "rollback.sql").read_text(), ok=False).returncode != 0)
        # Gemini on #844: a missing installation receipt stops the rollback with
        # its own code while the job runs zeus_natt; it continues only when there
        # is provably nothing to restore.
        query("update cron.job set command=zeus_natt.command(); delete from zeus_natt.installation;")
        check("rollback without receipt refuses while job runs the runner",
              "nightly_rollback_installation_receipt_missing" in query((SQL / "rollback.sql").read_text(), ok=False).stderr)
        check("refused rollback keeps the runner command", value("select command = zeus_natt.command() from cron.job") == "t")
        query("update cron.job set command='select public.zeus_kor_sjalvtester_natt()';")
        nothing = query((SQL / "rollback.sql").read_text(), ok=False)
        check("rollback without receipt and untouched job is a no-op",
              nothing.returncode == 0 and "nightly_rollback_nothing_to_restore" in nothing.stderr
              and value("select command from cron.job") == "select public.zeus_kor_sjalvtester_natt()")
        # Review P1-1 on #844: in Supabase postgres is no superuser and has only SELECT on cron.job; pg_cron's
        # alter_job changes the job itself. Cutover and rollback must work for such a role (the stub alter_job is
        # SECURITY DEFINER like pg_cron's own catalog update), and a row lock on cron.job must not be needed.
        query("""create role zeus_cron_app nosuperuser;
          grant usage on schema cron, zeus_natt to zeus_cron_app;
          grant select on cron.job, cron.job_run_details to zeus_cron_app;
          grant execute on all functions in schema zeus_natt to zeus_cron_app;
          alter table zeus_natt.installation owner to zeus_cron_app;
          alter function cron.alter_job(bigint,text) security definer;
          grant execute on function cron.alter_job(bigint,text) to zeus_cron_app;
          update cron.job set username='zeus_cron_app';""")
        cutover_block = (SQL / "cutover.sql").read_text()
        cutover_block = cutover_block[cutover_block.index("do $cutover$"):]
        as_app = "SET ROLE zeus_cron_app; "
        check("non-superuser has no UPDATE on cron.job",
              value("select has_table_privilege('zeus_cron_app','cron.job','update')") == "f")
        locked = cutover_block.replace("where jobname='zeus-sjalvtester';", "where jobname='zeus-sjalvtester' for update;", 1)
        check("row-locking cutover (057cb642) is refused for the non-superuser",
              locked != cutover_block and "permission denied" in query(as_app + locked, ok=False).stderr)
        check("refused cutover leaves the job", value("select command from cron.job") == "select public.zeus_kor_sjalvtester_natt()")
        query(as_app + cutover_block)
        check("non-superuser cutover sets the runner command", value("select command = zeus_natt.command() from cron.job") == "t")
        query(as_app + (SQL / "rollback.sql").read_text())
        check("non-superuser rollback restores the legacy command",
              value("select command from cron.job") == "select public.zeus_kor_sjalvtester_natt()")
        # Independent fresh databases: each weakened guard must break its own
        # behavioural scenario, rather than merely change a source-text check.
        import importlib.util
        spec = importlib.util.spec_from_file_location("nightly_mutations", SQL / "mutation_probe.py")
        mutations = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mutations)
        report["mutations"] = mutations.exercise(query, SQL)
        check("all runner mutations detected", all(x["detected"] for x in report["mutations"]))
        report["passed"] = True
    finally:
        run(["docker", "rm", "-f", name])
        listing = run(["docker", "ps", "-a", "--format", "{{.Names}}"])
        report["container_removed"] = listing.returncode == 0 and name not in listing.stdout.splitlines()
        report["passed"] = report.get("passed", False) and report["container_removed"]
        if args.evidence:
            args.evidence.write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
