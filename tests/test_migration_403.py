"""403: tekniska kort i ägarens beslutskö stängs av svepet, och små osäkra modellkostnader stäms av utan fråga
(Tobias 2026-12-03: "fortsätt och bygg den").

Beteendet prövas i databasen (tests/db/tekniska_kort_403.sh och .sql, slutprov 403 i tests/db/selftest.sh). Här prövas
att filerna gör det de säger och inget mer: kontrollen överst med driftens md5, bara pulsen ändras (vid ett ankare),
inga engångsrader, ingen API-roll, 401:s regel för avstämningen, aldrig en öppen PR på samma head, återställningen,
listorna (STATUS, SLUTPROV, CI.md, reservationen) och sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAMN = "403_tekniska_kort_auto.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/tekniska_kort_403.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/tekniska_kort_403.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/403.json").read_text(encoding="utf-8"))

FUNKTIONER = re.findall(r"(?m)^create function public\.(\w+)\(", SQL)
PULS_FORE = "84b31b79d951ec5814edc6614e998c70"
AGARE_401 = "72ceff265dd0b8c4514139d9a6d1f444"
VAXEL_AVSTAM = "79f0898285749a529bd44ae44a7d4f8a"


def utan_kommentarer(sql):
    return re.sub(r"(?m)--.*$", "", sql)


def kropp(namn):
    start = SQL.index("create function public.%s(" % namn)
    slut = [i for i in (SQL.find("end $$;", start), SQL.find("\n$$;", start)) if i >= 0]
    return SQL[start:min(slut)]


class Kallor(unittest.TestCase):
    def test_bara_pulsen_andras_och_bara_vid_ankaret(self):
        self.assertNotRegex(utan_kommentarer(SQL), r"(?i)create\s+or\s+replace\s+function")
        self.assertNotRegex(utan_kommentarer(SQL), r"(?i)\b(drop|alter)\s+function")
        self.assertEqual(len(FUNKTIONER), 8)
        for namn in FUNKTIONER:
            self.assertTrue(namn.endswith("_403"), namn)
        puls = SQL[SQL.index("do $puls403$"):SQL.index("end $puls403$;")]
        self.assertIn("pg_get_functiondef('public.zeus_projektpuls_401()'::regprocedure)", puls)
        self.assertIn("-- 0. Stäng 401:s ärenden vars orsak är borta.", puls)
        self.assertIn("if n <> 1 then", puls)
        self.assertIn("execute replace(v_def, v_ankare, v_tillagg || v_ankare);", puls)
        self.assertIn("perform zeus_tekniska_kort_403();", puls)

    def test_kontrollen_overst_med_driftens_md5(self):
        kontroll = SQL[SQL.index("do $kontroll403$"):SQL.index("$kontroll403$;")]
        self.assertLess(SQL.index("$kontroll403$;"), SQL.index("insert into zeus_installningar"))
        self.assertIn("403: redan installerad", kontroll)
        for sig, m in (("zeus_projektpuls_401()", PULS_FORE),
                       ("zeus_avstamning_agare_401(uuid,numeric,boolean)", AGARE_401),
                       ("zeus_vaxel_avstam(uuid,numeric)", VAXEL_AVSTAM)):
            self.assertIn("('public.%s', '%s')" % (sig, m), kontroll)

    def test_inga_engangsrader_bara_installningen(self):
        toppniva = re.sub(r"(?s)\$\$.*?\$\$|\$(\w+)\$.*?\$\1\$", "", utan_kommentarer(SQL))
        self.assertNotRegex(toppniva, r"(?i)^\s*(update|delete)\b")
        inserts = re.findall(r"(?im)^\s*insert into (\w+)", toppniva)
        self.assertEqual(inserts, ["zeus_installningar"])
        self.assertIn("('projektpuls.avst_agartroskel_sek', '5', '5', 'heltal', 0, 1000", SQL)
        # Inget nämner G0-projektet; ingen städning i migrationen.
        self.assertNotIn("6d8f06ac", SQL)

    def test_md5_efter_ar_samma_i_migration_rollback_och_sjalvtest(self):
        efter = re.search(r"if v is distinct from '([0-9a-f]{32})' then\n    raise exception '403: zeus_projektpuls_401 fick",
                          SQL).group(1)
        self.assertNotEqual(efter, PULS_FORE)
        self.assertIn("= '%s'" % efter, kropp("zeus_selftest_tekniska_kort_403"))
        self.assertIn("if v is distinct from '%s' then" % efter, ROLLBACK)
        self.assertIn("if v is distinct from '%s' then\n    raise exception '403: pulsen fick inte tillbaka" % PULS_FORE,
                      ROLLBACK)


class Rattningarna(unittest.TestCase):
    def test_cockpit_aldrig_oppen_pr_pa_samma_head(self):
        k = kropp("zeus_cockpit_kort_403")
        self.assertIn("b.status = 'vantar' and b.svar is null and b.fragat_av = 'cockpit_atgard'", k)
        self.assertIn("a.underlag ->> 'kallor_ok' is distinct from 'true'", k)
        self.assertIn("a.underlag ->> 'pr' is distinct from v_nr::text", k)
        self.assertIn("when a.underlag ->> 'pr_lage' = 'oppen' and a.underlag ->> 'head_sha' <> v_sha", k)
        self.assertIn("continue when v_skal is null;", k)
        self.assertIn("set status = 'inaktuell'", k)
        self.assertIn("ett kort för en öppen PR på samma head står kvar", PROV_SQL)

    def test_utredning_269s_signal_och_309(self):
        k = kropp("zeus_utredning_kort_skal_403")
        self.assertIn("a.status in ('lost', 'stangd')", k)
        self.assertIn("a.klass = 'info'", k)
        self.assertIn("if a.status = 'pagar' then\n    return null;", k)
        self.assertIn("l.kontroll = a.underlag ->> 'kontroll'", k)
        self.assertIn("t.felko_at is not distinct from s.felko_at", k)
        self.assertNotIn("zeus_arende_uppdatera", kropp("zeus_utredning_kort_403"))
        self.assertNotRegex(kropp("zeus_utredning_kort_403"), r"update zeus_arende")

    def test_avstamningen_ar_401s_regel_utan_agarprovning_och_bara_svepet(self):
        auto = kropp("zeus_avstamning_auto_403")
        self.assertIn("zeus_avstamning_agare_401(p_anrop, null, false)", auto)
        self.assertIn("if zeus_request_role() <> '' then", auto)
        self.assertIn("insert into zeus_sjalvandring", auto)
        self.assertIn("'avstamning_auto_403'", auto)
        hinder = kropp("zeus_avstamning_hinder_403")
        self.assertIn("l.kostnad_sek >= zeus_avstamning_troskel_403()", hinder)
        for tecken in ("insufficient", "quota", "credit", "HTTP 402", "m.reason in ('credits', 'quota')",
                       "b.svar = 'nej'"):
            self.assertIn(tecken, hinder)
        troskel = kropp("zeus_avstamning_troskel_403")
        self.assertIn("v is null or v < 0 then 0", troskel)
        for mening in ("en avstämning på 0,18 kr avslutas utan fråga", "en avstämning på 10 kr blir en ägarfråga som förut",
                       "ett väntande avstämningskort under tröskeln stängs av samma svep"):
            self.assertIn(mening, PROV_SQL)

    def test_svepet_ordning_och_felfangst(self):
        svep = kropp("zeus_tekniska_kort_403")
        ordning = [svep.index(m) for m in ("zeus_avstamning_auto_403(r.id)", "zeus_cockpit_kort_403()",
                                           "zeus_utredning_kort_403()")]
        self.assertEqual(ordning, sorted(ordning))
        self.assertEqual(svep.count("exception when others then"), 3)
        self.assertIn("limit 50", svep)


class Rattigheter(unittest.TestCase):
    def test_ingen_api_roll(self):
        for namn in FUNKTIONER:
            self.assertRegex(SQL, r"revoke all on function public\.%s\([^)]*\) from public, anon, authenticated, service_role;"
                             % namn, namn)
        self.assertNotRegex(SQL, r"(?i)\bgrant\b")

    def test_alla_funktioner_security_definer_med_fast_search_path(self):
        for m in re.finditer(r"(?s)create function public\.(\w+)\(.*?\bas \$\$", SQL):
            self.assertIn("security definer", m.group(0), m.group(1))
            self.assertIn("set search_path = public", m.group(0), m.group(1))


class AterstallningOchListor(unittest.TestCase):
    def test_aterstallningen(self):
        for namn in FUNKTIONER:
            self.assertRegex(ROLLBACK, r"drop function if exists public\.%s\(" % namn, namn)
        self.assertIn("delete from zeus_installningar where nyckel = 'projektpuls.avst_agartroskel_sek';", ROLLBACK)
        self.assertLess(ROLLBACK.index("end $puls403$;"), ROLLBACK.index("drop function"))

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b403:3\b')
        self.assertIn('if [ "$(basename "$f")" = "403_tekniska_kort_auto.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/tekniska_kort_403.sh" "$DB"', KEDJA)
        self.assertRegex(CI, r"\| `slut-3` \| Basen, sedan (?:[0-9]{3}, )*403(?:, [0-9]{3})* \|")
        self.assertIn("tekniska_kort_403.sql", PROV_SH)
        self.assertIn("6/6", PROV_SH)

    def test_status_sha256_och_advisors(self):
        # 403 är i drift sedan 2026-12-03 (zeus-drift-godkand run 47189852410, version 20261203195354).
        self.assertNotIn("403", STATUS["ej_i_drift"])
        self.assertIn("403", STATUS["i_drift"])
        text = STATUS["driftordning"]["403"]
        self.assertIn(hashlib.sha256(SQL.encode()).hexdigest(), text)
        self.assertIn(hashlib.sha256(ROLLBACK.encode()).hexdigest(), text)
        self.assertIn("Advisors väntas bli 26/0/165/1 från 26/0/165/1", text)
        self.assertIn("Inga engångsrader", text)

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 403)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/tekniska-kort-auto")


if __name__ == "__main__":
    unittest.main()
