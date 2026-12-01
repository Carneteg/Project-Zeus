"""Kör #1210 på en separat kopia av samma G0-projekt innan vattensidans plan godkänns."""
from contextlib import contextmanager
import json
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile


GREEN = "zeus_selftest_g0_med_produkttester_order_gron"
CROSS = "zeus_selftest_g0_med_produkttester_order_b18"
NO_VISIT = CROSS + "_utan_besok"
UNMARKED = CROSS + "_utan_markor"
ROOT = Path(__file__).resolve().parents[2]
PIN = Path(__file__).with_name("g0_orderkvitto_b18_kalla")
WEBBPROV = ("WEBBPROV: vattenstand | tal | cm", "WEBBPROV: badtemperatur | tal | °C")


@contextmanager
def clone(db, name):
    if (db.name, name) not in ((GREEN, CROSS), (CROSS, NO_VISIT), (CROSS, UNMARKED)):
        raise RuntimeError("Endast korsprovets namngivna kloner får skapas.")
    guard = db.json("""
select to_jsonb(current_database()=:'name' and inet_server_addr() is null
and current_setting('zeus.g0_fixture',true)='local-only'
and to_regclass('supabase_migrations.schema_migrations') is null);
""", name=db.name)
    if not guard or {nic for _, nic in socket.if_nameindex()} != {"lo"}:
        raise RuntimeError("Korsprovet kräver en markerad kastbar databas och egen nätlös namnrymd.")
    admin = type(db)(db.container, "postgres")
    admin.execute(f"create database {name} template {db.name};")
    try:
        admin.execute(f"alter database {name} set zeus.g0_fixture='local-only';")
        yield type(db)(db.container, name)
    finally:
        admin.execute(f"drop database {name};")


@contextmanager
def snapshot_for_cross(db, repo, fixture, plan, order, job):
    # Spara precis före den nya planen. Originalets prisprov och hela arbetsträd är opåverkade.
    if not PIN.is_dir():
        # Utanför den namngivna B18-stapeln körs den befintliga äldre kvittovägen.
        yield lambda: print("G0 B18-korsprov kördes inte, det separata pinnade paketet är inte beställt.", flush=True)
        return
    with clone(db, CROSS) as cross, tempfile.TemporaryDirectory(prefix="g0-b18-") as work:
        checkout = Path(work) / "product"
        shutil.copytree(repo.directory, checkout)
        data = {"container": cross.container, "database": cross.name, "checkout": str(checkout),
                "repo": repo.repo, "description": repo.description, "git_sha": repo.head(),
                "fixture": fixture, "plan": plan, "order": order, "job": job}

        def run_cross():
            subprocess.run([sys.executable, "-I", str(Path(__file__).resolve())],
                           input=json.dumps(data).encode(), check=True)
        yield run_cross


def both_publications(db, repo, state):
    from tests.db.g0_orderkvitto_b18 import publication_for
    from tests.db.g0_orderkvitto_runner import LocalClient
    from cloud import projektpr

    def publish(order, service, gh, sha, *, sleep):
        # Vid denna punkt har samma order redan lämnats, granskats och squashats på en enda
        # Git-revision. PostgreSQL kopieras före första publicerings- eller besöksanropet.
        negatives = {}
        for name, ordinary_visit in ((NO_VISIT, False), (UNMARKED, True)):
            with clone(db, name) as negative:
                missing = publication_for(negative, repo, state, receive=False, ordinary_visit=ordinary_visit)(
                    order, projektpr.Databas(LocalClient(negative), service.worker_id), gh, sha, sleep=sleep)
                assert missing["utfall"] == "ofullstandig" and missing["kvitto"]["saknas"] == ["besoksrad"], missing
                negatives[name] = missing["b18_prov"]
        accepted = publication_for(db, repo, state, receive=True)(order, service, gh, sha, sleep=sleep)
        assert accepted["utfall"] == "klar" and accepted["klar"] is True, accepted
        neutral = ("order_id", "head_sha", "merge_sha", "krav_sha256", "levererade_bytes_sha256")
        for result in negatives.values():
            assert all(result[k] == accepted["b18_prov"][k] for k in neutral)
            assert result["besok_id"] is None
        assert accepted["b18_prov"]["besok_id"]
        print("G0 B18: samma order och squash i alla tre kvittoprov: "
              + json.dumps({"order":order["order_id"], "projekt":order["project_id"], "sha":sha,
                            "utan_sidvisning":negatives[NO_VISIT], "enbart_omarkt":negatives[UNMARKED],
                            "med_sidvisning":accepted["b18_prov"]}, ensure_ascii=False), flush=True)
        return accepted
    return publish


def main():
    if {nic for _, nic in socket.if_nameindex()} != {"lo"}:
        raise RuntimeError("B18:s kopia får bara köras i G0-provets nätlösa namnrymd.")
    data = json.load(sys.stdin)
    if data["database"] != CROSS:
        raise RuntimeError("B18-källan hör endast till korsprovets egen databas.")
    sys.path.insert(0, str(ROOT))
    import cloud
    cloud.__path__ = [str(PIN / "cloud"), *cloud.__path__]
    from cloud import leveransprov, production_release, projektpr
    for module in (leveransprov, production_release, projektpr):
        if Path(module.__file__).resolve().parent != PIN / "cloud":
            raise RuntimeError(f"Saknar pinnad B18-modul: {module.__name__}")
    from tests.db.g0_repokvitto_worker import Database, LocalGitHub
    from tests.db.g0_orderkvitto_floede import prove_product_order

    db = Database(data["container"], CROSS)
    assert db.json("select to_jsonb(current_database()=:'n' and current_setting('zeus.g0_fixture',true)='local-only' and inet_server_addr() is null);", n=CROSS)
    assert db.json("select to_jsonb(to_regprocedure('public.zeus_webbprov_krav_387(text[])') is null);")
    db.execute((PIN / "supabase/migrations/387_funktionskvitto.sql").read_text())
    repo = LocalGitHub(Path(data["checkout"]))
    repo.repo, repo.description = data["repo"], data["description"]
    assert repo.head() == data["git_sha"]
    prove_product_order(db, data["fixture"], repo, data["plan"], data["order"], data["job"],
                        webbprov=WEBBPROV, prepare_publication=both_publications, expected_publication="klar")


if __name__ == "__main__":
    main()
