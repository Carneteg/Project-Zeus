"""396: ett osäkert anrop på en modell låser inte längre leverantörens alla modeller, och ett tekniskt fel förbrukar inget
baslinjeförsök (G0-körning 2, 2026-12-02, projekt 6d8f06ac).

Beteendet prövas i databasen (tests/db/avstamning_396.sh och .sql). Här prövas att filerna gör det de säger: källorna
före och efter (md5 av funktionskropparna räknas fram ur filerna), att återställningen ger exakt källorna före, att
ändringen av 386:s hantering är de två märkta raderna, rättigheterna, ärendenas källnamn och reservationen.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAMN = "396_avstamning_klingar_av.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
M273 = (ROOT / "supabase/migrations/273_modellanslutning_aterprov.sql").read_text(encoding="utf-8")
M279 = (ROOT / "supabase/migrations/279_objektivt_modellval.sql").read_text(encoding="utf-8")
M386 = (ROOT / "supabase/migrations/386_baslinje_omforsok.sql").read_text(encoding="utf-8")
M363 = (ROOT / "supabase/migrations/363_kritisk_planering.sql").read_text(encoding="utf-8")

FUNKTIONER = {  # namn: (källfil före, md5 före (drift 2026-12-03), md5 efter)
    "zeus_modellanslutning_gate": (M273, "565fe95f4603278dbec3bac69d1f0a15", "4c2cdadc141179a41b7ab31dc63801d7"),
    "zeus_modellanslutning_gate_intern_279": (M279, "bdaaf71640b693f0d6d048db4bbd6515", "0940c6255ecd0724719ab8967287e71e"),
    "zeus_baslinje_omforsok_hantera_386": (M386, "ac9544b21b8e78c9eb6f251caa11fb17", "ee1237694c36cfc0ecc338ee0fa7bc63"),
    # 335:s självtest låser grindens källa; det godtar nu båda (en rad).
    "zeus_selftest_kontrollprov_335": (M363, "ad0b08cfbb48d63007b6a97497925398", "1ee3a5a30d12a53496d1e70c45a21673"),
}


def kropp(text, namn):
    traffar = list(re.finditer(r"(?i)create (?:or replace )?function (?:public\.)?%s\(" % re.escape(namn), text))
    assert traffar, namn
    m = traffar[-1]
    d = re.compile(r"\$[a-z_]*\$").search(text, m.start()).group(0)
    i = text.index(d, m.start())
    return text[i + len(d):text.index(d, i + len(d))]


def md5(text):
    return hashlib.md5(text.encode("utf-8")).hexdigest()


class Kallor(unittest.TestCase):
    def test_fore_och_efter_stammer_med_filerna(self):
        for namn, (kalla, fore, efter) in FUNKTIONER.items():
            with self.subTest(namn=namn):
                self.assertEqual(md5(kropp(kalla, namn)), fore)
                if namn == "zeus_selftest_kontrollprov_335":
                    self.assertEqual([r for r in kropp(SQL, namn).splitlines() if r not in kropp(kalla, namn).splitlines()],
                                     ["        or md5((select prosrc from pg_proc where oid = 'zeus_modellanslutning_gate(uuid,text,text,uuid)'"
                                      "::regprocedure)) not in ('565fe95f4603278dbec3bac69d1f0a15', '4c2cdadc141179a41b7ab31dc63801d7') then"])
                self.assertEqual(md5(kropp(SQL, namn)), efter)
                self.assertEqual(md5(kropp(ROLLBACK, namn)), fore)
                # Kontrollen överst kräver källan före, blocket efter och självtestet källan efter.
                self.assertIn(fore, SQL[:SQL.index("end $kalla396$;")])
                self.assertGreaterEqual(SQL.count(efter), 3)
                self.assertIn(fore, ROLLBACK)
                self.assertIn(efter, ROLLBACK)

    def test_installationen_stoppas_fore_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kalla396$"):SQL.index("end $kalla396$;")]
        self.assertLess(kontroll.index("redan installerad"), kontroll.index("oväntad källa"))
        self.assertLess(SQL.index("end $kalla396$;"), SQL.index("create function public.zeus_modellanslutning_avklingad_396"))

    def test_hanteringen_andras_bara_pa_de_markta_raderna(self):
        fore, efter = kropp(M386, "zeus_baslinje_omforsok_hantera_386"), kropp(SQL, "zeus_baslinje_omforsok_hantera_386")
        tillagt = [r for r in efter.splitlines() if r not in fore.splitlines()]
        borttaget = [r for r in fore.splitlines() if r not in efter.splitlines()]
        self.assertEqual(borttaget, ["     and x.created_at >= greatest(zeus_baslinje_omforsok_fran_386(), "
                                     "coalesce(v_sista, '-infinity'::timestamptz));"])
        self.assertEqual(sum("zeus_baslinje_tekniskt_fel_396" in r for r in tillagt), 2)
        self.assertTrue(all(r.strip().startswith(("--", "if zeus_baslinje_tekniskt", "return null", "end if",
                                                  "and x.created_at", "and not zeus_baslinje")) for r in tillagt), tillagt)

    def test_syskon_slapps_men_modellen_sjalv_spärras(self):
        for namn in ("zeus_modellanslutning_gate", "zeus_modellanslutning_gate_intern_279"):
            k = kropp(SQL, namn)
            with self.subTest(namn=namn):
                self.assertIn("x.id is not distinct from c.id or not zeus_modellanslutning_avklingad_396(x.id)", k)
                self.assertIn("allowed:=c.status='available' and zeus_modellanslutning_nyckel_gallande(c.id);", k)
                self.assertEqual(k.count("zeus_modellanslutning_avklingad_396"), 3)
        avklingad = kropp(SQL, "zeus_modellanslutning_avklingad_396")
        for villkor in ("not in ('credits','quota')", "p.status in ('claimed','transport','reconcile')",
                        "l.status='reserverad'", "interval '60 minutes'", "s.kostnad_sek is not null"):
            self.assertIn(villkor, avklingad)


class Svepet(unittest.TestCase):
    def test_takt_tak_och_slutsteg(self):
        svep = kropp(SQL, "zeus_avstamning_baslinje_svep_396")
        self.assertIn("interval '55 minutes'", svep)
        self.assertIn("v_24 >= 6", svep)
        self.assertIn("'ansvarig', 'claude'", svep)
        self.assertIn("zeus_installning('nodstopp')", svep)
        self.assertLess(svep.index("v_24 >= 6"), svep.index("zeus_projektanalys_begar"))
        # Pengar stäms aldrig av automatiskt.
        self.assertNotIn("zeus_vaxel_avstam", re.sub(r"(?m)'[^']*'", "''", svep))
        self.assertNotIn("update zeus_vaxel_log", svep)

    def test_arendenas_kallor_godtas_av_tabellen(self):
        for kalla in re.findall(r"'kalla', '([^']+)'", SQL):
            self.assertRegex(kalla, r"^[a-z_-]{2,40}$")

    def test_cron_och_aterstallning(self):
        self.assertIn("cron.schedule('zeus-avstamning-baslinje-396', '23 * * * *'", SQL)
        self.assertIn("cron.unschedule('zeus-avstamning-baslinje-396')", ROLLBACK)
        for fn in ("zeus_selftest_avstamning_396()", "zeus_avstamning_baslinje_svep_396()",
                   "zeus_modellanslutning_avklingad_396(uuid)", "zeus_baslinje_tekniskt_fel_396(text, text)"):
            self.assertIn("drop function if exists public." + fn, ROLLBACK)


class Rattigheter(unittest.TestCase):
    def test_inga_nya_api_rattigheter_utom_sjalvtestet(self):
        grants = re.findall(r"(?im)^grant .*$", SQL)
        self.assertEqual(grants, ["grant execute on function public.zeus_selftest_avstamning_396() to service_role;"])
        for fn in ("zeus_modellanslutning_avklingad_396(uuid)", "zeus_baslinje_tekniskt_fel_396(text, text)",
                   "zeus_avstamning_baslinje_svep_396()", "zeus_baslinje_omforsok_hantera_386(uuid)"):
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn,
                          SQL.replace("from public,anon,authenticated,service_role", "from public, anon, authenticated, service_role"))


class Reservation(unittest.TestCase):
    def test_numret_ar_reserverat_for_grenen(self):
        rad = json.loads((ROOT / "docs/zeus/reservationer/migrationer/396.json").read_text(encoding="utf-8"))
        self.assertEqual((rad["nummer"], rad["agare"], rad["gren"]), (396, "claude", "claude/g0-projektstart-rattning"))


if __name__ == "__main__":
    unittest.main()
