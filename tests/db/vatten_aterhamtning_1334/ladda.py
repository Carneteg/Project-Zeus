"""Bygg testens SQL-bas i repots ordinarie installationsordning."""

import json
from pathlib import Path
import subprocess
import sys

repo = Path(sys.argv[1]).resolve()
status = json.loads((repo / "supabase/migrations/STATUS.json").read_text())
skipped = set(status["ej_i_drift"])
order = subprocess.check_output(
    [sys.executable, "-I", str(repo / "tests/db/x7_lage.py"), "ordning", str(repo)],
    text=True,
)
print("set client_min_messages=warning;")
print((repo / "tests/db/supabase_stubs.sql").read_text())
for entry in order.splitlines():
    if entry == "-":
        print(
            "update zeus_installningar set varde='5000' where nyckel='budget.manadstak_totalt_sek';"
        )
    elif Path(entry).name[:3] not in skipped:
        print(
            (repo / entry)
            .read_text()
            .replace("create extension if not exists pg_cron;", "-- lokal cronstubb")
        )
