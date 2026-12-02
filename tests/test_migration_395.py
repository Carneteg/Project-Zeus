"""395: gränsen för ägarkortet, del 2 (Tobias 2026-12-01, "Bygg hela lösningen nu"). En kritisk PR utan ägarkort blir
redo för Claudes merge efter fristående GODKÄNN på exakt head och grön CI, och mergevakten loggar mergen som
självändring i stället för incident. Rapporten, vakten och 316:s och 320:s självtester är driftens text utom rader
märkta 395."""
import difflib
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
from scripts import zeus_drift_godkand as z  # noqa: E402
import cockpit_atgarder as ca  # noqa: E402

NAMN = "395_agarkort_godkann.sql"
MIG = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
M316 = (ROOT / "supabase/migrations/316_mergevakt_cockpit_ja.sql").read_text(encoding="utf-8")
M320 = (ROOT / "supabase/migrations/320_cockpit_fraga_uppfoljning.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/agarkort_395.sql").read_text(encoding="utf-8")
PROVSH = (ROOT / "tests/db/agarkort_395.sh").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
RAPPORT, VAKT = "zeus_cockpit_rapportera_272", "zeus_merge_vakt"
ST316, ST320, ST395 = "zeus_selftest_mergevakt_cockpit_ja_316", "zeus_selftest_cockpit_fraga_320", "zeus_selftest_agarkort_grans_395"
DRIFT = {RAPPORT: "d54dac9330b83520a51bae459411aa4e", VAKT: "f766d5de6f6984acbdcd848ae7e52f29",
         ST316: "e4371a03e8b22d8d3e8d3d49431efe32", ST320: "48b094344be5f938aa28cc5fe21c72ad"}
KALLA = {RAPPORT: M320, VAKT: M316, ST316: M320, ST320: M320}


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def md5(fn):
    return hashlib.md5(fn[fn.index(" as $$") + 6:fn.rindex("$$")].encode("utf-8")).hexdigest()


def andrat(gammal, ny):
    """Tillagda och borttagna rader."""
    d = list(difflib.ndiff(gammal.split("\n"), ny.split("\n")))
    return [r[2:] for r in d if r.startswith("+ ")], [r[2:] for r in d if r.startswith("- ")]


