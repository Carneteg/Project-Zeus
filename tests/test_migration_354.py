"""354: Tobias tidigare ja räcker (Mingle stod still på baslinjen trots ägarens ja, 2026-11-24).
Statiska prov av migrationen, återställningen, listorna och reservationen; databasprovet är
tests/db/baslinje_omprov_354.sh.

Mingle fick ägarens ja till en ny baslinje åtta gånger men aldrig en sparad rapport: 332:s grind nekade hela svaret för
ett ägarsteg med kraver ["agarsvar"], 337 lade ärendet hos Codex, och när 345 ändrade grinden blev ärendet
redo_for_omprov utan att någon kod läste det. 354 rättar ägarsteget och sparar det godkända, beställer ett nytt försök
en gång på det tidigare jat och lägger varje misslyckat försök som ärende hos Claude. Proceed (237) är orörd."""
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
import isolerat_prov as ip  # noqa: E402

MIG_NAMN = "354_baslinje_tidigare_ja.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M270 = (ROOT / "supabase/migrations/270_baslinjehinder_i_beslutskon.sql").read_text(encoding="utf-8")
M337 = (ROOT / "supabase/migrations/337_baslinjehinder_arende.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/baslinje_omprov_354.sh").read_text(encoding="utf-8")

# md5(prosrc) i drift 2026-11-24 (läst med SELECT) och i en PG16-kedja i driftens ordning, före och efter 354.
FORE = {"zeus_projektanalys_ur_uppdrag()": "da9cd8e61a0404d028f9f06113eb591d",
        "zeus_baslinjehinder_arende_337(uuid)": "116390ea4e2dab19a0fc4cbafb8c9105",
        "zeus_baslinjehinder_svep_270()": "88154f0a44b31fbcc5b9cd9a688ce537",
        "zeus_projektens_lage()": "25a5bab0da74ed5170f685f847613fc6",
        "zeus_selftest_baslinjehinder_337()": "1de5daae4ee15a998cc5db687a7e24e7"}
EFTER = {"zeus_projektanalys_ur_uppdrag()": "929f0f241eb1a8bb71ec89f63a714041",
         "zeus_baslinjehinder_arende_337(uuid)": "e58acf6e02eb1ee0756b806c172ceedf",
         "zeus_baslinjehinder_svep_270()": "6d2ccbe521a03519eb9cfe5c20660c02",
         "zeus_projektens_lage()": "6b312a0e61439674674205b63b9d9475",
         "zeus_selftest_baslinjehinder_337()": "9af7989f6cae6307e4a852b28b0b2ee4"}
NYA = ["zeus_gap_agarsteg_354", "zeus_gap_agarsteg_rattningar_354", "zeus_baslinje_rattat_arende_354",
       "zeus_baslinje_omprov_354", "zeus_baslinje_omprov_svep_354", "zeus_selftest_baslinje_omprov_354"]


def funktion(sql, namn):
    m = re.search(r"(?ms)^create or replace function (?:public\.)?%s\(.*?^(?:end )?\$[a-z0-9]*\$;\n" % re.escape(namn), sql)
    return m.group(0) if m else ""


