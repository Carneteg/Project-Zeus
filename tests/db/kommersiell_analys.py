"""Bygg SQL för en tom, kastbar PostgreSQL-bas. Kör med python3 tests/db/kommersiell_analys.py | psql -X -v ON_ERROR_STOP=1."""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def fragment(number, start, end):
    source = next((ROOT / "supabase/migrations").glob(f"{number}_*.sql")).read_text()
    i = source.index(start)
    return source[i:source.index(end, i) + len(end)]


def sql():
    fixture = Path(__file__).with_suffix(".sql").read_text()
    baseline = "\n".join([
        fragment("091", "create view zeus_projekt_besok_7d", ";"),
        fragment("145", "CREATE OR REPLACE FUNCTION public.zeus_projektrapport_skriv", "end $$;"),
        fragment("452", "create or replace function public.zeus_produktforslag_rollpaket_433", "$$;"),
    ])
    fixture = fixture.replace("-- BASLINJE", baseline)
    return re.sub(r"^\\ir (.*)$", lambda m: (Path(__file__).parent / m[1]).read_text(),
                  fixture, flags=re.MULTILINE)


if __name__ == "__main__":
    print(sql())
