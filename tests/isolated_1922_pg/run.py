"""Disposable PostgreSQL 16 acceptance test. Never uses an existing cluster."""
import os
from pathlib import Path
import select
import shutil
import subprocess as sp
import tempfile
import time
from uuid import UUID

BIN = ("postgres", "initdb", "pg_ctl", "psql")
MISSING = [name for name in BIN if not shutil.which(name)]


def uid(n):
    return "'" + str(UUID(int=n)) + "'"


def stamp(minute):
    return f"'2027-01-02 12:{minute:02d}:00+00'"


def decision(cell, rev, source, active=True):
    return f"""INSERT INTO lab.decision VALUES
      ({uid(cell)},{uid(3)},{rev},{uid(100*cell+rev)},{stamp(rev)},{active},
       '{source}',repeat('a',64),1,repeat('b',64),60)"""


def fixture(cell):
    return f"""
    INSERT INTO lab.project VALUES({uid(cell)});
    {decision(cell,1,'X')};
    INSERT INTO lab.plan VALUES({uid(10+cell)},{uid(cell)},{uid(3)},1,repeat('c',64),{stamp(2)});
    INSERT INTO lab.binding143(task_id,granskning_id,cell,plan_id,kravversion,kravhash,
                               commit_sha,frusen_at,builder)
      VALUES({uid(20+cell)},{uid(30+cell)},{uid(cell)},{uid(10+cell)},1,repeat('b',64),
             repeat('d',40),{stamp(3)},{uid(41)});
    INSERT INTO lab.work390 VALUES({uid(cell)},{uid(10+cell)},repeat('c',64),1,
        repeat('b',64),{cell},repeat('d',40),repeat('d',40),{stamp(4)},true);
    """


def finish(cell=1, measured=stamp(5), reviewer=42, source="X", obs=50, binding=None,
           now=stamp(6), plan=None, passed=True, release="d"):
    return f"""SELECT lab.finish(ROW({uid(cell)},{uid(3)},1,{uid(100*cell+1)},
        '{source}',repeat('a',64),{uid(plan or 10+cell)},repeat('c',64),
        {binding or cell},repeat('{release}',40),{uid(obs)},{measured},{uid(reviewer)},
        {passed})::lab.evidence,{now})"""


