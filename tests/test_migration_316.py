"""315: mergevakten godtar ägarens Cockpit-ja plus grön CI utan kvalitetsbevis (Tobias 2026-11-14: "Ja i Cockpit + följdmigration")."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/315_mergevakt_cockpit_ja.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/315_mergevakt_cockpit_ja.sql").read_text(encoding="utf-8")
M277 = (ROOT / "supabase/migrations/277_cockpit_mergebevis.sql").read_text(encoding="utf-8")
M253 = (ROOT / "supabase/migrations/253_beslutsrouting.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/mergevakt_cockpit_ja_315.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
FORE_MD5 = "fda35687a0849e1e4a1745b1a4347e50"
NY_MD5 = "c6026a6fbf166da06564b6007efa8a5e"
SVAR_MD5 = "4a54a209e3af2d74113d332362fa8448"
AGARE = "tobias.carneteg@gmail.com"


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def kropp(fn):
    return fn.split(" as $$", 1)[1].rsplit("$$;", 1)[0]


VAKT277 = funktion(M277, "zeus_merge_vakt")
VAKT315 = MIG.split("$ny315$", 2)[1].strip("\n")
HJALP = funktion(MIG, "zeus_cockpit_agarja_315")
JA277 = funktion(M277, "zeus_cockpit_merge_ja_277")
TILLAGG = """    -- 315 (Tobias 2026-11-14: "Ja i Cockpit + följdmigration"): ägarens Cockpit-ja för exakt den mergade headen och
    -- grön CI på samma head räcker; kvalitetsbeviset krävs inte. Ja:et ska vara ägarens eget svar (svar_av).
    if not v_via and r.pr_nummer is not null and r.auto_bevis->>'ci'='gron'
      and r.auto_bevis->>'pr'=r.pr_nummer::text and r.auto_bevis->>'sha'=r.sha
      and r.auto_bevis->>'head_sha'=r.auto_bevis#>>'{merge_identity,head_sha}' then
      v_fraga:=zeus_cockpit_agarja_315(r.pr_nummer,r.sha,r.auto_bevis->'merge_identity');
      v_via:=v_fraga is not null;
    end if;
