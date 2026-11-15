"""317: ägarens beslut fryses när svaret är satt (Tobias: "Ja, frys i 316"; byggs som 317 efter 316).

Frågans text och grund fryses också (Tobias: "Ja, frys även de fälten"; Codex P1 på #828 om detaljer och project_id).
"""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/317_frys_agarbeslut.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/317_frys_agarbeslut.sql").read_text(encoding="utf-8")
M316 = (ROOT / "supabase/migrations/316_mergevakt_cockpit_ja.sql").read_text(encoding="utf-8")
M253 = (ROOT / "supabase/migrations/253_beslutsrouting.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/frys_agarbeslut_317.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
SVAR_MD5 = "4a54a209e3af2d74113d332362fa8448"
TRIGDEF = ("CREATE CONSTRAINT TRIGGER zeus_agarbeslut_frys_317 AFTER UPDATE ON public.zeus_agarbeslut "
           "DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN ((old.svar IS NOT NULL)) "
           "EXECUTE FUNCTION zeus_agarbeslut_frys_317()")
FRYSTA = ("id", "typ", "bunt", "pr_nummer", "migration", "fragat_av", "svar", "svar_av",
          "skapad_at", "besvarad_at", "forfaller_at")
TEXT = ("kategori", "rubrik", "forklaring", "rekommendation", "risk", "alternativ", "vid_ja", "vid_nej",
        "detaljer", "kostnad_sek", "lank", "byggplan_id")
# Fält som medvetet inte fryses efter svaret.
FRIA = ("resultat", "kommentar", "prioritet", "beslutsklass", "regel_id", "omklassificerad_skal")
# Fryst utom när främmande nyckeln (on delete set null) nollar det för ett borttaget projekt.
PROJEKT = ("project_id",)
EN_GANG = ("verkstalld_at", "omklassificerad_at")
# Status går bara framåt efter svaret (Codex P1 på #828), enligt tabellen.
STATUS = ("status",)
OVERGANGAR = {"ja": ("verkstalld", "misslyckad", "inaktuell", "omklassificerad"),
              "nej": ("verkstalld", "misslyckad", "inaktuell")}
ALLA_STATUS = ("vantar", "ja", "nej", "verkstalld", "misslyckad", "inaktuell", "omklassificerad")


def kropp(fn):
    return fn.split(" as $$", 1)[1].split("$$", 1)[0]


def md5(fn):
    return hashlib.md5(kropp(fn).encode()).hexdigest()


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def inbaddad(sql, marke):
    return sql.split("$%s$" % marke, 2)[1].strip("\n")


FRYS = funktion(MIG, "zeus_agarbeslut_frys_317")
ST317 = funktion(MIG, "zeus_selftest_frys_agarbeslut_317")


class Migration317(unittest.TestCase):
    def test_sjalvtesterna_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_frys_agarbeslut_317"])

    def test_inget_destruktivt_och_ingen_transaktionskontroll(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertTrue(z.har_schemaandring(MIG))
        self.assertNotRegex(MIG, r"(?im)^(update|insert|delete)\b")
        self.assertNotRegex(MIG, r"(?m)^grant ")

    def test_varje_kolumn_ar_fryst_eller_fri(self):
        # Kolumnerna i zeus_agarbeslut i drift (information_schema, avläst 2026-11-15, Codex P1 på #828).
        drift = ("id", "typ", "rubrik", "forklaring", "vid_ja", "vid_nej", "kostnad_sek", "pr_nummer", "migration", "lank",
                 "fragat_av", "status", "kommentar", "resultat", "skapad_at", "besvarad_at", "verkstalld_at", "byggplan_id",
                 "project_id", "forfaller_at", "prioritet", "rekommendation", "risk", "alternativ", "bunt", "svar", "svar_av",
                 "beslutsklass", "kategori", "regel_id", "omklassificerad_at", "omklassificerad_skal", "detaljer")
        delar = FRYSTA + TEXT + EN_GANG + FRIA + PROJEKT + STATUS
        self.assertEqual(sorted(delar), sorted(drift))
        self.assertEqual(len(set(delar)), len(delar))

    def test_frysningen(self):
        self.assertIn("returns trigger language plpgsql set search_path = public as $$", FRYS)
        self.assertNotIn("security definer", FRYS)
        self.assertIn("  if old.svar is null then\n    return null;\n  end if;", FRYS)
        for f in FRYSTA + TEXT:
            self.assertIn("    when new.%s is distinct from old.%s then '%s'\n" % (f, f, f), FRYS)
        for f in EN_GANG:
            self.assertIn("when old.%s is not null and new.%s is distinct from old.%s" % (f, f, f), FRYS)
        for fritt in FRIA:
            self.assertNotIn("new.%s " % fritt, FRYS)
        self.assertIn("raise exception 'zeus_spärr: % ändras inte efter ägarens svar (317, fråga %)', f, old.id;", FRYS)
        # project_id: fryst, utom till null när projektet inte längre finns (on delete set null).
        self.assertIn("  if f is null and new.project_id is distinct from old.project_id then\n"
                      "    if new.project_id is not null or exists (select 1 from board_projects where id = old.project_id) then\n"
                      "      f := 'project_id';\n    end if;\n  end if;\n  if f is not null then", FRYS)
        self.assertEqual(FRYS.count("return null;"), 2)
        self.assertIn("execute 'create constraint trigger zeus_agarbeslut_frys_317 after update on zeus_agarbeslut "
                      "deferrable initially deferred for each row when (old.svar is not null) "
                      "execute function zeus_agarbeslut_frys_317()';", MIG)
        self.assertIn("revoke all on function zeus_agarbeslut_frys_317() from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_selftest_frys_agarbeslut_317() from public, anon, authenticated, service_role;", MIG)
        self.assertEqual(re.findall(r"^create or replace function (\w+)\(", MIG, re.M),
                         ["zeus_agarbeslut_frys_317", "zeus_selftest_frys_agarbeslut_317"])

    def test_status_gar_bara_framat(self):
        self.assertIn("  if new.status is distinct from old.status\n"
                      "     and not (old.status = 'ja' and old.svar = 'ja'\n"
                      "                and new.status in ('verkstalld', 'misslyckad', 'inaktuell', 'omklassificerad')\n"
                      "              or old.status = 'nej' and old.svar = 'nej'\n"
                      "                and new.status in ('verkstalld', 'misslyckad', 'inaktuell')) then\n"
                      "    raise exception 'zeus_spärr: status går inte från % till % efter ägarens svar % (317, fråga %)',\n"
                      "      old.status, new.status, old.svar, old.id;\n  end if;\n"
                      "  -- Status ja eller nej stämmer alltid med ägarens svar.\n"
                      "  if new.status in ('ja', 'nej') and new.status is distinct from new.svar then\n", FRYS)
        # Statusprövningen kommer efter de frysta fälten, så att ett fryst fält alltid ger sitt eget fel.
        self.assertLess(FRYS.index("raise exception 'zeus_spärr: % ändras inte"), FRYS.index("if new.status is distinct from old.status"))
        # Tabellen i självtestet: varje fall i del 19 är en tillåten övergång, varje fall i 20 och 21 en otillåten.
        def lista(namn):
            return re.findall(r"'?(\w+)'?", ST317.split("  %s := array[" % namn, 1)[1].split("];", 1)[0])
        svar, fore, efter, delar = lista("ssvar text[]"), lista("sfore text[]"), lista("sefter text[]"), lista("sdel int[]")
        self.assertEqual(len({len(svar), len(fore), len(efter), len(delar)}), 1)
        for s_, f_, e_, d_ in zip(svar, fore, efter, delar):
            self.assertIn(f_, ALLA_STATUS)
            self.assertIn(e_, ALLA_STATUS)
            tillaten = (f_ == e_ and f_ not in ("ja", "nej")) or (f_ == s_ and e_ in OVERGANGAR.get(f_, ()))
            if d_ == "19":
                self.assertTrue(tillaten and f_ in (s_, "verkstalld", "inaktuell"), (s_, f_, e_))
            elif d_ == "20":
                self.assertFalse(tillaten, (s_, f_, e_))
            else:
                self.assertEqual(d_, "21")
                self.assertIn(f_, ("ja", "nej"))
                self.assertNotEqual(f_, s_)
        # Varje otillåten väg till ja eller vantar prövas: nej, verkstalld, inaktuell, misslyckad och omklassificerad -> ja.
        prov = set(zip(svar, fore, efter, delar))
        for f_ in ("nej", "verkstalld", "inaktuell", "misslyckad", "omklassificerad"):
            self.assertTrue(any(x[1] == f_ and x[2] == "ja" and x[3] == "20" for x in prov), f_)
        for f_ in ("ja", "nej"):
            self.assertIn((f_, f_, "vantar", "20"), prov)
        for f_, tillatna in OVERGANGAR.items():
            for e_ in tillatna:
                self.assertTrue(any(x[1] == f_ and x[2] == e_ and x[3] == "19" for x in prov)
                                or (f_, e_) in (("ja", "verkstalld"),), (f_, e_))
        self.assertIn("perform set_config('zeus.svar_backfill', '1', true);", ST317)
        # En riktig commit: nej -> ja faller, också följt av verkställandet i samma transaktion.
        commit = (ROOT / "tests/db/frys_commit_317.sql").read_text(encoding="utf-8")
        nej = commit.split("select zeus_agarbeslut_svara(:'qn317', 'nej', null)", 1)[1]
        self.assertIn("update zeus_agarbeslut set status = 'ja' where id = :'qn317';\n"
                      "select 'commit317_nej1:'", nej)
        self.assertIn("begin;\nupdate zeus_agarbeslut set status = 'ja' where id = :'qn317';\n"
                      "select zeus_agarbeslut_verkstall(:'qn317', 'verkstalld',", nej)
        for rad in ("commit317_nej1:nej:nej:true", "commit317_nej2:nej:nej:true",
                    "commit317_nej3:verkstalld:nej:Prov 317: nej verkställt",
                    "status går inte från nej till ja efter ägarens svar nej (317, fråga ",
                    "status går inte från verkstalld till ja efter ägarens svar nej (317, fråga "):
            self.assertIn(rad, KEDJA)

    def test_kontrollen_star_overst(self):
        forsta = MIG.index("do $kontroll317$")
        slut = MIG.index("end $kontroll317$;")
        for skapas in ("create or replace function zeus_agarbeslut_frys_317(", "do $trigger317$",
                       "create or replace function zeus_selftest_frys_agarbeslut_317("):
            self.assertLess(slut, MIG.index(skapas))
        kontroll = MIG[forsta:slut]
        # Gemini på #828: to_regclass, så att det egna felet visas när tabellen saknas.
        self.assertNotIn("::regclass", kontroll)
        self.assertIn("to_regclass('zeus_agarbeslut') is null", kontroll)
        for f in FRYSTA + TEXT + EN_GANG:
            self.assertIn("'%s'" % f, kontroll.split(") <> 26", 1)[0])
        self.assertIn("'project_id')) <> 26", kontroll)
        self.assertIn("is distinct from '%s'" % SVAR_MD5, kontroll)
        self.assertIn("is distinct from 'f766d5de6f6984acbdcd848ae7e52f29'", kontroll)
        self.assertIn("is distinct from 'ec16b816d863d0c880bd8ee116a9e63c'", kontroll)
        # Bara den slutliga 316 godtas: den äldre 316 (ffde6c92, e22aaec5) har aldrig varit i drift.
        for gammal in ("ffde6c9234bcd68e496397731de705d8", "e22aaec55df1f69a7c7acdb45f326e2c"):
            self.assertNotIn(gammal, MIG)
        self.assertIn("v is distinct from '%s'" % md5(FRYS), kontroll)
        self.assertIn("v is distinct from '%s'" % md5(ST317), kontroll)
        self.assertIn(TRIGDEF, kontroll)
        self.assertIn("t.tgconstraint <> 0 and t.tgdeferrable and t.tginitdeferred and t.tgtype = 17", kontroll)
        self.assertIn("pg_get_triggerdef(t.oid) = '%s'" % TRIGDEF, ST317)
        self.assertIn("is distinct from '%s' then 'triggerfunktionen är inte 317:s'" % md5(FRYS), ST317)
        # Den uppskjutna prövningen gör att 272:s, 277:s och 316:s självtester inte ändras.
        self.assertNotIn("zeus_selftest_cockpit_atgarder_272()", MIG.split("do $kontroll317$", 1)[1].split("-- ====", 1)[0])
        self.assertNotIn("create or replace function zeus_selftest_cockpit_atgarder_272", MIG)
        self.assertNotIn("create or replace function zeus_selftest_mergevakt_cockpit_ja_316", MIG)

    def test_beroendena(self):
        trig = funktion(M253, "zeus_agarbeslut_svar_spara")
        self.assertEqual(md5(trig), SVAR_MD5)
        self.assertIn("'f766d5de6f6984acbdcd848ae7e52f29'", M316)
        self.assertIn("'ec16b816d863d0c880bd8ee116a9e63c'", M316)

    def test_sjalvtestet(self):
        self.assertIn("language plpgsql security definer set search_path = public as $$", ST317)
        self.assertEqual(len(re.findall(r"^    '\d+\. ", ST317, re.M)), 21)
        del18 = ST317.split("-- 18: projektet", 1)[1].split("-- 12: ett tillåtet", 1)[0]
        for bit in ("update zeus_agarbeslut set project_id = p2 where id = q2;",
                    "update zeus_agarbeslut set project_id = null where id = q2;"):
            self.assertIn(bit, del18)
        # Del 17: varje textfält ändras i en egen sats, och felet ska nämna just det fältet.
        ftext = ("kategori", "rubrik", "forklaring", "rekommendation", "rekommendation", "risk", "risk",
                 "alternativ", "alternativ", "vid_ja", "vid_nej", "kategori", "detaljer", "detaljer",
                 "kostnad_sek", "kostnad_sek", "lank", "lank", "byggplan_id", "project_id")
        del17 = ST317.split("-- 17: frågans text", 1)[1].split("end loop;", 1)[0]
        satser = re.findall(r"^          (?:when (\d+) then|else) update zeus_agarbeslut set (.*?) where id = q;$", del17, re.M)
        self.assertEqual(len(satser), 20)
        for i, (_, sats) in enumerate(satser):
            frysta = [f for f in TEXT + PROJEKT if re.search(r"\b%s = " % f, sats)]
            self.assertEqual(frysta, [ftext[i]], sats)
        self.assertEqual(re.findall(r"'(\w+)'", ST317.split("ftext text[] := array[", 1)[1].split("];", 1)[0]), list(ftext))
        self.assertIn("elsif sqlerrm like 'zeus_spärr: ' || ftext[i] || ' ändras inte efter ägarens svar (317, fråga %)' then", ST317)
        self.assertIn("raise exception 'zeus_selftest_rollback';", ST317)
        self.assertIn("    set constraints zeus_agarbeslut_frys_317 immediate;", ST317)
        self.assertIn("  begin\n    set constraints zeus_agarbeslut_frys_317 deferred;\n  exception when others then\n    null;\n  end;\n"
                      "  perform set_config('request.jwt.claims', '', true);", ST317)
        self.assertIn("perform zeus_agarbeslut_svara(q, 'ja', 'Självtest 317');", ST317)
        self.assertIn("perform zeus_agarbeslut_verkstall(q, 'verkstalld', 'Självtest 317: verkställd');", ST317)
        self.assertIn("r := zeus_cockpit_rapportera_272(p);", ST317)

    def test_aterstallningen(self):
        forsta_andring = ATER.index("execute 'drop trigger")
        for kontroll in ("zeus_agarbeslut_frys_317 har en okänd källtext", "zeus_selftest_frys_agarbeslut_317 har en okänd källtext",
                         "triggern zeus_agarbeslut_frys_317 finns men har en annan definition", TRIGDEF):
            self.assertLess(ATER.index(kontroll), forsta_andring, kontroll)
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(ATER)],
                         ["execute 'drop trigger if exists zeus_agarbeslut_frys_317 on zeus_agarbeslut';",
                          "execute 'drop function if exists zeus_agarbeslut_frys_317()';",
                          "execute 'drop function if exists zeus_selftest_frys_agarbeslut_317()';"])
        self.assertEqual(ATER.count("do $ater317$"), 1)
        self.assertIn("inga 317-objekt finns. Ingen ändring.", ATER)
        self.assertNotRegex(ATER, r"(?im)^\s*(update|insert|delete)\b")
        self.assertNotIn("::regclass", ATER)

    def test_mutationsprov_och_kedjan(self):
        self.assertEqual(len(re.findall(r"^select pg_temp\.(?:mutera317|trigger317)\(", PROV, re.M)), 60)
        for f in TEXT:
            self.assertIn("E'    when new.%s is distinct from old.%s then ''%s''\\n', ''" % (f, f, f), PROV)
        blk = KEDJA.split('db317="', 1)[1]
        for del_ in ("frys_agarbeslut_317.sql", "frys_commit_317.sql", "st317:21/21", "supabase/rollback/317_frys_agarbeslut.sql",
                     "efter_ater2:", "efter_om:", "finns redan med 317:s definition", "inga 317-objekt finns",
                     "funktion:ok sjalvtest:ok trigger:ok", "vakt316:ok frys:ok trigger:ok"):
            self.assertIn(del_, blk)
        for m in (md5(FRYS), md5(ST317)):
            self.assertIn(m, blk)
        commit = (ROOT / "tests/db/frys_commit_317.sql").read_text(encoding="utf-8")
        self.assertIn("\\set ON_ERROR_STOP off", commit)
        # Bara nej -> ja -> verkstalld körs i en egen transaktion; allt annat committas sats för sats.
        self.assertEqual(commit.count("begin;"), 1)
        self.assertEqual(commit.count("\ncommit;\n"), 1)
        for f in TEXT + PROJEKT:
            self.assertRegex(commit, r"(?m)^update zeus_agarbeslut set %s = " % f)
        self.assertIn("delete from board_projects where id = :'pb317';", commit)

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("317", status["ej_i_drift"] + status["i_drift"])
        ordning = status["driftordning"]["317"]
        self.assertTrue(ordning.startswith("Kräver 183, 192, 203, 253, 272 och 277, som är i drift, och 316."))
        self.assertIn("Kör efter 316 i nummerordning.", ordning)
        self.assertIn("C-listad.", ordning)
        self.assertIn("Ja, frys i 316", ordning)
        self.assertIn("Advisors väntas bli 20/0/160/1 från 20/0/160/1", ordning)
        if "317" in status["ej_i_drift"] and "317" not in json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]:
            self.assertTrue(ordning.endswith("Ej i drift; drift-ja saknas i DRIFT_JA.json."))
        krav = set(z.forutsattningar("317", MIG, status))
        self.assertEqual(krav, {"183", "192", "203", "253", "272", "277", "316"})
        self.assertTrue(krav - {"316"} <= set(status["i_drift"]))
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        # Tobias drift-ja (2026-11-15, "driftsätt 827 och 828"): finns 317 i DRIFT_JA ska det vara bundet till exakt denna SQL.
        if "317" in drift_ja["migrationer"]:
            self.assertEqual(drift_ja["migrationer"]["317"]["sql_sha256"],
                             hashlib.sha256((ROOT / "supabase/migrations/317_frys_agarbeslut.sql").read_bytes()).hexdigest())


if __name__ == "__main__":
    unittest.main()
