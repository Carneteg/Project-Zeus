"""Snabbspår i Kontrakt. Klockläsningar är kandidater, tidsprov.py jämför utfall."""
import contextlib
import io
from pathlib import Path
import re
import sys
import unittest

DB = Path(__file__).resolve().parent / "db"
sys.path.insert(0, str(DB))
import tidsprov


# Relativa avstånd som now() - interval '1 minute' säger inget om klockslag.
NU = r"(?:now\s*\(\s*\)|clock_timestamp\s*\(\s*\)|current_timestamp\b)"
TID = re.compile(
    r"\b(?:current_time|localtime)\b"
    rf"|\bextract\s*\(\s*(?:hour|minute|second)\s+from\s+\(?{NU}"
    rf"|\b{NU}(?:\s+at time zone\s+'[^']+')?\s*\)?\s*::\s*time\b"
    rf"|\b(?:\w+_)?nattfonster_\d+\s*\(\s*{NU}",
    re.I,
)


def kandidater(text):
    for nr, rad in enumerate(text.splitlines(), 1):
        if not rad.lstrip().startswith("#") and TID.search(rad.split("--", 1)[0]):
            yield nr


class Tidsprov(unittest.TestCase):
    def test_lista_klocklasningar(self):
        for fil in sorted(DB.rglob("*")):
            if fil.suffix in (".sql", ".sh"):
                for nr in kandidater(fil.read_text(encoding="utf-8")):
                    print(f"TIDSKANDIDAT {fil.relative_to(DB.parents[1])}:{nr}")

    def test_klockslag_och_relativa_tider(self):
        sql = """select current_time;
        select extract(hour from now() at time zone 'Europe/Stockholm');
        select (clock_timestamp() at time zone 'UTC')::time;
        select zeus_felko_nattfonster_419(now());
        select now() - interval '1 hour';
        -- select localtime;
        select current_timestamp::timestamptz;
        select zeus_felko_nattfonster_419('2026-01-15 12:00+01');"""
        self.assertEqual(list(kandidater(sql)), [1, 2, 3, 4])

    def test_tidskillnad_ger_fil_rad_och_alla_tider(self):
        nyckel = (str(tidsprov.BETEENDE), "16")
        utfall = {tid: {nyckel: "t" if tid != "22:30" else "f"} for tid in tidsprov.TIDER}
        logg = io.StringIO()
        with contextlib.redirect_stdout(logg):
            self.assertEqual(len(tidsprov.rapport(utfall)), 1)
        self.assertRegex(logg.getvalue(), r"TIDSSKILLNAD tests/db/projektledare_agerar_425.sql:\d+ ")
        self.assertIn("03:00=grön 12:00=grön 22:30=röd", logg.getvalue())

    def test_endast_kant_nattfel_tillats(self):
        nyckel = ("zeus_selftest_projektledare_agerar_425", "8. omkörningen:")
        utfall = {tid: {nyckel: "t"} for tid in tidsprov.TIDER}
        with contextlib.redirect_stdout(io.StringIO()):
            utfall["03:00"][nyckel] = "natt"
            self.assertFalse(tidsprov.rapport(utfall))
            utfall["03:00"][nyckel] = "f"
            self.assertTrue(tidsprov.rapport(utfall))

    def test_vagrar_annan_databas(self):
        with self.assertRaises(ValueError):
            tidsprov.main("postgres")