"""


class Migration315(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_mergevakt_cockpit_ja_315"])

    def test_inget_destruktivt_och_ingen_transaktionskontroll(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_skapade_funktioner(self):
        self.assertEqual(re.findall(r"^create or replace function (\w+)\(", MIG, re.M),
                         ["zeus_cockpit_agarja_315", "zeus_merge_vakt", "zeus_selftest_mergevakt_cockpit_ja_315"])
        self.assertTrue(VAKT315.startswith("create or replace function zeus_merge_vakt()\n"))

    def test_kontrollen_star_overst(self):
        """md5-kontrollen av den installerade källan kommer före allt som skapas."""
        forsta = MIG.index("do $kontroll315$")
        self.assertLess(forsta, MIG.index("create or replace function zeus_cockpit_agarja_315("))
        self.assertLess(forsta, MIG.index("$ny315$"))
        kontroll = MIG[forsta:MIG.index("end $kontroll315$;")]
        self.assertIn("if v is distinct from '%s' and v is distinct from '%s' then" % (FORE_MD5, NY_MD5), kontroll)
        self.assertIn("har en okänd källtext (md5 %). Ingenting ändrat.", kontroll)
        self.assertIn("is distinct from '%s'" % SVAR_MD5, kontroll)
        self.assertIn("position('''%s''' in" % AGARE, kontroll)
        # Ingen kommentarsträng godtas som bevis på version.
        self.assertNotIn("position('-- 315", MIG)
        self.assertNotIn("position('-- 277", MIG)

    def test_vakten_ar_277_med_tillagget(self):
        self.assertEqual(hashlib.md5(kropp(VAKT277).encode()).hexdigest(), FORE_MD5)
        self.assertEqual(hashlib.md5(kropp(VAKT315).encode()).hexdigest(), NY_MD5)
        self.assertEqual(VAKT315.count(TILLAGG), 1)
        self.assertEqual(VAKT315.replace(TILLAGG, ""), VAKT277)
        # Tillägget kommer direkt efter 277:s väg, före leveranskvittot (253).
        self.assertLess(VAKT315.index("zeus_cockpit_merge_ja_277("), VAKT315.index("zeus_cockpit_agarja_315("))
        self.assertLess(VAKT315.index("zeus_cockpit_agarja_315("), VAKT315.index("v_motsagd := false;  -- 253"))
        self.assertNotIn("zeus_kvalitet_giltig", TILLAGG)

    def test_bindningen(self):
        """Ja:et binds till head, PR, ägaren och tiden före mergen: 277:s villkor plus svar_av."""
        self.assertIn("if not zeus_merge_identitet_277(p_bevis, p_pr, p_merge) then", HJALP)
        for villkor in ("a.pr_nummer = p_pr", "a.typ = 'ovrigt'", "a.fragat_av = 'cockpit_atgard'",
                        "a.bunt = 'cockpit272:' || p_pr || ':' || (p_bevis ->> 'head_sha')",
                        "a.status in ('ja', 'verkstalld')", "a.svar = 'ja'", "a.svar_av = '%s'" % AGARE,
                        "a.skapad_at <= a.besvarad_at", "a.besvarad_at < at",
                        "(a.forfaller_at is null or a.forfaller_at >= at)"):
            self.assertIn(villkor, HJALP)
        # 277:s helper har samma villkor utom ägaren (bara ett icke-tomt svar_av).
        for villkor in ("a.pr_nummer=p_pr", "a.bunt='cockpit272:'||p_pr||':'||(p_bevis->>'head_sha')",
                        "a.besvarad_at<at", "a.svar='ja'"):
            self.assertIn(villkor, JA277)
        self.assertNotIn(AGARE, JA277)
        self.assertIn("returns uuid language plpgsql stable set search_path = public as $$", HJALP)
        self.assertNotIn("security definer", HJALP)
        self.assertIn("revoke all on function zeus_cockpit_agarja_315(int, text, jsonb) from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_selftest_mergevakt_cockpit_ja_315() from public, anon, authenticated, service_role;", MIG)
        self.assertNotRegex(MIG, r"(?m)^grant ")

    def test_svar_av_satts_bara_av_agaren(self):
        """253:s trigger: svar_av sätts bara när is_admin() svarar och ändras aldrig; adressen är is_admin():s."""
        trig = funktion(M253, "zeus_agarbeslut_svar_spara")
        self.assertEqual(hashlib.md5(kropp(trig).encode()).hexdigest(), SVAR_MD5)
        self.assertIn("new.svar := null; new.svar_av := null;", trig)
        self.assertIn("raise exception 'zeus_spärr: ägarens svar ändras aldrig';", trig)
        self.assertIn("and public.is_admin() then", trig)
        admin = (ROOT / "supabase/migrations/005_admin_rls_policies.sql").read_text(encoding="utf-8")
        self.assertIn("'%s'" % AGARE, admin)

    def test_aterstallningen(self):
        gammal = ATER.split("$gammal315$", 2)[1]
        self.assertEqual(gammal.strip("\n"), VAKT277.strip("\n"))
        self.assertIn("if v = '%s' then" % FORE_MD5, ATER)
        self.assertIn("if v is distinct from '%s' then" % NY_MD5, ATER)
        self.assertIn("<> '%s' then" % FORE_MD5, ATER)
        self.assertLess(ATER.index("execute v_gammal;"), ATER.index("drop function"))
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(rader, ["drop function if exists zeus_selftest_mergevakt_cockpit_ja_315();",
                                 "drop function if exists zeus_cockpit_agarja_315(integer, text, jsonb);"])

    def test_mutationsprov_och_kedjan(self):
        self.assertEqual(len(re.findall(r"^select pg_temp\.(?:mutera315|rott)\(", PROV, re.M)), 18)
        self.assertIn("mergevakt_cockpit_ja_315.sql", KEDJA)
        self.assertIn("st315:16/16", KEDJA)
        self.assertIn("supabase/rollback/315_mergevakt_cockpit_ja.sql", KEDJA)
        self.assertIn("efter_ater:%s:{postgres=X/postgres}:0" % FORE_MD5, KEDJA)
        self.assertIn("efter_om:%s:{postgres=X/postgres}:2" % NY_MD5, KEDJA)
        self.assertIn("cockpit_mergebevis_277.sql", KEDJA.split("db315=", 1)[1])

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("315", status["ej_i_drift"] + status["i_drift"])
        ordning = status["driftordning"]["315"]
        self.assertTrue(ordning.startswith("Kräver 246, 253, 272, 274 och 277, som är i drift."))
        self.assertIn("Kör efter 314 i nummerordning.", ordning)
        self.assertIn("C-listad.", ordning)
        self.assertIn("Ja i Cockpit + följdmigration", ordning)
        self.assertIn("Advisors väntas bli 20/0/160/1 från 20/0/160/1", ordning)
        if "315" in status["ej_i_drift"]:
            self.assertTrue(ordning.endswith("Ej i drift; drift-ja saknas i DRIFT_JA.json."))
        krav = set(z.forutsattningar("315", MIG, status))
        self.assertEqual(krav, {"246", "253", "272", "274", "277", "314"})
        # 314 (PR #814) ska vara i drift före 315; övriga är det redan.
        self.assertTrue(krav - {"314"} <= set(status["i_drift"]))
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        self.assertNotIn("315", drift_ja["migrationer"])


if __name__ == "__main__":
    unittest.main()
