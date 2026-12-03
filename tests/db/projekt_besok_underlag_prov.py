"""091 + 376 on the existing disposable PostgreSQL 16 delivery-receipt fixture."""
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import re
import subprocess
from uuid import UUID


ROOT = Path(__file__).resolve().parents[2]
REPORT = ROOT / "scripts" / "projekt_besok_underlag.sh"
KEYS = {
    "projekt_id", "fran_exklusiv", "till_inklusiv", "status",
    "sidvisningar_091", "tekniska_sidvisningar_376",
    "oklassificerade_sidvisningar", "verifierade_kunder",
}


def sql(statement):
    return subprocess.check_output(
        ["psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-c", statement], text=True,
    ).strip()


def report(project, start, end, env=None):
    raw = subprocess.check_output(
        ["sh", str(REPORT), project, start, end], text=True, env=env,
    )
    result = json.loads(raw)
    if set(result) != KEYS:
        raise AssertionError(f"Unexpected fields in aggregate: {set(result)}")
    if result["verifierade_kunder"] is not None:
        raise AssertionError("Pageviews cannot verify any customer count")
    return result


def require(result, status, counts):
    actual = (result["sidvisningar_091"], result["tekniska_sidvisningar_376"],
              result["oklassificerade_sidvisningar"])
    if (result["status"], actual) != (status, counts):
        raise AssertionError(f"{result['status']} {actual} instead of {status} {counts}")
    if status == "avlast" and counts[0] != counts[1] + counts[2]:
        raise AssertionError("Subsets no longer partition the original pageviews")


def account(email):
    claims = json.dumps({"role": "authenticated", "email": email,
                         "sub": "00000000-0000-0000-0000-000000000000"}, separators=(",", ":"))
    return {**os.environ, "PGOPTIONS": f"-c role=authenticated -c request.jwt.claims={claims}"}


def utc(value):
    return value.astimezone(timezone.utc).isoformat(timespec="microseconds").replace("+00:00", "Z")


def main():
    if not re.fullmatch(r"zeus_selftest(?:_[a-zA-Z0-9_]+)?_lk376d_[0-9]+", os.environ["PGDATABASE"]):
        raise ValueError("This test requires the disposable delivery-receipt clone")
    project = str(UUID(sql("select project_id from public.zeus_projektbyggen where slug='driftlik376'")))
    other = str(UUID(sql("select project_id from public.zeus_projektbyggen where slug='andra376'")))
    end = datetime.fromisoformat(sql("select clock_timestamp()"))
    start_text, end_text = utc(end - timedelta(days=7)), utc(end)
    # Check 091's previous raw measure before and after the read on this isolated, unchanged set.
    raw_query = ("select sidvisningar from public.zeus_projekt_besok_7d "
                 "where slug='driftlik376'")
    if sql(raw_query) != "5":
        raise AssertionError("091's measured baseline must contain five pageviews")
    owner = account("tobias.carneteg@gmail.com")
    first = report(project, start_text, end_text, owner)
    require(first, "avlast", (5, 3, 2))
    if first != report(project, start_text, end_text, owner) or sql(raw_query) != "5":
        raise AssertionError("Fresh owner sessions did not reproduce the same aggregate")
    require(report(other, start_text, end_text, owner), "avlast", (0, 0, 0))
    require(report(project, "2001-01-01T00:00:00Z", "2001-01-02T00:00:00Z", owner), "avlast", (1, 0, 1))
    no_data = (None, None, None)
    require(report("00000000-0000-0000-0000-000000000001", start_text, end_text, owner),
            "underlag_otillgangligt", no_data)
    require(report(project, start_text, end_text, account("non-owner@example.invalid")),
            "underlag_otillgangligt", no_data)
    require(report(project, end_text, start_text, owner), "ogiltigt_urval", no_data)
    require(report(project, start_text, "2099-01-01T00:00:00Z", owner), "ogiltigt_urval", no_data)
    print("091/376 before=5 after=5 technical=3 unclassified=2 verified_customers=null. "
          "Two owner sessions, historical boundary, foreign/duplicate receipt, RLS and bad windows passed.")


if __name__ == "__main__":
    main()