class Migration395(unittest.TestCase):
    def test_drifts_kallor_ar_filernas(self):
        for namn, kalla in KALLA.items():
            self.assertEqual(md5(funktion(kalla, namn)), DRIFT[namn], namn)

    def test_skapade_funktioner_och_sjalvtester(self):
        self.assertEqual(re.findall(r"^create or replace function (\w+)\(", MIG, re.M), [RAPPORT, VAKT, ST316, ST320, ST395])
        self.assertEqual(re.findall(r"^create or replace function (\w+)\(", ATER, re.M), [RAPPORT, VAKT, ST316, ST320])
        self.assertEqual(z.sjalvtester(MIG), [ST316, ST320, ST395])

    def test_inga_destruktiva_satser_ingen_transaktionskontroll_ingen_execute(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        for sql in (MIG, ATER):
            self.assertIsNone(re.search(r"^\s*execute\b", sql, re.M | re.I))
            self.assertNotIn(" execute v_", sql)
        self.assertEqual([r for _, r in z.destruktiva_rader(ATER)], ["drop function if exists zeus_selftest_agarkort_grans_395();"])

    def test_kallkontrollen_fore_all_ddl(self):
        fore = MIG[:MIG.index("create or replace function")]
        self.assertIn("do $kalla395$", fore)
        for namn, sig in ((RAPPORT, "zeus_cockpit_rapportera_272(jsonb)"), (VAKT, "zeus_merge_vakt()"),
                          (ST316, ST316 + "()"), (ST320, ST320 + "()")):
            self.assertIn("('%s', '%s', '%s')" % (sig, DRIFT[namn], md5(funktion(MIG, namn))), fore)
        self.assertIn("v is distinct from '%s' then  -- egen395:sjalvtest" % md5(funktion(MIG, ST395)), fore)
        for sig, m in (("zeus_kvalitet_giltig(jsonb,text)", "1bb9fec4194da7ae95447a8aef8e0652"),
                       ("zeus_merge_identitet_277(jsonb,integer,text)", "8b4a376f4205a5d6cfae7c514582a2cc"),
                       ("zeus_cockpit_agarja_316(integer,text,jsonb)", "c205dbbaaf73f66565885cd6f6f62967"),
                       ("zeus_arende_oppna(jsonb)", "76969530552bfdca8846fd3af2d2e343")):
            self.assertIn("('%s', '%s')" % (sig, m), fore)
        self.assertIn("Ingenting ändrat.", fore)
        efter = MIG.split("do $efter395$", 1)[1]
        for namn in (RAPPORT, VAKT, ST316, ST320, ST395):
            self.assertIn("<> '%s'" % md5(funktion(MIG, namn)), efter)

    def test_rapporten_ar_drifts_utom_395(self):
        till, borta = andrat(funktion(M320, RAPPORT), funktion(MIG, RAPPORT))
        # Bara kvalitetsgrenens slut ändras (raden får en fortsättning), allt annat är tillägg.
        self.assertEqual(borta, ["             and p#>'{kvalitet,blockerande_fynd}' is not distinct from 'false'::jsonb) then  -- aldrig null: fail-closed"])
        r = funktion(MIG, RAPPORT)
        self.assertIn("    and not v_godkann then  -- 395", r)
        for villkor in ("p->'agare_kravs'='false'::jsonb", "p#>>'{kvalitet,riskklass}'='kritisk'",
                        "p#>'{kvalitet,blockerande_fynd}'='false'::jsonb", "p#>>'{kvalitet,head_sha}'=sha", "p->>'ci'='gron'",
                        "p#>>'{godkann,head_sha}'=sha", "#issuecomment-[0-9]+$"):
            self.assertIn(villkor, r)
        # Den nya grenen ligger efter CI-, redo- och typkontrollen och före grenen utan ägarkrav.
        gren = "elsif v_godkann and not v_hinder then  -- 395"
        self.assertLess(r.index("elsif jsonb_typeof(p->'agare_kravs') is distinct from 'boolean' then"), r.index(gren))
        self.assertLess(r.index(gren), r.index("elsif not (p->>'agare_kravs')::boolean and p#>>'{kvalitet,riskklass}'<>'kritisk' then"))
        # A2: v_godkann räknas efter frågeläsningen; ägarens nej och en väntande fråga för headen hindrar redo, och nej-
        # grenen (och den befintliga frågan) nås som förut.
        self.assertLess(r.index("giltigt_ja:=coalesce("), r.index("v_godkann:=coalesce("))
        self.assertIn("and (x.status in ('nej','vantar') or x.svar='nej'));  -- 395", r)
        self.assertLess(r.index(gren), r.index("elsif q.id is not null and (q.status='nej' or q.svar='nej') then"))
        self.assertIn("and coalesce(p->>'granskning','') in ('klar','saknas')", r)
        self.assertIn("blockerare:='Redo för Claudes merge';", r)

    def test_vakten_ar_316s_utom_395(self):
        till, borta = andrat(funktion(M316, VAKT), funktion(MIG, VAKT))
        self.assertEqual(borta, [])
        v = funktion(MIG, VAKT)
        self.assertLess(v.index("-- 395 (Tobias 2026-12-01"), v.index("-- 253: ett incidentärende"))
        self.assertLess(v.index("-- Verkställaren har mergat men inte hunnit"), v.index("-- 395 (Tobias 2026-12-01"))
        for villkor in ("coalesce(r.auto_bevis->'egen_kod','[]'::jsonb)='[]'::jsonb", "zeus_merge_identitet_277(",
                        "v_cockpit.underlag->'agare_kravs'='false'::jsonb",
                        "v_cockpit.underlag#>>'{godkann,head_sha}'=r.auto_bevis->>'head_sha'", "insert into zeus_sjalvandring",
                        "v_cockpit.underlag->>'pr_lage'='mergad'", "and x.svar is distinct from 'ja') then",
                        "coalesce(v_cockpit.underlag->>'granskning','') in ('klar','saknas')",
                        "and r.rapporterad_at > now() - interval '30 minutes' then"):
            self.assertIn(villkor, v)

    def test_sjalvtesterna_316_och_320_andras_bara_i_kallkontrollen(self):
        for namn, antal in ((ST316, 2), (ST320, 3)):
            till, borta = andrat(funktion(M320, namn), funktion(MIG, namn))
            self.assertEqual(len(borta), antal, borta)
            self.assertTrue(all("md5" in r or "not in (" in r for r in borta), borta)
            self.assertTrue(all(re.search(r"md5\(prosrc\)|[0-9a-f]{32}", r) for r in till), till)
        self.assertIn(md5(funktion(MIG, RAPPORT)), funktion(MIG, ST316))
        self.assertIn(md5(funktion(MIG, VAKT)), funktion(MIG, ST316))
        for namn in (RAPPORT, VAKT, ST316):
            self.assertIn(md5(funktion(MIG, namn)), funktion(MIG, ST320))

    def test_sjalvtestet(self):
        st = funktion(MIG, ST395)
        self.assertIn("security definer", st.split("$$", 1)[0])
        self.assertEqual(len(re.findall(r"^    '\d+\. ", st, re.M)), 7)
        self.assertIn("raise exception 'zeus_selftest_rollback';", st)
        for fall in ("'annan_head'", "'ingen_godkann'", "'ci_rod'", "'agare_ja'", "'granskning_okand'", "'nej_samma_head'",
                     "'vantar_samma_head'", "'v_annan_head'", "'v_agarkort'", "'v_ingen_lasning'", "'v_fore_merge'",
                     "'v_vantar_pa_lasning'", "'v_ci_rod'", "'v_egen_kod'", "'v_fynd'", "'v_granskning_okand'",
                     "'v_bevis_saknas'", "'v_nej'", "'v_vantar'"):
            self.assertIn(fall, st)
        for namn in (RAPPORT, VAKT, ST316, ST320):
            self.assertIn("<> '%s'" % md5(funktion(MIG, namn)), st)
        self.assertIn("revoke all on function zeus_selftest_agarkort_grans_395() from public, anon, authenticated, service_role;", MIG)

    def test_rattigheter(self):
        for sql in (MIG, ATER):
            self.assertEqual(re.findall(r"^grant .*$", sql, re.M), ["grant execute on function zeus_cockpit_rapportera_272(jsonb) to service_role;"])
            for sig in ("zeus_cockpit_rapportera_272(jsonb)", "zeus_merge_vakt()", ST316 + "()", ST320 + "()"):
                self.assertIn("revoke all on function %s from public, anon, authenticated, service_role;" % sig, sql)

    def test_aterstallningen_ar_driftens_kallor_ordagrant(self):
        for namn, kalla in KALLA.items():
            self.assertEqual(funktion(ATER, namn), funktion(kalla, namn), namn)
        fore = ATER[:ATER.index("create or replace function")]
        self.assertIn("okänd källtext", fore)
        self.assertIn("v is distinct from '%s' then  -- egen395:sjalvtest" % md5(funktion(MIG, ST395)), fore)
        efter = ATER.split("do $efter_ater395$", 1)[1]
        for namn in KALLA:
            self.assertIn("<> '%s'" % DRIFT[namn], efter)

    def test_slutprovet_och_kedjan(self):
        self.assertIn('if [ "$(basename "$f")" = "395_agarkort_godkann.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 395; then :; elif ! sh "$DIR/agarkort_395.sh" "$DB"; then', KEDJA)
        self.assertIn(" 395:3", KEDJA)
        self.assertEqual(PROV.count("\\i :mig"), 2)
        self.assertEqual(PROV.count("\\i :ater"), 1)
        self.assertIn("pg_temp.sjalvtest395('zeus_selftest_agarkort_grans_395', 7)", PROV)
        self.assertTrue(PROV.rstrip().endswith("rollback;"))
        self.assertIn("okänd källtext", PROVSH)

    def test_python_och_sql_samma_villkor(self):
        item = {"agare_kravs": False, "kvalitet": {"riskklass": "kritisk", "blockerande_fynd": False}, "ci": "gron",
                "granskning": "saknas", "head_sha": "a" * 40, "godkann": {"head_sha": "a" * 40}}
        self.assertTrue(ca.godkann_utan_kort_ok(item))
        for andring in ({"agare_kravs": True}, {"agare_kravs": None}, {"ci": "kor"}, {"granskning": "fynd"},
                        {"granskning": "okand"},
                        {"godkann": {"head_sha": "b" * 40}}, {"godkann": None},
                        {"kvalitet": {"riskklass": "hog", "blockerande_fynd": False}},
                        {"kvalitet": {"riskklass": "kritisk", "blockerande_fynd": None}}):
            self.assertFalse(ca.godkann_utan_kort_ok({**item, **andring}), andring)

    def test_status_och_reservation(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("395", status["i_drift"])
        self.assertNotIn("395", status["ej_i_drift"])
        ordning = status["driftordning"]["395"]
        self.assertTrue(ordning.startswith("Kräver 274, 277, 316, 317 och 320, som är i drift."))
        self.assertIn("Driftsatt 2026-12-02", ordning)
        self.assertIn("C-listad", ordning)
        self.assertIn("RISK (delat konto)", ordning)
        self.assertEqual(set(z.forutsattningar("395", MIG, status)), {"274", "277", "316", "317", "320"})
        sha = lambda p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest()
        self.assertIn(sha("supabase/migrations/" + NAMN), ordning)
        self.assertIn(sha("supabase/rollback/" + NAMN), ordning)
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        if "395" in drift_ja["migrationer"]:
            self.assertEqual(drift_ja["migrationer"]["395"]["sql_sha256"], sha("supabase/migrations/" + NAMN))
        else:
            self.assertIn("395", status["ej_i_drift"])
        res = json.loads((ROOT / "docs/zeus/reservationer/migrationer/395.json").read_text(encoding="utf-8"))
        self.assertEqual((res["nummer"], res["agare"], res["gren"]), (395, "claude", "claude/agarkort-grans"))


if __name__ == "__main__":
    unittest.main()
