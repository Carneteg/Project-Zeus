"""385: ett ägaruppdrag på en mening blir ett idékort utan kundbevis (G0, Tobias 2026-12-01).

Beteendet prövas i tests/db/agaruppdrag_385.sql (via tests/db/agaruppdrag_385.sh) och workerns del i
tests/test_ideunderlag.py. Här prövas att filen gör det den säger och inget mer: 148:s zeus_ide_skapa och 110:s
zeus_ide_underlag_skicka ordagrant utom de rader 385 anger, och en återställning som ger tillbaka båda ordagrant.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path
import sys as _sys
from pathlib import Path as _Path
_sys.path.insert(0, str(_Path(__file__).resolve().parent))
import privat  # noqa: E402  ägarbesluten ligger i Carneteg/Zeus-private (Tobias 2026-12-10)

ROOT = Path(__file__).resolve().parents[1]
MIG = ROOT / "supabase/migrations/385_agaruppdrag_utan_belagg.sql"
ATER = ROOT / "supabase/rollback/385_agaruppdrag_utan_belagg.sql"
SQL = MIG.read_text(encoding="utf-8")
ROLLBACK = ATER.read_text(encoding="utf-8")


def funktion(text, namn):
    """Funktionens definition från create till $$; och kroppen mellan $$ (det pg_proc.prosrc bär)."""
    m = re.search(r"create or replace function (?:public\.)?" + re.escape(namn) + r"\(", text)
    assert m, namn
    slut = text.index("$$;", m.start()) + 3
    defn = text[m.start():slut]
    kropp = defn[defn.index("$$") + 2:defn.rindex("$$")]
    return defn, kropp


def md5(s):
    return hashlib.md5(s.encode("utf-8")).hexdigest()


F148 = (ROOT / "supabase/migrations/148_ide_dubblettgrind.sql").read_text(encoding="utf-8")
F110 = (ROOT / "supabase/migrations/110_ide_fran_fil.sql").read_text(encoding="utf-8")


class Kallan(unittest.TestCase):
    def test_kontrollen_overst_bar_148_och_110_kallor(self):
        self.assertIn("'%s'" % md5(funktion(F148, "zeus_ide_skapa")[1]), SQL)
        self.assertIn("'%s'" % md5(funktion(F110, "zeus_ide_underlag_skicka")[1]), SQL)
        self.assertLess(SQL.index("redan installerad"), SQL.index("create function"))

    def test_zeus_ide_skapa_andras_bara_i_agarens_gren(self):
        fore = funktion(F148, "zeus_ide_skapa")[1].splitlines()
        efter = funktion(SQL, "zeus_ide_skapa")[1].splitlines()
        tillagda = [r for r in efter if r not in fore]
        borta = [r for r in fore if r not in efter]
        self.assertEqual(borta, ["  values (v_ws, v_titel, p_kort, v_kalla, p_bevakning_task)"])
        self.assertEqual([r.strip() for r in tillagda], [
            "v_kort jsonb := p_kort;",
            "-- 385: ägarens uppdrag. En tom efterfrågan märks som Zeus antagande (inte belagd) i stället för att nekas.",
            "v_kort := zeus_ide_agarkort_385(p_kort);",
            "fel := zeus_ide_agarkort_fel_385(v_kort);",
            "values (v_ws, v_titel, v_kort, v_kalla, p_bevakning_task)"])
        kropp = "\n".join(efter)
        # Märkningen står i grenen för ett pågående [IDÉUNDERLAG]-uppdrag, före bevakningens gren.
        self.assertLess(kropp.index("\\[IDÉUNDERLAG\\]"), kropp.index("zeus_ide_agarkort_fel_385"))
        self.assertLess(kropp.index("zeus_ide_agarkort_fel_385"), kropp.index("\\[IDÉBEVAKNING\\]"))

    def test_malet_andras_men_inte_kontrollerna(self):
        fore = funktion(F110, "zeus_ide_underlag_skicka")[1]
        efter = funktion(SQL, "zeus_ide_underlag_skicka")[1]
        a, b = fore.index("Underlaget står efter målet."), fore.index("Inget byggs, publiceras eller skickas.")
        c, d = efter.index("Underlaget står efter målet."), efter.index("Inget byggs, publiceras eller skickas.")
        self.assertEqual(fore[:a], efter[:c])
        self.assertEqual(fore[b:], efter[d:])
        mal = efter[c:d]
        self.assertIn("Anropa idea_incomplete bara om titel eller problem", mal)
        self.assertIn("ANTAGANDE (Zeus):", mal)
        self.assertNotIn("Hittar du inte belägg", mal)
        self.assertNotRegex(mal, "Hemlig|offertmallar")  # 111/113/122:s självtest prövar målet mot underlagets text

    def test_fragan_andras_bara_for_agarens_underlag(self):
        f126 = (ROOT / "supabase/migrations/126_ide_signaltyper.sql").read_text(encoding="utf-8")
        fore = funktion(f126, "zeus_ide_fraga")[1]
        efter = funktion(SQL, "zeus_ide_fraga")[1]
        self.assertIn("'%s'" % md5(fore), SQL)
        nytt = efter.index("    || case when jsonb_typeof(i.kort -> 'efterfragan') = 'array'")
        gammal = efter.index("            when (i.sig ->> 'kundproblem')::int = 0")
        self.assertEqual(efter[:nytt] + "    || case " + efter[gammal + len("            "):], fore)
        self.assertIn("ÄGARENS EGET UNDERLAG", efter[nytt:gammal])
        self.assertIn("jsonb_each_text(i.kort -> 'antaganden')", efter[nytt:gammal])
        self.assertEqual(funktion(ROLLBACK, "zeus_ide_fraga")[1], fore)
        self.assertIn("'%s'" % md5(efter), ROLLBACK)

    def test_kortkravet_i_ovrigt_ar_126(self):
        m = re.search(r"foreach k in array (array\[[^\]]+\])", SQL)
        k126 = re.search(r"foreach k in array (array\[[^\]]+\])",
                         (ROOT / "supabase/migrations/126_ide_signaltyper.sql").read_text(encoding="utf-8"))
        self.assertEqual(m.group(1), k126.group(1))
        self.assertIn("return zeus_ide_kort_fel(p_kort);", SQL)
        self.assertNotIn("create or replace function public.zeus_ide_kort_fel", SQL)

    def test_antagandets_text(self):
        self.assertIn("'Inte belagd; ägarens uppdrag, bevis krävs inte före bygget (ägarbeslut 2026-11-28)'::text", SQL)


class Sakerhet(unittest.TestCase):
    def test_ingen_ny_rattighet_eller_destruktiv_sql(self):
        # Utanför de två kopierade funktionerna (prövade ordagrant ovan) skriver filen inget och ger inga rättigheter.
        low = SQL
        for namn in ("zeus_ide_skapa", "zeus_ide_underlag_skicka", "zeus_ide_fraga"):
            low = low.replace(funktion(SQL, namn)[0], "")
        low = "\n".join(r for r in low.lower().splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(low, r"\bgrant\s")
        for ord_ in ("drop ", "delete ", "truncate", "alter table", "insert into", "update "):
            self.assertNotIn(ord_, low)
        self.assertNotIn("zeus_agarbeslut", low)  # ingen ägarfråga
        self.assertNotRegex(low, r"create function public\.zeus_(efterfragan|ide_agarkort|selftest)[^\n]*\n[^\n]*security definer")
        for f in ("zeus_efterfragan_antagande_385()", "zeus_ide_agarkort_385(jsonb)", "zeus_ide_agarkort_fel_385(jsonb)",
                  "zeus_selftest_agaruppdrag_385()"):
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % f, SQL)

    def test_inga_sparrar_for_pengar_mandat_eller_nodstopp_andras(self):
        # Utanför de två kopierade funktionerna nämns varken mandat, budget, inställningar, nödstopp eller nycklar.
        kod = SQL
        for namn in ("zeus_ide_skapa", "zeus_ide_underlag_skicka", "zeus_ide_fraga"):
            kod = kod.replace(funktion(SQL, namn)[0], "")
        kod = "\n".join(r for r in kod.lower().splitlines() if not r.lstrip().startswith("--"))
        for ord_ in ("zeus_projektmandat", "budget", "zeus_installning", "nodstopp", "vault", "zeus_agarbeslut"):
            with self.subTest(ord_=ord_):
                self.assertNotIn(ord_, kod)


class Aterstallning(unittest.TestCase):
    def test_ger_tillbaka_148_och_110_ordagrant(self):
        self.assertEqual(funktion(ROLLBACK, "zeus_ide_skapa")[1], funktion(F148, "zeus_ide_skapa")[1])
        self.assertEqual(funktion(ROLLBACK, "zeus_ide_underlag_skicka")[1], funktion(F110, "zeus_ide_underlag_skicka")[1])
        self.assertIn("'%s'" % md5(funktion(SQL, "zeus_ide_skapa")[1]), ROLLBACK)
        self.assertIn("'%s'" % md5(funktion(SQL, "zeus_ide_underlag_skicka")[1]), ROLLBACK)

    def test_tar_bort_allt_385_skapar(self):
        for f in ("zeus_selftest_agaruppdrag_385()", "zeus_ide_agarkort_fel_385(jsonb)", "zeus_ide_agarkort_385(jsonb)",
                  "zeus_efterfragan_antagande_385()"):
            self.assertIn("drop function if exists public.%s;" % f, ROLLBACK)
        self.assertNotRegex(ROLLBACK.lower(), r"\bdelete\b|\btruncate\b|\bgrant\s")


class Bokforing(unittest.TestCase):
    def test_status_och_summor(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("385", status["i_drift"])
        self.assertNotIn("385", status["ej_i_drift"])
        post = status["driftordning"]["385"]
        self.assertIn(hashlib.sha256(MIG.read_bytes()).hexdigest(), post)
        self.assertIn(hashlib.sha256(ATER.read_bytes()).hexdigest(), post)
        self.assertIn("zeus_selftest_agaruppdrag_385", post)
        self.assertIn("8/8", post)
        self.assertIn("26/0/163/1", post)

    def test_slutprovet_och_reservationen(self):
        sh = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
        self.assertRegex(sh, r'SLUTPROV="[^"]* 385:\d')
        self.assertIn('sh "$DIR/agaruppdrag_385.sh" "$DB"', sh)
        self.assertNotIn('"385_agaruppdrag_utan_belagg.sql" ]; then continue; fi', sh)  # 385 körs i nummerloopen
        rad = json.loads((ROOT / "docs/zeus/reservationer/migrationer/385.json").read_text(encoding="utf-8"))
        self.assertEqual((rad["nummer"], rad["agare"], rad["gren"]), (385, "claude", "claude/g0-agaruppdrag-en-mening"))
        prov = (ROOT / "tests/db/agaruppdrag_385.sh").read_text(encoding="utf-8")
        self.assertIn("test \"$r\" = 8/8", prov)
        self.assertEqual(SQL.count("union all"), 7)  # åtta delar i självtestet

    def test_agarbeslutet_ordagrant(self):
        ab = privat.agarbeslut()
        rubrik = "## 1/12 2026: G0, ett ägaruppdrag på en mening blir ett idékort utan kundbevis (385)"
        beslut = ab.split("\n" + rubrik + "\n", 1)[1].split("\n## ", 1)[0]
        self.assertIn('"Rätta Zeus, kör om G0 (Recommended)"', beslut)
        self.assertIn("G0 stannade vid idéintaget: Zeus kräver fullt affärsunderlag (bl.a. belagd efterfrågan) innan "
                      "ett idékort skapas, trots ditt beslut 28/11 att kundbevis inte ska krävas för att bygga. Hur går "
                      "vi vidare?", beslut)
        self.assertIn('"jag anser dock inte att det skall krävas bevis innan produkten eller tjänsten är byggd på att '
                      'det finns kunder"', beslut)
        self.assertIn("*Claudes tolkning:*", beslut)


if __name__ == "__main__":
    unittest.main()
