"""Kör provet på arbetskopians SQL i en nätlös PostgreSQL 16 med lokalt cachad Dockerbild."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import time
import uuid

TESTER = Path(__file__).resolve().parent
REPO = TESTER.parents[1]
BILD = "postgres@sha256:ce81150802644ddfac1db4da9e63be6f2a3818aa6ee98a7a28838aeea65dc37a"
DB = "zeus_selftest_plan400"


def prova(kandidat, motprov):
    namn = "zeus-plan400-" + uuid.uuid4().hex
    docker = ["docker", "exec", "-i", namn]

    def sql(text, db=DB):
        p = subprocess.run([*docker, "psql", "-XqAt", "-v", "ON_ERROR_STOP=1", "-U", "postgres",
                            "-d", db, "-f", "-"], input=text, text=True, capture_output=True)
        if p.returncode:
            raise SystemExit("\n".join(p.stderr.splitlines()[-10:]))
        return p.stdout.strip()

    subprocess.run(["docker", "run", "--pull=never", "--network=none", "--rm", "-d", "--name", namn,
                    "-e", "POSTGRES_HOST_AUTH_METHOD=trust", BILD, "-c", "listen_addresses=",
                    "-c", "fsync=off"], check=True, stdout=subprocess.DEVNULL)
    try:
        for _ in range(60):
            if subprocess.run([*docker, "sh", "-ec",
                               'read p < /proc/1/comm; test "$p" = postgres && pg_isready -q'],
                              capture_output=True).returncode == 0:
                break
            time.sleep(1)
        else:
            raise SystemExit("PostgreSQL startade inte")
        print("PG", sql("show server_version;", "postgres"), flush=True)
        sql(f"""create role anon; create role authenticated; create role service_role bypassrls;
                create role authenticator noinherit; grant anon, authenticated, service_role to authenticator;
                create database {DB};""", "postgres")
        sql((TESTER / "supabase_stubs.sql").read_text())
        ordning = subprocess.check_output([sys.executable, "-I", str(TESTER / "x7_lage.py"),
                                           "ordning", str(REPO)], text=True)
        sys.path.insert(0, str(REPO / "scripts"))
        import migrationsstatus  # STATUS.json plus supabase/migrations/vantar/NNN.json
        vantande = migrationsstatus.las(REPO)["ej_i_drift"]
        bas = ["set client_min_messages=warning;"]
        for rad in ordning.splitlines():
            if rad == "-":
                bas.append("update zeus_installningar set varde='5000' where nyckel='budget.manadstak_totalt_sek';")
            else:
                fil = REPO / rad
                if fil.name[:3] not in vantande and fil != kandidat:
                    bas.append(fil.read_text().replace("create extension if not exists pg_cron;", "-- cronstubben"))
        sql("\n".join(bas))
        hjalpare, marke, _ = (TESTER / "g0_kedja_400.sql").read_text().partition(
            "-- ---------------------------------------------------------------- 1. projekttyper:")
        if not marke:
            raise SystemExit("Hittar inte slutet på 400-provets fixturhjälpare")
        if kandidat:
            sql("begin;\n" + kandidat.read_text() + "\ncommit;")
        prov = (TESTER / "planerarens_leveranskvitto.sql").read_text()
        if motprov:
            subprocess.run(["docker", "cp", str(motprov), namn + ":/tmp/plan400-motprov.sql"], check=True)
            prov = "\\set plan400_motprov true\n" + prov
        print(sql(hjalpare + "\n" + prov))
    finally:
        subprocess.run(["docker", "stop", "-t", "1", namn], check=True, stdout=subprocess.DEVNULL)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    val = parser.add_mutually_exclusive_group()
    val.add_argument("--kandidat", type=Path, help="installera kandidatens SQL i den kastbara basen före ordern")
    val.add_argument("--motprov", type=Path, help="tillfällig SQL enbart i nästa planeringsomgångs testtransaktion")
    args = parser.parse_args()
    prova(args.kandidat.resolve() if args.kandidat else None, args.motprov)
