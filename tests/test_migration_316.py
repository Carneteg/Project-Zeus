"""316: ägarens Cockpit-ja för en skyddad merge, med giltigt kvalitetsbevis (Tobias 2026-11-14: "Ja i Cockpit + följdmigration", "Bygg ihop allt i 315"; numret 315 togs av en annan migration)."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/316_mergevakt_cockpit_ja.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/316_mergevakt_cockpit_ja.sql").read_text(encoding="utf-8")
M277 = (ROOT / "supabase/migrations/277_cockpit_mergebevis.sql").read_text(encoding="utf-8")
M253 = (ROOT / "supabase/migrations/253_beslutsrouting.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/mergevakt_cockpit_ja_316.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
SVAR_MD5 = "4a54a209e3af2d74113d332362fa8448"
AGARE = "tobias.carneteg@gmail.com"
# funktion: (277:s md5, 316:s md5, dollarmärke i migrationen, dollarmärke i återställningen)
ERSATTA = {
    "zeus_merge_vakt": ("fda35687a0849e1e4a1745b1a4347e50", "f766d5de6f6984acbdcd848ae7e52f29", "vakt316", "vakt277"),
    "zeus_cockpit_rapportera_272": ("1863c2c6cb1d36b06ff1af4881cbdeb5", "ec16b816d863d0c880bd8ee116a9e63c", "rapport316", "rapport277"),
    "zeus_selftest_cockpit_atgarder_272": ("2d12f3409377b9c2e1dd8962470fcfe3", "943027b2413229c07efc5729a4b8fd8b", "st316", "st277"),
}


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def kropp(fn):
    return fn.split(" as $$", 1)[1].rsplit("$$;", 1)[0]


def md5(fn):
    return hashlib.md5(kropp(fn).encode()).hexdigest()


def inbaddad(sql, marke):
    return sql.split("$%s$" % marke, 2)[1].strip("\n")


HJALP = funktion(MIG, "zeus_cockpit_agarja_316")
SJALVTEST = funktion(MIG, "zeus_selftest_mergevakt_cockpit_ja_316")
# 316:s egna objekt: (signatur, md5, märke på kontrollraden)
EGNA = (("zeus_cockpit_agarja_316(integer,text,jsonb)", "c205dbbaaf73f66565885cd6f6f62967", "agarja"),
        ("zeus_selftest_mergevakt_cockpit_ja_316()", "7fe0565892f30002815faf0c1e3b16db", "sjalvtest"))
JA277 = funktion(M277, "zeus_cockpit_merge_ja_277")
VAKT = inbaddad(MIG, "vakt316")
RAPPORT = inbaddad(MIG, "rapport316")
ST272 = inbaddad(MIG, "st316")


class Migration316(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        # Driftflödet kör båda efter körningen: 272:s självtest (ersatt här) och 316:s.
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_cockpit_atgarder_272", "zeus_selftest_mergevakt_cockpit_ja_316"])

    def test_inget_destruktivt_och_ingen_transaktionskontroll(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_ersatta_och_nya_funktioner(self):
        self.assertEqual(re.findall(r"^create or replace function (\w+)\(", MIG, re.M),
                         ["zeus_cockpit_agarja_316", "zeus_merge_vakt", "zeus_cockpit_rapportera_272",
                          "zeus_selftest_cockpit_atgarder_272", "zeus_selftest_mergevakt_cockpit_ja_316"])
        for namn, (fore, ny, mig, ater) in ERSATTA.items():
            gammal = funktion(M277, namn)
            self.assertEqual(md5(gammal), fore, namn)
            self.assertEqual(md5(inbaddad(MIG, mig)), ny, namn)
            self.assertEqual(inbaddad(ATER, ater), gammal.strip("\n"), namn)
            self.assertIn("'%s'" % fore, MIG)
            self.assertIn("'%s'" % ny, MIG)

    def test_kontrollen_star_overst(self):
        forsta = MIG.index("do $kontroll316$")
        self.assertLess(forsta, MIG.index("create or replace function zeus_cockpit_agarja_316("))
        self.assertLess(forsta, MIG.index("do $fore316$"))
        kontroll = MIG[forsta:MIG.index("end $kontroll316$;")]
        for namn, (fore, ny, _, _) in ERSATTA.items():
            self.assertIn("v in ('%s', '%s')" % (fore, ny), kontroll)
        self.assertIn("har en okänd källtext (md5 %). Ingenting ändrat.", kontroll)
        self.assertIn("is distinct from '%s'" % SVAR_MD5, kontroll)
        self.assertIn("position('''%s''' in" % AGARE, kontroll)
        self.assertNotIn("position('-- 316", MIG)
        # Qodo: 316:s egna objekt ska saknas eller vara exakt 316:s innan något skapas.
        self.assertEqual(md5(HJALP), EGNA[0][1])
        self.assertEqual(md5(SJALVTEST), EGNA[1][1])
        # Vakten och rapporten kräver 274:s regel, som ska vara den kända (avstämd mot drift).
        m274 = (ROOT / "supabase/migrations/274_riskbaserad_kvalitet.sql").read_text(encoding="utf-8")
        self.assertEqual(md5(funktion(m274, "zeus_kvalitet_giltig")), "1bb9fec4194da7ae95447a8aef8e0652")
        self.assertIn("is distinct from '1bb9fec4194da7ae95447a8aef8e0652' then\n    raise exception '316: 274:s zeus_kvalitet_giltig", kontroll)
        for sig, summa, marke in EGNA:
            rad = ("  if to_regprocedure('%s') is not null and v is distinct from '%s' then  -- egen316:%s\n"
                   "    raise exception '316: %s har en okänd källtext (md5 %%). Ingenting ändrat.', v;" % (sig, summa, marke, sig))
            self.assertIn(rad, kontroll)
            self.assertEqual(MIG.count("-- egen316:%s\n" % marke), 1)

    def test_vakten_ar_277_med_tillagget(self):
        vakt277 = funktion(M277, "zeus_merge_vakt")
        start = VAKT.index('    -- 316 (Tobias 2026-11-14')
        slut = VAKT.index("    -- 277: manual merge efter ett äkta headbundet ja")
        tillagg = VAKT[start:slut]
        self.assertEqual(VAKT.replace(tillagg, ""), vakt277.strip("\n"))
        # 316:s väg står före 277:s, så att ägarens ja verkställs; övriga ja går vidare till 277:s väg.
        self.assertGreater(VAKT.index("zeus_cockpit_merge_ja_277("), start)
        self.assertNotIn("zeus_cockpit_merge_ja_277(", tillagg)
        self.assertIn("v_fraga:=zeus_cockpit_agarja_316(r.pr_nummer,r.sha,r.auto_bevis->'merge_identity');", tillagg)
        self.assertIn("update zeus_agarbeslut set status='verkstalld'", tillagg)
        self.assertIn(" where id=v_fraga and status='ja';", tillagg)
        # Codex P1 (#827) och Tobias "Följ Codex": blockerande_fynd uttryckligen false och giltig kvalitet enligt 274
        # (kritisk: isolerad_provning och rollback true) på samma head; ägarens ja ersätter aldrig beviset.
        self.assertIn("\n      and r.auto_bevis#>'{kvalitet,blockerande_fynd}'='false'::jsonb"
                      " and zeus_kvalitet_giltig(r.auto_bevis->'kvalitet',r.auto_bevis->>'head_sha')\n", tillagg)
        self.assertLess(tillagg.index("zeus_kvalitet_giltig("), tillagg.index("v_fraga:=zeus_cockpit_agarja_316("))
        self.assertNotIn("is distinct from 'true'", tillagg)
        self.assertNotIn("jsonb_set", tillagg)
        self.assertNotIn("kvalitetsbevis krävs inte", tillagg)

    def test_rapporten_tre_andringar(self):
        r277 = funktion(M277, "zeus_cockpit_rapportera_272")
        self.assertIn("  elsif not zeus_kvalitet_giltig(p->'kvalitet',sha)\n"
                      "    and not (p->'agare_kravs' is not distinct from 'true'::jsonb\n"
                      "             and p#>'{kvalitet,blockerande_fynd}' is not distinct from 'false'::jsonb) then  -- aldrig null: fail-closed",
                      RAPPORT)
        # Fynd, röd CI och utkast prövas före; grön CI och redo efter, som i 277.
        for fore, efter in (("elsif p->>'ci'='rod' then", "elsif not zeus_kvalitet_giltig"),
                            ("elsif p->>'granskning'='fynd' then", "elsif not zeus_kvalitet_giltig"),
                            ("elsif not zeus_kvalitet_giltig", "elsif p->>'ci'<>'gron' or not (p->>'redo')::boolean then")):
            self.assertLess(RAPPORT.index(fore), RAPPORT.index(efter))
            self.assertIn(fore, r277)
        self.assertIn("and q.bunt like 'cockpit272:'||nr||':%') then", RAPPORT)
        self.assertIn("update zeus_agarbeslut set status='inaktuell'", RAPPORT)
        # Codex P1 (#827): mergeavstämningen är 277:s, med giltig kvalitet; ingen väg utan kvalitetsbevis.
        avstamning = ("    and (q.status='vantar' or (q.status='ja'\n      and p->>'ci'='gron' and p->>'granskning'<>'fynd'\n"
                      "      and zeus_kvalitet_giltig(p->'kvalitet',sha)\n"
                      "      and zeus_cockpit_merge_ja_277(nr,p->>'merge_sha',p->'merge_identity')=q.id)) then")
        self.assertIn(avstamning, RAPPORT)
        self.assertIn(avstamning, r277)
        self.assertNotIn("zeus_cockpit_agarja_316", RAPPORT)
        self.assertNotIn("kvalitetsbevis krävs inte", RAPPORT)
        self.assertIn("mergen godtas först med giltig kvalitet på denna head, också isolerad provning och rollback", RAPPORT)
        # Qodo High / Codex (#827): ett ja med ogiltig kvalitet väntar på Zeus bevis; merge-uppmaning bara med giltig kvalitet.
        self.assertIn("    kval_ok:=coalesce(zeus_kvalitet_giltig(p->'kvalitet',sha),false);\n"
                      "    if giltigt_ja and not kval_ok then\n      grupp:='vantar';ansvarig:='Zeus';\n", RAPPORT)
        self.assertIn("blockerare:='Mergen väntar på giltigt kvalitetsbevis (isolerad provning och rollback) på denna head';", RAPPORT)
        self.assertEqual(RAPPORT.count("utför den skyddade mergen själv"), 1)
        self.assertLess(RAPPORT.index("if giltigt_ja and not kval_ok then"), RAPPORT.index("utför den skyddade mergen själv"))
        self.assertIn("'rekommendation',case when kval_ok then 'Läs underlaget och merga själv om du godkänner ändringen.'", RAPPORT)
        self.assertIn("'vid_ja',case when kval_ok then 'Ditt ja sparas för denna head. Du utför mergen själv i GitHub.", RAPPORT)
        self.assertEqual(RAPPORT.count("merga själv"), 1)
        self.assertEqual(RAPPORT.count("Du utför mergen själv"), 1)
        self.assertIn("    and (q.status='vantar' or (q.status='ja'\n      and p->>'ci'='gron' and p->>'granskning'<>'fynd'\n", RAPPORT)
        self.assertIn("where id=q.id and status in ('vantar','ja');\n      q:=null;", RAPPORT)
        # Ingen ny rättighet och ingen ändring av vilken roll som får rapportera.
        self.assertIn("if zeus_request_role() is distinct from 'service_role' then", RAPPORT)
        self.assertNotRegex(MIG, r"(?m)^grant ")
        self.assertEqual(RAPPORT.count("zeus_agarbeslut_skapa_v2("), 1)
        self.assertIn("'rubrik','Skyddad merge: #'||nr||' '||left(p->>'rubrik',140),", RAPPORT)
        self.assertIn("'forklaring','Exakt kodversion: '||sha||chr(10)", RAPPORT)

    def test_bindningen(self):
        self.assertIn("if not zeus_merge_identitet_277(p_bevis, p_pr, p_merge) then", HJALP)
        for villkor in ("a.pr_nummer = p_pr", "a.typ = 'ovrigt'", "a.fragat_av = 'cockpit_atgard'",
                        "a.bunt = 'cockpit272:' || p_pr || ':' || (p_bevis ->> 'head_sha')",
                        "a.status in ('ja', 'verkstalld')", "a.svar = 'ja'", "a.svar_av = '%s'" % AGARE,
                        "a.skapad_at <= a.besvarad_at", "a.besvarad_at < at",
                        "(a.forfaller_at is null or a.forfaller_at >= at)"):
            self.assertIn(villkor, HJALP)
        self.assertNotIn(AGARE, JA277)
        self.assertNotIn("security definer", HJALP)
        self.assertIn("revoke all on function zeus_cockpit_agarja_316(int, text, jsonb) from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_selftest_mergevakt_cockpit_ja_316() from public, anon, authenticated, service_role;", MIG)

    def test_svar_av_satts_bara_av_agaren(self):
        trig = funktion(M253, "zeus_agarbeslut_svar_spara")
        self.assertEqual(md5(trig), SVAR_MD5)
        self.assertIn("and public.is_admin() then", trig)
        admin = (ROOT / "supabase/migrations/005_admin_rls_policies.sql").read_text(encoding="utf-8")
        self.assertIn("'%s'" % AGARE, admin)

    def test_272_sjalvtestet_provar_ny_head(self):
        self.assertIn("raise exception 'cockpit316_ny_head';", ST272)
        self.assertIn("(select status from zeus_agarbeslut where id=b)<>'inaktuell'", ST272)

    def test_aterstallningen(self):
        self.assertLess(ATER.index("execute case f"), ATER.index("drop function"))
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(rader, ["drop function if exists zeus_selftest_mergevakt_cockpit_ja_316();",
                                 "drop function if exists zeus_cockpit_agarja_316(integer, text, jsonb);"])
        self.assertIn("for pass in 1 .. 2 loop", ATER)
        # Qodo: en okänd hjälpfunktion eller ett okänt självtest stoppar återställningen före första ändring.
        for sig, summa, marke in EGNA:
            rad = ("  if to_regprocedure('%s') is not null and v is distinct from '%s' then  -- egen316:%s\n"
                   "    raise exception 'återställning 316: %s har en okänd källtext (md5 %%). Ingenting ändrat.', v;"
                   % (sig, summa, marke, sig))
            self.assertIn(rad, ATER)
            self.assertEqual(ATER.count("-- egen316:%s\n" % marke), 1)
            self.assertLess(ATER.index(rad), ATER.index("for pass in 1 .. 2 loop"))
            self.assertLess(ATER.index(rad), ATER.index("drop function"))
        self.assertLess(ATER.index("do $ater316$"), ATER.index("drop function"))
        self.assertIn("mutationsprov 4/4", KEDJA)

    def test_mutationsprov_och_kedjan(self):
        self.assertEqual(len(re.findall(r"^select pg_temp\.(?:mutera316|rott)\(", PROV, re.M)), 35)
        self.assertIn("mergevakt_cockpit_ja_316.sql", KEDJA)
        self.assertIn("st316:25/25", KEDJA)
        self.assertIn("supabase/rollback/316_mergevakt_cockpit_ja.sql", KEDJA)
        self.assertIn("cockpit_mergebevis_277.sql", KEDJA.split('db316="', 1)[1])
        for namn, (fore, ny, _, _) in ERSATTA.items():
            self.assertIn(fore, KEDJA.split('db316="', 1)[1])
            self.assertIn(ny, KEDJA.split('db316="', 1)[1])

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("316", status["ej_i_drift"] + status["i_drift"])
        ordning = status["driftordning"]["316"]
        self.assertTrue(ordning.startswith("Kräver 246, 253, 272, 274 och 277, som är i drift."))
        # 316 beror inte på 315 (github_slutavrakning): ingen gemensam funktion, tabell eller källkontroll.
        self.assertNotIn("Kör efter 315", ordning)
        self.assertNotIn("körs 315 först", ordning)
        self.assertIn("316 beror inte på 315", ordning)
        # Ägarens ja ersätter aldrig kvalitetsbeviset (Tobias 2026-11-15: "Följ Codex").
        self.assertIn("Följ Codex", ordning)
        self.assertNotIn("utan krav på kvalitetsbevis", ordning)
        self.assertNotIn("utan kvalitetsbevis", ordning)
        self.assertIn("C-listad.", ordning)
        self.assertIn("Ja i Cockpit + följdmigration", ordning)
        self.assertIn("Advisors väntas bli 20/0/160/1 från 20/0/160/1", ordning)
        if "316" in status["ej_i_drift"]:
            self.assertTrue(ordning.endswith("Ej i drift; drift-ja saknas i DRIFT_JA.json."))
        krav = set(z.forutsattningar("316", MIG, status))
        self.assertEqual(krav, {"246", "253", "272", "274", "277"})
        self.assertTrue(krav <= set(status["i_drift"]))
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        # Tobias drift-ja (2026-11-15, "driftsätt 827 och 828"): finns 316 i DRIFT_JA ska det vara bundet till exakt denna SQL.
        if "316" in drift_ja["migrationer"]:
            self.assertEqual(drift_ja["migrationer"]["316"]["sql_sha256"],
                             hashlib.sha256((ROOT / "supabase/migrations/316_mergevakt_cockpit_ja.sql").read_bytes()).hexdigest())


if __name__ == "__main__":
    unittest.main()