def test(root):
    data = root / "data"
    env = dict(PATH=os.environ["PATH"], LC_ALL="C", HOME=str(root), TZ="UTC")
    # pg_ctl interprets server options through a shell. Only use mkdtemp in /tmp.
    opts = f"-c listen_addresses='' -k {root} -c unix_socket_permissions=0700"
    ctl = ["pg_ctl", "-D", str(data), "-w", "-t", "20"]
    client = ["psql", "-XqAtw", "-v", "ON_ERROR_STOP=1", "-h", str(root),
              "-p", "5432", "-U", "fixture1922", "-d", "postgres"]

    def run(args):
        sp.run(args, env=env, check=True, timeout=30, cwd=root)

    def sql(query, expected=None, error=None):
        p = sp.run(client + ["-v", "VERBOSITY=verbose"], env=env, input=query+";\n",
                   capture_output=True, text=True, timeout=12, cwd=root)
        value = p.stdout.strip()
        if error:
            if p.returncode != 3 or f"ERROR:  {error}:" not in p.stderr:
                raise RuntimeError((query, error, p.stderr))
        elif p.returncode or (expected is not None and value != expected):
            raise RuntimeError((query, expected, value, p.stderr))
        return value

    def start():
        run(ctl + ["-l", str(root / "server.log"), "-o", opts, "start"])

    def count(n):
        sql("SELECT (SELECT count(*) FROM lab.effect),(SELECT count(*) FROM lab.event)",
            f"{n}|{n}")

    def race(first_query, first_result, cell, isolation, expected):
        # Leave writer 1 uncommitted. Prove writer 2 is blocked before commit.
        with sp.Popen(client, env=env, stdin=sp.PIPE, stdout=sp.PIPE,
                      text=True, cwd=root) as first:
            first.stdin.write("BEGIN ISOLATION LEVEL READ COMMITTED; " + first_query + ";\n")
            first.stdin.flush()
            try:
                if not select.select([first.stdout], [], [], 10)[0]:
                    raise RuntimeError("first writer timed out")
                if first.stdout.readline().strip() != first_result:
                    raise RuntimeError("first writer failed")
                count(0)
                commands = ["-c", "BEGIN ISOLATION LEVEL " + isolation,
                            "-c", "SHOW transaction_isolation", "-c", finish(cell), "-c", "COMMIT"]
                with sp.Popen(client + commands, env=dict(env, PGAPPNAME="second1922"),
                              stdout=sp.PIPE, text=True, cwd=root) as second:
                    try:
                        for _ in range(40):
                            if sql("SELECT count(*) FROM pg_stat_activity WHERE "
                                   "application_name='second1922' AND wait_event_type='Lock'") == "1":
                                break
                            time.sleep(.05)
                        else:
                            raise RuntimeError("no concurrent lock observed")
                        first.stdin.write("COMMIT;\n")
                        first.stdin.close()
                        if first.wait(timeout=10) != 0:
                            raise RuntimeError("commit failed")
                        out, _ = second.communicate(timeout=10)
                        if second.returncode or out.splitlines() != [isolation.lower(), expected]:
                            raise RuntimeError(("second writer failed", isolation, expected, out))
                    finally:
                        if second.poll() is None:
                            second.kill()
            finally:
                if first.poll() is None:
                    first.kill()
        print("observed lock:", cell, isolation, expected)

    def revision_race(cell, isolation, expected):
        race(decision(cell, 2, "Y") + " RETURNING rev", "2", cell, isolation, expected)
        sql(f"SELECT rev,state FROM lab.current_status WHERE cell={uid(cell)}", "2|no_effect")
        count(0)

    run(["initdb", "-D", str(data), "--no-locale", "-E", "UTF8", "-U", "fixture1922",
         "--auth-local=trust", "--auth-host=reject"])
    try:
        start()
        print(sql("SHOW server_version"))
        sql(Path(__file__).with_name("model.sql").read_text(encoding="utf-8"))
        sql(fixture(1) + fixture(2))
        sql("SELECT lab.finish(NULL,now())", "missing")
        for kwargs, expected in [
            (dict(source="Y"), "stale"), (dict(plan=12), "plan"),
            (dict(binding=2), "delivery"), (dict(release="e"), "delivery"),
            (dict(reviewer=41), "unverified"), (dict(passed=False), "unverified"),
            (dict(measured=stamp(3)), "time"), (dict(measured=stamp(7)), "time"),
            (dict(now="'2027-01-02 12:06:00.000001+00'"), "time")]:
            sql(finish(**kwargs), expected)
        sql("BEGIN; UPDATE lab.work390 SET kravhash=repeat('f',64); " +
            finish() + "; ROLLBACK", "delivery")
        sql("BEGIN; UPDATE lab.work390 SET verified390=false; " +
            finish() + "; ROLLBACK", "delivery")
        sql("BEGIN; " + finish() + "; ROLLBACK", "new")
        count(0)
        sql("""CREATE FUNCTION lab.fail_event() RETURNS trigger LANGUAGE plpgsql AS $$
               BEGIN RAISE EXCEPTION 'synthetic event failure' USING ERRCODE='P1924'; END $$;
               CREATE TRIGGER inject_failure BEFORE INSERT ON lab.event
               FOR EACH ROW EXECUTE FUNCTION lab.fail_event()""")
        sql(finish(), error="P1924")
        count(0)
        sql("DROP TRIGGER inject_failure ON lab.event")
        sql(fixture(3))
        revision_race(3, "READ COMMITTED", "stale")
        sql(finish(3), "stale")
        sql(fixture(4))
        sql(decision(4,2,"X",False))
        sql(finish(4), "stale")
        count(0)
        sql(fixture(5))
        revision_race(5, "REPEATABLE READ", "unsupported_isolation")
        for level in ("READ UNCOMMITTED", "SERIALIZABLE"):
            sql(f"BEGIN ISOLATION LEVEL {level}; " + finish() + "; COMMIT",
                "unsupported_isolation")
        count(0)
        race(finish(), "new", 1, "READ COMMITTED", "replay")
        count(1)
        print("PASS concurrent writers: new, lock, replay, one effect and one event")
        sql("SET TIME ZONE 'Europe/Stockholm'; " +
            finish(measured="'2027-01-02 13:05:00+01'"), "replay")
        sql(finish(obs=51), "conflict")
        sql(finish(2), "new")
        count(2)
        for table in ("decision", "effect", "event"):
            for action in (f"UPDATE lab.{table} SET rev=rev", f"DELETE FROM lab.{table}",
                           f"TRUNCATE lab.{table} CASCADE"):
                sql("SET ROLE observer1922; " + action, error="42501")
                sql(action, error="P1922")
        sql(decision(1,3,"X"), error="P1923")
        sql(decision(1,2,"Y"))
        sql(decision(1,3,"X"))
        sql(decision(1,2,"Y"), error="P1923")
        sql(decision(2,2,"X",False))
        sql("DELETE FROM lab.work390")
        run(ctl + ["-m", "fast", "stop"])
        start()
        sql(finish(), "replay")
        sql(finish(2), "replay")
        sql("SELECT rev,state FROM lab.current_status ORDER BY cell", "3|no_effect\n2|revoked\n2|no_effect\n2|revoked\n2|no_effect")
        count(2)
        sql("SELECT count(*) FROM lab.effect JOIN lab.event USING(cell,goal,rev)", "2")
        print("PASS normalized time, protection, revision order, restart and cell isolation")
    finally:
        if (data / "postmaster.pid").exists():
            run(ctl + ["-m", "fast", "stop"])


if __name__ == "__main__":
    if MISSING:
        raise SystemExit("NOT RUN: missing " + ", ".join(MISSING))
    if os.geteuid() == 0:
        raise SystemExit("NOT RUN: use a non-root account")
    with tempfile.TemporaryDirectory(prefix="pg1922_", dir="/tmp") as tmp:
        test(Path(tmp))
