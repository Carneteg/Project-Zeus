"""Disposable PostgreSQL 16 acceptance test. Never uses an existing cluster."""
import hashlib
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


# Git blob IDs on ab8a1fb56af3ccb69fa683f8cbf3e7f7a6e5b6b0 and a7698d10.
SOURCES = (
    ("143_projekt_tillagg.sql", "e302735ff5bfde853b2f9d2a99c6c36bebb736da", [[55,58],[109,123]]),
    ("229_byggorder_budget.sql", "f7c9e079689006e7f9969396570934a380ac1cad", [[215,219]]),
    ("390_projektledare_verkstall.sql", "98cd1bd0a478a4fe400320069c86c575c2b800b0", [[78,88],[151,197]]),
    ("400_g0_kedja.sql", "5b4a358a75ec0d60b6346400fa951642d42a1551", [[214,312]]),
    ("466_k1.sql", "0b6060f2773d25ddeb32cdbe9e9ffd0dc79042a0", [[94,97],[297,302]]),
    ("437_flodesprov.sql", "8506099e3620b7334b51abdfd1d4f79531d01a02", [[182,197]]),
    ("517_slutrelease.sql", "adf9c778c5e4cb3decaab3b9442eb62b9f9f38e6", [[45,137]]),
)


def bridge():
    here = Path(__file__).resolve().parent
    blocks = []
    patches = {}
    for name, blob, ranges in SOURCES:
        data = (here.parents[1] / "supabase" / "migrations" / name).read_bytes()
        if hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest() != blob:
            raise RuntimeError("wrong migration blob: " + name)
        lines = data.decode("utf-8").split("\n")
        for start, end in ranges:
            block = "\n".join(lines[start-1:end])
            if name.startswith(("437_", "517_")):
                patches[name[:3]] = block
            else:
                blocks.append(block)
    sql = (here / "bridge.sql").read_text(encoding="utf-8")
    return (sql.replace("-- PINNED DEFINITIONS", "\n".join(blocks))
            .replace("-- PATCH437", patches["437"]).replace("-- RELEASE517", patches["517"])
            .replace("@CELL@", uid(6)).replace("@ORDER1@", uid(71)).replace("@ORDER2@", uid(72)))


CHAIN = (
    ("390_projektledare_verkstall.sql", "98cd1bd0a478a4fe400320069c86c575c2b800b0", [[40,69],[359,671]]),
    ("410_projektledare_fore_plan.sql", "73d3d798b5b0abc997e187bd219f35ff66d806a4", [[255,269],[328,370],[699,741]]),
    ("425_projektledare_agerar.sql", "307e7d73a6dd03a58e02d3cecf47c8f039483521", [[465,495]]),
    ("440_beslut_utfall.sql", "c4056e2ac80ce4eb1baf0380438dae79a9b463b5", [[123,144]]),
    ("400_g0_kedja.sql", "5b4a358a75ec0d60b6346400fa951642d42a1551", [[106,109]]),
    ("437_flodesprov.sql", "8506099e3620b7334b51abdfd1d4f79531d01a02", [[77,130]]),
    ("509_provkrav_per_del.sql", "99823abe34743259a0b75cb29c3ec5be73fdc3b8", [[32,45],[48,76],[79,124]]),
)


def chain():
    here = Path(__file__).resolve().parent
    blocks = []
    for name, blob, ranges in CHAIN:
        data = (here.parents[1] / "supabase" / "migrations" / name).read_bytes()
        if hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest() != blob:
            raise RuntimeError("wrong chain source: " + name)
        lines = data.decode("utf-8").split("\n")
        for start, end in ranges:
            blocks.append("\n".join(lines[start-1:end]))
    seed = (here / "bridge.sql").read_text(encoding="utf-8")
    seed = seed[seed.index("INSERT INTO board_projects"):seed.index("-- Test adapter only")]
    script = (here / "chain.sql").read_text(encoding="utf-8")
    return (script.replace("-- CELL7 SEED", seed).replace("-- CHAIN SOURCES", "\n".join(blocks))
            .replace("@CELL@", uid(7)).replace("@ORDER1@", uid(73)).replace("@ORDER2@", uid(74))
            .replace("@REPO@", uid(81)).replace("@REVIEWER@", uid(42)).replace("@OTHER@", uid(6)))