class Migration354(unittest.TestCase):
    def test_kallkontroll_fore_andring(self):
        kalla = MIG[MIG.index("do $kalla354$"):MIG.index("end $kalla354$;")]
        forsta = min(MIG.index(x) for x in ("alter table", "create table", "create or replace function", "do $grind354$"))
        self.assertLess(MIG.index("end $kalla354$;"), forsta)
        for sig in FORE:
            self.assertIn("('public.%s', array['%s','%s']" % (sig, FORE[sig], EFTER[sig]), kalla)
            self.assertIn("'%s'" % FORE[sig], ATER)
            self.assertIn("'%s'" % EFTER[sig], ATER)
        self.assertNotRegex(MIG + ATER, r"@[A-Z0-9_]+@")
        for namn in NYA:
            self.assertIn("('public.%s(" % namn, kalla)
        # De ändrade blocken kontrollerar sitt mål-md5 innan de skriver.
        for block, sig in (("grind354", "zeus_projektanalys_ur_uppdrag()"), ("lage354", "zeus_projektens_lage()"),
                           ("self337", "zeus_selftest_baslinjehinder_337()")):
            b = MIG[MIG.index("do $%s$" % block):MIG.index("end $%s$;" % block)]
            self.assertIn("if md5(next_body) is distinct from '%s' then" % EFTER[sig], b)
        self.assertLess(ATER.index("end $kalla354r$;"), ATER.index("do $grind354r$"))

    def test_proceed_och_tak_orörda(self):
        """Baslinjen kringgår aldrig Proceed: 237:s godkännande, frågan och svaret ändras inte; inga tak eller RLS."""
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), sorted(["zeus_baslinjehinder_arende_337", "zeus_baslinjehinder_svep_270"] + NYA))
        lag = MIG.lower()
        for ord_ in ("zeus_projekt_baslinje_godkand(uuid)'", "zeus_baslinje_fraga(uuid)'", "zeus_baslinje_svar", "budget",
                     "manadstak", "takt_larm", "samma_fel_max", "disable row level security", "alter policy",
                     "grant execute", "grant insert", "grant update", "grant delete", "security definer\n"):
            self.assertNotIn(ord_, lag, ord_)
        # Bara 270:s svep (som förut) är security definer.
        self.assertEqual(lag.count("security definer"), 1)
        self.assertEqual(re.findall(r"(?im)^grant .*$", MIG), ["grant select on public.zeus_baslinje_omprov_354 to authenticated;"])
        self.assertIn("create policy zeus_baslinje_omprov_agare_354 on public.zeus_baslinje_omprov_354 for select to authenticated\n  using (public.is_admin());", MIG)
        for namn in NYA:
            f = funktion(MIG, namn)
            self.assertTrue(f, namn)
            self.assertNotIn("security definer", f.lower(), namn)
            self.assertIn("revoke all on function public.%s(" % namn, MIG)
        # Självtestets inställningar rullas tillbaka (samma mönster som 332:s självtest).
        st = funktion(MIG, "zeus_selftest_baslinje_omprov_354")
        self.assertIn("raise exception using errcode = 'Z0354', message = 'rollback_selftest354';", st)

    def test_rattningen_bara_agarsteg_och_fast_text(self):
        g = funktion(MIG, "zeus_gap_agarsteg_354")
        r = funktion(MIG, "zeus_gap_agarsteg_rattningar_354")
        villkor = ("s->>'typ' = 'agare' and s->>'klass' = 'B' and s->>'arbetsform' = 'agarbeslut'",
                   "jsonb_array_length(s->'vantar_pa') > 0", "jsonb_typeof(k) <> 'number'")
        for v in villkor:
            self.assertIn(v, g)
            self.assertIn(v, r)
        self.assertIn("immutable", g)
        # Rättningen loggar aldrig modellens värden: bara stegets nummer och ett antal.
        self.assertIn("format('steg %s: ägarstegets kraver hade %s värden som inte är steg; ägarberoendet står i vantar_pa'", r)
        self.assertNotRegex(r, r"s->>'(steg|utfall)'|k #>> '\{\}'")
        grind = MIG[MIG.index("do $grind354$"):MIG.index("end $grind354$;")]
        self.assertIn("v_rattat := zeus_gap_agarsteg_rattningar_354(j->'gap');", grind)
        self.assertIn("perform zeus_baslinje_rattat_arende_354(p, new.id, v_rattat);", grind)
        # Rättningen står också i projektanalys_nekad (spårbarhet).
        self.assertEqual(grind.count("jsonb_build_object('rattat_354', to_jsonb(v_rattat))"), 2)
        self.assertEqual(grind.count("replace("), 5)  # fyra ersättningar och execute replace

    def test_arendet_hos_claude_med_alla_fel(self):
        a = funktion(MIG, "zeus_baslinjehinder_arende_337")
        self.assertNotIn("'codex'", a)
        self.assertEqual(a.count("'ansvarig','claude'"), 1)
        self.assertIn("zeus_projektanalys_nekad_orsak_319(p,v_omgang,v_code,x.v)", a)
        self.assertIn("jsonb_array_elements_text(case when jsonb_typeof(e.data->'orsaker')='array'", a)
        self.assertIn("from zeus_projektanalys_delrapport d where d.project_id=p and d.mall_version=v_mall", a)
        self.assertNotRegex(a, r"t\.result|e\.data->>'fel'")
        self.assertIn("resultat='Tidigare ja gäller; tekniskt ärende hos Claude (354). Ingen ny fråga.'", a)
        self.assertIn("check (ansvarig in ('codex', 'claude'))", MIG)
        # Återställningen har 337:s funktion ordagrant och 270:s svep ordagrant.
        orig = M337[M337.index("create or replace function public.zeus_baslinjehinder_arende_337"):]
        orig = orig[:orig.index("revoke all on function public.zeus_baslinjehinder_arende_337")]
        self.assertIn(orig, ATER)
        svep = M270[M270.index("create or replace function zeus_baslinjehinder_svep_270()"):M270.index("revoke all on function zeus_baslinjehinder_svep_270()")]
        self.assertIn(svep, ATER)
        # 354 behåller 270:s frågesvep ordagrant och lägger omprovet efter.
        self.assertIn(svep[svep.index("declare r record;"):svep.index("  end loop;\n")], MIG)

    def test_omprovet_en_gang_och_aldrig_tyst(self):
        o = funktion(MIG, "zeus_baslinje_omprov_354")
        self.assertIn("if h.project_id is null or h.status <> 'redo_for_omprov' then return null; end if;", o)
        self.assertIn("and status = 'verkstalld' and svar = 'ja' and bunt like 'baslinjehinder270:' || p || ':%';", o)
        # En gång per ja: loggen är unik på projekt och ja, och svepet frågar bara efter jat.
        self.assertIn("or exists (select 1 from zeus_baslinje_omprov_354 r where r.project_id = p and r.agarsvar_id = b.id) then", o)
        self.assertNotIn("r.fore_task_id", o)
        self.assertIn("primary key (project_id, agarsvar_id)\n", MIG)
        self.assertIn("update zeus_projekt_underlag_ko set behovs = true, orsak = 'agaren', begaran = begaran + 1", o)
        self.assertIn("interval '12 hours'", o)
        self.assertNotIn("zeus_agarbeslut_skapa", MIG)
        self.assertNotIn("zeus_projektanalys_begar(p", o)
        s = funktion(MIG, "zeus_baslinjehinder_svep_270")
        self.assertLess(s.index("perform zeus_baslinjehinder_fraga_270(r.project_id);"), s.index("perform zeus_baslinje_omprov_svep_354();"))
        self.assertIn("'baslinje_omprov_354_fel'", s)
        self.assertIn("'baslinje_omprov_354_fel'", funktion(MIG, "zeus_baslinje_omprov_svep_354"))
        for f in (o, funktion(MIG, "zeus_baslinje_omprov_svep_354"), s):
            self.assertEqual(f.count("'ansvarig','codex'") + f.count("'ansvarig', 'codex'"), 0)

    def test_aterstallningen(self):
        self.assertIn("-- isolerat-prov: kvar tabell public.zeus_baslinje_omprov_354", ATER)
        self.assertNotIn("drop table", ATER.lower())
        self.assertNotIn("delete from", ATER.lower())
        self.assertEqual(re.findall(r"(?m)^drop function.*$", ATER), [
            "drop function if exists public.zeus_selftest_baslinje_omprov_354();",
            "drop function if exists public.zeus_baslinje_omprov_svep_354();",
            "drop function if exists public.zeus_baslinje_omprov_354(uuid);",
            "drop function if exists public.zeus_baslinje_rattat_arende_354(uuid, uuid, text[]);",
            "drop function if exists public.zeus_gap_agarsteg_rattningar_354(jsonb);",
            "drop function if exists public.zeus_gap_agarsteg_354(jsonb);"])
        self.assertLess(ATER.index("do $grind354r$"), ATER.index("drop function if exists public.zeus_gap_agarsteg_354(jsonb);"))
        self.assertIn("check (ansvarig = 'codex');", ATER)

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        i = u.index(MIG_NAMN)
        self.assertTrue(all(x[:3] < "354" for x in u[:i]), u)
        self.assertTrue(all(x[:3] > "354" for x in u[i + 1:]), u)
        self.assertIn('if [ "$(basename "$f")" = "354_baslinje_tidigare_ja.sql" ]; then m354="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/baslinje_omprov_354.sh" "$DB"; then echo "prov 354 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/rokprov_baslinje_350.sh" "$DB"'), KEDJA.index('sh "$DIR/baslinje_omprov_354.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            for lista in re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t):
                self.assertIn("354", re.findall(r"\d{3}", lista), (f, lista))
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        self.assertIn("supabase/migrations/" + MIG_NAMN, bas)
        bas354 = [f for f in ip.bas_ordning(str(ROOT), 354) if f]
        for nr in ("332_kort_startunderlag", "337_baslinjehinder_arende", "345_startunderlag_gapkrav", "346_validerade_startsteg"):
            self.assertIn("supabase/migrations/%s.sql" % nr, bas354)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas354)

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("354" in status["ej_i_drift"], "354" in status["i_drift"])
        text = status["driftordning"]["354"]
        for ord_ in ("Kräver 270, 332, 337, 345 och 346", "efter 352", "353", "tests/db/baslinje_omprov_354.sh",
                     "supabase/rollback/354_baslinje_tidigare_ja.sql", "Kontroll före drift-ja", "Mingle", "Proceed",
                     "zeus_selftest_baslinje_omprov_354 8/8"):
            self.assertIn(ord_, text)
        for d in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(d, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        for nr in ("270", "332", "337", "345", "346"):
            self.assertIn(nr, status["i_drift"])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_baslinje_omprov_354"])
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        # Tobias drift-ja 2026-11-24 ("ja 354 0a4bbc60") är bundet till exakt dessa filer.
        self.assertEqual(ja["354"]["citat"], "ja 354 0a4bbc60")
        self.assertEqual(ja["354"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
        self.assertEqual(ja["354"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 354]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"], rad[0]["pr"]), ("claude", "claude/mingle-baslinje-354", None))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 7)
        self.assertEqual(len(re.findall(r"^mutera ", PROV, re.M)), 14)
        self.assertEqual(len(re.findall(r"^mutera .* repro '", PROV, re.M)), 4)
        for t in ("FORE_K='%s'" % " ".join(FORE.values()), "EFTER_K='%s'" % " ".join(EFTER.values()),
                  "echo 'prov 354: ok'", '$Q -1 -d "$DB" -f "$A354"', 'test "$t" = " 8/8 8/8"', "REPRO=7",
                  "ip.bas_ordning('.', 354)", "zeus_agarbeslut_svara(b, 'ja', null)",
                  "test \"$(stilla \"$DB\")\" = 'redo_for_omprov|codex|false/2|0|1|0'"):
            self.assertIn(t, PROV)


if __name__ == "__main__":
    unittest.main()
