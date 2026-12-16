"""Jämför provens domar med 419:s nattfönster vid tre svenska klockslag."""
from pathlib import Path
import re
import subprocess
import sys

ROT = Path(__file__).resolve().parents[2]
TIDER = ("03:00", "12:00", "22:30")
NATTFEL = "ett stopp som inte är tillfälligt: nattfönstret 03:00–03:45 svensk tid"
BETEENDE = Path("tests/db/projektledare_agerar_425.sql")
SVITER = {
    "zeus_selftest_projektledare_fore_plan_410": 5,
    "zeus_selftest_felko_omkorning_419": 6,
    "zeus_selftest_projektledare_agerar_425": 8,
}

# Kör originalets predikat. Styr bara anrop med transaktionens tid, så att
# 419:s egna gränsprov med explicita vinter- och sommartider fortfarande gäller.
FONSTER = r"""
do $$
begin
  if current_database() !~ '^zeus_selftest[a-z0-9_]*_pl425_[0-9]+(_m424)?$' then
    raise exception 'tidsprov kräver en kastbar 425-bas';
  end if;
  execute replace(pg_get_functiondef('public.zeus_felko_nattfonster_419(timestamptz)'::regprocedure),
    'public.zeus_felko_nattfonster_419(', 'pg_temp.fonster(');
end $$;
create or replace function public.zeus_felko_nattfonster_419(p_at timestamptz)
returns boolean language sql stable set search_path = public as $$
  select pg_temp.fonster(case when p_at=now() then timestamptz '2026-01-15 TID Europe/Stockholm' else p_at end)
$$;
select 'klocka', zeus_felko_nattfonster_419(now());
"""


def kor(db, tid):
    sql = (ROT / BETEENDE).read_text(encoding="utf-8")
    if sql.count("\nbegin;\n") != 1 or not sql.rstrip().endswith("rollback;"):
        raise ValueError(f"{BETEENDE} saknar väntad provtransaktion")
    # Varje självtest får en egen transaktion. Beteendeprovet har redan en.
    fonster = FONSTER.replace("TID", tid)
    sviter = "".join(
        f"begin;\n{fonster}\nselect '{fn}', test, "
        f"case when ok is false and detalj='{NATTFEL}' then 'natt' "
        f"when ok then 't' else 'f' end from public.{fn}();\nrollback;\n"
        for fn in SVITER
    )
    svar = subprocess.run(
        ["psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-d", db, "-f", "-"],
        input=sviter + sql.replace("\nbegin;\n", "\nbegin;\n" + fonster),
        text=True, capture_output=True,
    )
    if svar.returncode:
        raise RuntimeError(f"{tid} {BETEENDE} {svar.stderr[-1500:]}")
    domar = {}
    klockor = []
    for rad in svar.stdout.splitlines():
        if rad.startswith("klocka|"):
            klockor.append(rad)
            continue
        namn, rest = rad.split("|", 1)
        test, ok = rest.rsplit("|", 1)
        if namn.isdigit():
            namn, test = str(BETEENDE), namn
        if (namn, test) in domar or ok not in ("t", "f", "natt"):
            raise ValueError(f"{tid} oväntad provrad {rad}")
        domar[namn, test] = ok
    if klockor != ["klocka|" + ("t" if tid == "03:00" else "f")] * (len(SVITER) + 1):
        raise ValueError(f"{tid} fel nattfönster {klockor}")
    if {t for n, t in domar if n == str(BETEENDE)} != {str(i) for i in range(1, 17)}:
        raise ValueError(f"{tid} saknar väntade fall 1–16")
    for namn, antal in SVITER.items():
        if sum(n == namn for n, _ in domar) != antal:
            raise ValueError(f"{tid} väntade {antal} prov i {namn}")
    return domar


def kalla(namn, test):
    if namn == str(BETEENDE):
        fil, sok = BETEENDE, f"insert into prov425 values ({test},"
    else:
        fil, = (ROT / "supabase/migrations").glob(namn[-3:] + "_*.sql")
        fil = fil.relative_to(ROT)
        sok = f"function public.{namn}("
    rader = (ROT / fil).read_text(encoding="utf-8").splitlines()
    start = next(i for i, rad in enumerate(rader) if sok in rad)
    radnr = next((i for i in range(start, len(rader)) if test in rader[i]), start)
    return f"{fil}:{radnr + 1}"


def rapport(utfall):
    fel = []
    for namn, test in sorted(set().union(*(d.keys() for d in utfall.values()))):
        domar = [utfall[t].get((namn, test)) for t in TIDER]
        if all(v == "t" for v in domar):
            continue
        plats = kalla(namn, test)
        farg = {"t": "grön", "f": "röd", "natt": "röd", None: "saknas"}
        serie = " ".join(f"{t}=" + farg[v]
                         for t, v in zip(TIDER, domar))
        typ = "TIDSSKILLNAD" if len(set(domar)) > 1 else "ALLTID RÖD"
        print(f"{typ} {plats} {namn} {test} {serie}", flush=True)
        # 461:s kända regression i basen före 461. Visa den, men låt endast
        # den dokumenterade kombinationen passera. Ordinarie prov körs separat.
        if not (namn == "zeus_selftest_projektledare_agerar_425" and test.startswith("8. omkörningen:")
                and domar == ["natt", "t", "t"]):
            fel.append(plats)
    return fel


def main(db):
    if not re.fullmatch(r"zeus_selftest[a-z0-9_]*_pl425_[0-9]+(_m424)?", db):
        raise ValueError("tidsprov kräver en kastbar 425-bas")
    utfall = {tid: kor(db, tid) for tid in TIDER}
    print(f"Tidsprov {db} – {len(utfall[TIDER[0]])} prov vid {', '.join(TIDER)} CET")
    return int(bool(rapport(utfall)))


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