def test(root):
    definitions = bridge()
    chain_sql = chain()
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

        # No integration writes until the entire original acceptance run passes.
        sql(fixture(6))
        sql(definitions)
        print("installed md5 517|437", sql(
            "SELECT md5(pg_get_functiondef('public.zeus_projektslut_kvitton_390(uuid,uuid)'::regprocedure)),"
            "md5(pg_get_functiondef('public.zeus_leveranskvitto_innehall_400(jsonb)'::regprocedure))"))
        for flag, result in [("false", "false"), ("true", "true")]:
            sql("""SELECT public.zeus_leveranskvitto_innehall_400(
                '{"gick":true,"krav":[{"typ":"flode","id":"kop"}],
                  "fakta":{"flode":{"kop":FLAG}}}'::jsonb)->>'ok'""".replace("FLAG", flag), result)
        print("verified 437: failed and passed flow")

        def integrated(**kwargs):
            return finish(6, **kwargs).replace("lab.finish(", "lab.integrated(")

        def reject(change, expected):
            sql("BEGIN; " + change + "; " + integrated() + "; SELECT count(*) FROM lab.effect;"
                " SELECT count(*) FROM lab.event; ROLLBACK", expected + "\n2\n2")
            print("rejected:", expected, change)

        reject("DELETE FROM zeus_projekt_leveranskvitton WHERE pr_nummer=11", "chain390")
        reject("UPDATE zeus_projekt_leveranskvitton SET last_commit=repeat('9',40) WHERE pr_nummer=12",
               "chain390")
        reject("UPDATE zeus_projekt_leveranskvitton SET webblasarprov="
               "jsonb_set(webblasarprov,'{fakta,http_status}','503') WHERE pr_nummer=11", "content400")
        reject("UPDATE zeus_granskningar SET godkand=false", "binding143")
        reject("INSERT INTO zeus_projekt_produktkrav SELECT project_id,2,sha256 "
               "FROM zeus_projekt_produktkrav", "binding143")
        reject("UPDATE zeus_projekt_produktkrav SET sha256=repeat('e',64)", "binding143")
        reject("INSERT INTO zeus_projekt_import SELECT id,false FROM board_projects", "context466")
        reject("UPDATE zeus_byggplaner SET status='godkand'", "plan")
        sql(integrated(source="Y"), "stale")
        sql("BEGIN ISOLATION LEVEL REPEATABLE READ; "+integrated()+"; COMMIT", "unsupported_isolation")
        count(2)

        for hold, expected in [
            ("SELECT 'held' FROM zeus_projektledare_arbete_390 FOR UPDATE", "work_busy"),
            (f"DO $las$ BEGIN PERFORM zeus_byggorder_budget_las_projekt({uid(6)}); END $las$; SELECT 'held'", "project_busy"),
            (decision(6, 2, "Y") + " RETURNING 'held'", "project_busy"),
            ("SELECT 'held' FROM board_projects FOR UPDATE", "project_busy"),
            ("SELECT 'held' FROM zeus_byggplaner FOR UPDATE", "plan_busy"),
        ]:
            with sp.Popen(client, env=env, stdin=sp.PIPE, stdout=sp.PIPE,
                          text=True, cwd=root) as owner:
                try:
                    owner.stdin.write("BEGIN; " + hold + ";\n")
                    owner.stdin.flush()
                    if not select.select([owner.stdout], [], [], 10)[0] or owner.stdout.readline().strip() != "held":
                        raise RuntimeError("lock setup failed: " + hold)
                    sql("SET lock_timeout='2s'; " + integrated(), expected)
                    count(2)
                    owner.stdin.write("ROLLBACK;\n")
                    owner.stdin.close()
                    if owner.wait(timeout=10):
                        raise RuntimeError("lock holder failed")
                    print("busy:", hold, expected)
                finally:
                    if owner.poll() is None:
                        owner.kill()

        # Both full receipts still pass before testing replacement on the same plan.
        sql("BEGIN; " + integrated() + "; ROLLBACK", "new")
        count(2)
        partial = ("UPDATE zeus_projekt_leveranskvitton SET status='vantar', "
                   "saknas=ARRAY['webblasarprov'], klar_at=NULL, webblasarprov=NULL WHERE pr_nummer=")
        sql(partial + "11")
        receipt = f"public.zeus_projektslut_kvitton_390({uid(6)},{uid(16)})"
        sql(f"SELECT {receipt} #>> '{{klara,0,ersatt_av}}', "
            f"{receipt} #>> '{{klara,1,mergad_sha}}'", "d"*40 + "|" + "d"*40)
        reject(partial + "12", "chain390")
        reject("UPDATE zeus_projekt_leveranskvitton SET webblasarprov="
               "jsonb_set(webblasarprov,'{fakta,http_status}','503') WHERE pr_nummer=12", "content400")
        sql(integrated(), "new")
        print("verified 517: ersatt_av + full final receipt -> new")
        count(3)
        sql(decision(6, 2, "Y"))
        sql("DELETE FROM zeus_byggplaner; DELETE FROM lab.work390")
        run(ctl + ["-m", "fast", "stop"])
        start()
        sql(integrated(measured="'2027-01-02 13:05:00+01'"), "replay")
        sql(integrated(obs=51), "conflict")
        sql(f"SELECT rev,state FROM lab.current_status WHERE cell={uid(6)}", "2|no_effect")
        sql(f"SELECT count(*) FROM lab.effect JOIN lab.event USING(cell,goal,rev) "
            f"WHERE cell={uid(6)} AND rev=1", "1")
        count(3)
        print("PASS 390/143/229/400/466: busy, reject, new, restart, replay, conflict, one pair")

        sql(fixture(7))
        sql(chain_sql)
        sql("SELECT md5(pg_get_functiondef('public.zeus_projektledare_steg_390(uuid)'::regprocedure))",
            "781ee3613e8cffcb56ab0a475722cd63")

        def register(ticket, version=1, **params):
            proof = finish(7, obs=ticket, **params).split("lab.finish(", 1)[1].split("::lab.evidence", 1)[0]
            sql(f"INSERT INTO lab.receipts1922 VALUES ({uid(ticket)},{version},{proof}::lab.evidence)")

        register(91)
        register(92, version=2)
        register(93, reviewer=41)
        register(94, source="Y")
        register(95, measured=stamp(3))
        register(96, binding=6)
        register(97, passed=False)
        register(98)
        sql("DELETE FROM lab.receipts1922", error="P1922")
        identity = "SET SESSION AUTHORIZATION reviewer1922; "
        accept = f"SELECT lab.accept1922({uid(91)})"
        for command in [
            "SET SESSION AUTHORIZATION observer1922; " + accept,
            identity + f"SELECT public.zeus_projektledare_steg_390({uid(7)})",
            identity + "UPDATE lab.receipts1922 SET version=1",
            identity + finish(7),
            identity + finish(7).replace("lab.finish", "lab.integrated"),
        ]:
            sql(command, error="42501")
        print("verified 5 permission refusals and frozen contract")

        def untouched():
            count(3)
            sql("SELECT lage,(SELECT count(*) FROM agent_events),"
                "(SELECT verified390 FROM lab.work390) FROM zeus_projektledare_arbete_390", "redo|0|f")

        sql("SET SESSION AUTHORIZATION other1922; " + accept, "denied")
        untouched()
        for ticket, outcome in [(90, "denied"), (92, "denied"), (93, "denied"), (94, "stale"),
                                (95, "time"), (96, "binding143"), (97, "unverified")]:
            sql(identity + f"SELECT lab.accept1922({uid(ticket)})", outcome)
            untouched()
            print("receipt refusal", ticket, outcome)

        for change, outcome in [
            ("DELETE FROM zeus_projektmandat", "paused"),
            ("UPDATE lab.controls SET stopped=true", "paused"),
            ("UPDATE lab.controls SET paused=true", "paused"),
            (f"INSERT INTO zeus_agarbeslut(id,project_id,status,beslutsklass) VALUES "
             f"({uid(82)},{uid(7)},'vantar','affar')", "owner"),
            ("UPDATE zeus_granskningar SET oberoende=false", "no_delivery"),
            ("UPDATE zeus_granskningar SET kriterier='[]'", "no_delivery"),
            ("UPDATE agent_tasks SET kravhash=repeat('a',64)", "no_delivery"),
            ("UPDATE zeus_repo_lasningar SET status='fel'", "no_delivery"),
            ("UPDATE zeus_byggplaner SET delar=jsonb_set(delar,'{0,mal}','\"Fel\"')", "order_scope"),
            ("UPDATE zeus_projekt_leveranskvitton SET webblasarprov=NULL WHERE pr_nummer=12", "content400"),
            (decision(7, 2, "Y"), "stale"),
        ]:
            sql("BEGIN; " + change + "; " + identity + accept +
                "; RESET SESSION AUTHORIZATION; SELECT lage,(SELECT count(*) FROM agent_events),"
                "(SELECT count(*) FROM lab.effect),(SELECT count(*) FROM lab.event)"
                " FROM zeus_projektledare_arbete_390; ROLLBACK", outcome + "\nredo|0|3|3")
            print("step refusal", outcome, change)
        untouched()
        sql(identity + accept, "new")
        sql("SELECT lage,orsak FROM zeus_projektledare_arbete_390",
            "klar|aktuell_kravbindning_verifierad")
        count(4)

        def linked():
            sql(f"""SELECT count(*) FROM agent_events e
                JOIN lab.step_link l ON l.step_id=e.id AND l.cell=(e.data->>'project_id')::uuid
                JOIN lab.effect x USING(cell,goal,rev)
                JOIN lab.event h USING(cell,goal,rev)
                JOIN lab.receipts1922 r ON r.id=l.ticket AND r.proof IS NOT DISTINCT FROM x.proof
                WHERE e.event_type='projektledare_steg_390' AND e.data->>'lage'='klar'
                  AND e.data->>'orsak'='aktuell_kravbindning_verifierad'
                  AND e.data->>'plan_id'=({uid(17)}::uuid)::text AND e.data->>'plan_sha'=repeat('c',64)
                  AND e.data->>'kravversion'='1' AND e.data->>'kravhash'=repeat('b',64)
                  AND r.id={uid(91)} AND x.cell={uid(7)} AND x.rev=1""", "1")
            sql("SELECT count(*) FROM agent_events", "1")

        linked()
        sql("DELETE FROM lab.step_link", error="P1922")
        sql(decision(7, 2, "Y"))
        run(ctl + ["-m", "fast", "stop"])
        start()
        sql(identity + accept, "replay")
        sql(identity + f"SELECT lab.accept1922({uid(98)})", "conflict")
        sql("SET SESSION AUTHORIZATION other1922; " + accept, "denied")
        sql(f"SELECT rev,state FROM lab.current_status WHERE cell={uid(7)}", "2|no_effect")
        count(4)
        linked()
        print("PASS step 390/410/425/440 + 509: rights, refusals, linked event, restart, replay")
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
