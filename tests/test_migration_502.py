"""Kontrollera att 502 är en avgränsad, reversibel ändring av 400 efter 445."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
NAME = "502_betalningskrav.sql"
UP = (ROOT / "supabase/migrations" / NAME).read_text(encoding="utf-8")
DOWN = (ROOT / "supabase/rollback" / NAME).read_text(encoding="utf-8")


class Betalningskrav(unittest.TestCase):
    def test_samma_ankare_i_bada_riktningarna(self):
        fore, efter = re.findall(r"md5\([^\n]+? <> '([0-9a-f]{32})'", UP)
        self.assertIn(f"md5(def) = '{efter}'", DOWN)
        self.assertIn(f"md5(pg_get_functiondef(fn)) <> '{fore}'", DOWN)
        gammal, ny = re.search(r"replace\(def, (\$a\$.*?\$a\$), (\$b\$.*?\$b\$)\)", UP, re.DOTALL).groups()
        self.assertIn(f"replace(def, {ny}, {gammal})", DOWN)
        rader = ny[3:-3].splitlines()
        self.assertEqual(len(rader), 7)
        self.assertEqual(rader[0].replace(r"(?!s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)", "") + " then",
                         gammal[3:-3])
        self.assertTrue(rader[1].lstrip().startswith("-- "))
        self.assertEqual(rader[2].strip(),
                         r"or (v_alla ~* '\mbetalning(?=s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)' and exists (")
        self.assertEqual(rader[3].strip(), r"select 1 from regexp_split_to_table(v_alla, E'\n') r(rad)")
        self.assertRegex(rader[4], r"^ +where rad ~\* '[^']+'$")
        self.assertRegex(rader[5], r"^ +and rad !~\* '\^\(\?:[^']+\)\$'$")
        self.assertEqual(rader[6].strip(), ")) then")

    def test_ingen_andring_av_data_eller_api(self):
        self.assertNotRegex(UP.lower(), r"\b(insert|update|delete|grant|truncate|alter|drop)\b")
        self.assertIn("revoke all on function public.zeus_selftest_betalningskrav_502() "
                      "from public, anon, authenticated, service_role;", UP)
        self.assertIn("drop function if exists public.zeus_selftest_betalningskrav_502();", DOWN)

    def test_testdata_foljer_minimilangd(self):
        fixture = (ROOT / 'tests/db/betalningskrav_502.sql').read_text(encoding='utf-8')
        skalen = re.findall(r"repeat\('a',64\),'(?:godkand|klar)','([^']+)'", fixture)
        malen = re.findall(r"values\(ord_id,plan,projekt,1,'[^']+','([^']+)'", fixture)
        self.assertEqual((len(skalen), len(malen)), (2, 2))
        for text in skalen + malen:
            self.assertGreaterEqual(len(text), 10, text)
