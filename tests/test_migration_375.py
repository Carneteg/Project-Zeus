"""375: roll-loggen (byggplanen C11). Statiska prov av migrationen, återställningen, kedjan, listorna, driftordningen
och reservationen; databasprovet är tests/db/rollogg_375.sh (slut-3 i tests/db/selftest.sh).

Läst i drift med SELECT 2026-11-29 (inte ändrat): zeus_rollhandelse finns inte; zeus_byggorder, zeus_granskningar,
zeus_rokprov och agent_tasks har kolumnerna som triggrarna läser; advisors (security) 26/0/163/1."""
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
import drift_klassa as klassa  # noqa: E402
import isolerat_prov as ip  # noqa: E402
import reservationer as reserv  # noqa: E402

MIG_NAMN = "375_rollhandelse.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/rollogg_375.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning före 375).
EFTER = {
    "zeus_rollhandelse_kort(text)": "7c8f2ef624f38f05a575dd1d32f44af6",
    "zeus_rollhandelse_lagg(uuid,text,text,text,text,text,text,text)": "a7408f5710ea4f18cb210b21741f4656",
    "zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)": "86cf6bc66c518ba1a5fc8fa995437fdc",
    "zeus_rollhandelse_guard()": "05dff56e2c16c1366e4bf9d1b048f17a",
    "zeus_rollhandelse_fran_byggorder()": "5f7aeb2487e53db62a6c6f9646853a5b",
    "zeus_rollhandelse_fran_granskning()": "d7471023401daba92597e37e2411c65c",
    "zeus_rollhandelse_fran_rokprov()": "0acf330033614a34e6ce8be20ee76c82",
    "zeus_selftest_rollhandelse_375()": "69734f541e95de73e388fbc3e551c8e1",
}
TRIGGRAR = (("zeus_rollhandelse", "zeus_rollhandelse_guard"), ("zeus_rollhandelse", "zeus_rollhandelse_guard_truncate"),
            ("zeus_byggorder", "zeus_rollhandelse_byggorder_ny"), ("zeus_byggorder", "zeus_rollhandelse_byggorder_status"),
            ("zeus_granskningar", "zeus_rollhandelse_granskning"), ("zeus_rokprov", "zeus_rollhandelse_rokprov"))


def funktion(text, namn):
    i = text.index("create or replace function public." + namn + "(")
    return text[i:text.index("end $$;", i) + 7] if "language plpgsql" in text[i:i + 400] else text[i:text.index("$$;", text.index("as $$", i) + 5) + 3]


def utan_kommentarer(text):
    return re.sub(r"(?m)--.*$", "", text)


class Migration375(unittest.TestCase):
    def test_kontroll_fore_och_efter(self):
        forsta = MIG.index("do $kalla375$")
        self.assertLess(forsta, MIG.index("create table"))
        self.assertLess(forsta, MIG.index("create or replace function"))
        kalla = MIG[forsta:MIG.index("end $kalla375$;")]
        efter = MIG[MIG.index("do $efter375$"):MIG.index("end $efter375$;")]
        for namn, md5 in EFTER.items():
            self.assertIn("('public.%s', '%s')" % (namn, md5), kalla)
            self.assertIn("('public.%s', '%s'" % (namn, md5), efter)
        for tabell, trigger in TRIGGRAR:
            self.assertIn("('%s', '%s')" % (tabell, trigger), kalla)
        self.assertIn("st.alla <> 7 or st.gron <> 7", efter)
        self.assertIn("to_regclass('public.zeus_rokprov') is null", kalla)
        self.assertNotRegex(MIG + ATER, r"EFTER_[A-Z]")  # inga platshållare för md5 kvar

    def test_tabellen(self):
        tab = MIG[MIG.index("create table if not exists public.zeus_rollhandelse"):MIG.index(");", MIG.index("create table if not exists"))]
        for kol in ("projekt_id uuid not null references public.board_projects(id) on delete cascade",
                    "roll text not null check (roll in ('pm', 'em', 'utvecklare', 'qa', 'granskare', 'drift', 'ekonomi'))",
                    "vad text not null check (char_length(vad) <= 200 and btrim(vad) <> '')",
                    "varfor text not null check (char_length(varfor) <= 200 and btrim(varfor) <> '')",
                    "status text not null check (status in ('planerad', 'pagar', 'klar', 'hinder'))",
                    "belagg text check (belagg is null or (char_length(belagg) <= 200 and btrim(belagg) <> ''))",
                    "nasta_steg text check (nasta_steg is null or (char_length(nasta_steg) <= 200 and btrim(nasta_steg) <> ''))",
                    "tid timestamptz not null default now()"):
            self.assertIn(kol, tab)
        self.assertIn("alter table public.zeus_rollhandelse enable row level security;", MIG)
        self.assertIn("revoke all on table public.zeus_rollhandelse from public, anon, authenticated, service_role;", MIG)
        self.assertIn("grant select on table public.zeus_rollhandelse to authenticated, service_role;", MIG)
        self.assertIn("for select to authenticated using (public.is_admin())", MIG)

    def test_rattigheter_och_klass(self):
        # Bara två grant: läsningen av tabellen och skriv för service_role. Ingen security definer-funktion kan köras av
        # authenticated eller anon, så advisors (security) är oförändrade.
        self.assertEqual(re.findall(r"(?m)^grant .*$", MIG), [
            "grant select on table public.zeus_rollhandelse to authenticated, service_role;",
            "grant execute on function public.zeus_rollhandelse_skriv(uuid, text, text, text, text, text, text) to service_role;"])
        self.assertNotRegex(utan_kommentarer(MIG), r"grant [^;]*function[^;]*to [^;]*\b(authenticated|anon)\b")
        for namn in EFTER:
            argument = namn[namn.index("("):].replace(",", ", ")
            self.assertRegex(MIG, re.escape("revoke all on function public.%s%s" % (namn[:namn.index("(")], argument))
                             + r"\s+from public, anon, authenticated, service_role;")
        # Alla funktioner har search_path med pg_temp sist; alla utom kort och självtestet är security definer.
        huvuden = [(m.group(1), MIG[m.end():MIG.index(" as $$", m.end())])
                   for m in re.finditer(r"create or replace function public\.([a-z0-9_]+)\(", MIG)]
        self.assertEqual(sorted(n for n, _ in huvuden), sorted(n[:n.index("(")] for n in EFTER))
        for namn, huvud in huvuden:
            self.assertIn("set search_path = public, pg_temp", huvud, namn)
            self.assertEqual("security definer" in huvud, namn not in ("zeus_rollhandelse_kort", "zeus_selftest_rollhandelse_375"), namn)
        self.assertEqual(klassa.klassa_text(MIG, MIG_NAMN).klass, "BK-C")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_rollhandelse_375"])
        fore_sjalvtest = utan_kommentarer(MIG.split("create or replace function public.zeus_selftest_rollhandelse_375()")[0])
        for s in ("drop ", "delete from", "update public.", "update zeus_", "insert into"):
            self.assertNotIn(s, fore_sjalvtest.replace("insert into zeus_rollhandelse (projekt_id", ""), s)
        self.assertNotRegex(fore_sjalvtest, r"(?m)^\s*truncate\b")

    def test_skriv_kraver_vad_och_varfor(self):
        skriv = funktion(MIG, "zeus_rollhandelse_skriv")
        self.assertIn("raise exception 'zeus_spärr: 375: raden saknar vad';", skriv)
        self.assertIn("raise exception 'zeus_spärr: 375: raden saknar varför';", skriv)
        for falt in ("p_vad", "p_varfor", "p_belagg", "p_nasta_steg"):
            self.assertIn("char_length(%s) > 200" % falt, skriv)
        self.assertIn("return zeus_rollhandelse_lagg(p_projekt_id, p_roll, p_vad, p_varfor, p_status, p_belagg, p_nasta_steg, 'roll');", skriv)

    def test_triggrarna_faller_aldrig_andringen(self):
        for namn in ("zeus_rollhandelse_fran_byggorder", "zeus_rollhandelse_fran_granskning", "zeus_rollhandelse_fran_rokprov"):
            f = funktion(MIG, namn)
            self.assertEqual(f.count("exception when others then"), 1, namn)
            self.assertEqual(f.count("perform zeus_rollhandelse_lagg("), 1, namn)
            self.assertLess(f.index("  begin\n"), f.index("perform zeus_rollhandelse_lagg("), namn)
            self.assertLess(f.index("perform zeus_rollhandelse_lagg("), f.index("exception when others then"), namn)
            # Projektets lås utan väntan, inne i felfångsten och före inserten (aldrig dödläge med board_projects FOR UPDATE).
            self.assertEqual(f.count(" for key share nowait;"), 1, namn)
            self.assertLess(f.index("  begin\n"), f.index(" for key share nowait;"), namn)
            self.assertLess(f.index(" for key share nowait;"), f.index("perform zeus_rollhandelse_lagg("), namn)
            self.assertIn("raise warning 'zeus_rollhandelse (375): ingen rad för", f, namn)
            self.assertTrue(f.rstrip().endswith("return null;\nend $$;"), namn)
            # Inga modellanrop: inget anrop utåt och ingen kö till Växeln eller molnet.
            for s in ("net.http", "zeus_vaxel", "agent_tasks (", "pg_notify"):
                self.assertNotIn(s, f, (namn, s))
        for tabell, trigger in TRIGGRAR[2:]:
            self.assertRegex(MIG, r"create or replace trigger %s after (insert|update)[^;]* on public\.%s\b" % (trigger, tabell))

    def test_ordet_elpris_inte_i_funktionerna(self):
        # 071:s zeus_selftest_elpris_bort kräver att ingen funktion i public nämner ordet (nattpasset fångade det).
        for namn in EFTER:
            self.assertNotIn("elpris", funktion(MIG, namn[:namn.index("(")]).lower(), namn)

    def test_aterstallningen(self):
        for namn, md5 in EFTER.items():
            self.assertIn("('public.%s', '%s')" % (namn, md5), ATER)
            self.assertIn("drop function if exists public.%s;" % namn.replace(",", ", "), ATER)
        self.assertLess(ATER.index("do $kalla375r$"), ATER.index("drop "))
        for tabell, trigger in TRIGGRAR[2:]:
            self.assertIn("drop trigger if exists %s on public.%s;" % (trigger, tabell), ATER)
        self.assertIn("drop table if exists public.zeus_rollhandelse;", ATER)
        # Utanför 375:s objekt rörs ingenting: inga rader i befintliga tabeller, inga andra funktioner.
        for s in ("delete from", "update ", "insert into", "create ", "cascade"):
            self.assertNotIn(s, utan_kommentarer(ATER), s)
        self.assertNotRegex(utan_kommentarer(ATER), r"(?m)^\s*truncate\b")

    def test_kedjan_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        # 388 (G0, kräver 357) skjuts upp efter 375 och står närmast efter den; 400 (G0-kedjan) kräver 388 och står
        # sist. 375 står närmast efter 373 som förut.
        self.assertEqual(u[u.index(MIG_NAMN) + 1], "388_g0_intag_och_status.sql")
        self.assertEqual(u[u.index(MIG_NAMN) + 1:], ("388_g0_intag_och_status.sql", "400_g0_kedja.sql"))
        self.assertEqual(u[u.index(MIG_NAMN) - 1], "373_granskarprov.sql")
        self.assertIn('if [ "$(basename "$f")" = "375_rollhandelse.sql" ]; then m375="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/rollogg_375.sh" "$DB"; then echo "prov 375 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 375:3(?: [0-9]{3}:[0-9])*"$')
        self.assertLess(KEDJA.index('sh "$DIR/granskarprov_373.sh" "$DB"'), KEDJA.index('sh "$DIR/rollogg_375.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 375) if f]
        for f in ("343_rokprov_natt.sql", "185_byggplan_byggorder.sql", "085_granskning_rattning.sql", "373_granskarprov.sql"):
            self.assertIn("supabase/migrations/" + f, bas)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas)
        bas376 = [f for f in ip.bas_ordning(str(ROOT), 376) if f]
        # 375 är den sista av de uppskjutna; efter den står bara de driftlika som läggs allra sist (374).
        uppskjutna376 = [f for f in bas376 if f.rsplit("/", 1)[1] in u]
        self.assertEqual(uppskjutna376[-1], "supabase/migrations/" + MIG_NAMN)
        efter375 = bas376[bas376.index("supabase/migrations/" + MIG_NAMN) + 1:]
        self.assertEqual(efter375, ["supabase/migrations/" + f for f in ip.DRIFTLIKA_SIST if "supabase/migrations/" + f in bas376])
        self.assertLess(bas376.index("supabase/migrations/343_rokprov_natt.sql"), bas376.index("supabase/migrations/" + MIG_NAMN))
        self.assertIn("ip.bas_ordning('.', 375)", PROV)
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            text = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            self.assertRegex(text, r"373, ?375[)}]", f)
        self.assertIn("if number == 375:", (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8"))
        self.assertRegex((ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8"),
                         r"\| `slut-3` \| Basen, sedan 343, 344, 348, 350, 353, 375(?:, [0-9]{3})* \|")

    def test_dbprovet(self):
        for s in ("stopp ", "torrkörningens mönster", "nattpasset", "återställningen", "mutationer", "zeus_vaxel_log",
                  "session authorization authenticator", "prov 375: loggen fallerar", "board_slot_cap()", "$TOM",
                  "for update", "lock_timeout", "deadlock detected", "felfångsten borta i", "låset väntar i"):
            self.assertIn(s, PROV, s)
        self.assertGreaterEqual(len(re.findall(r"(?m)^mut(sql)? '", PROV)), 25)
        self.assertGreaterEqual(len(re.findall(r"(?m)^stopp ", PROV)), 5)
        self.assertTrue(PROV.rstrip().endswith("echo 'prov 375: ok'"))

    def test_status_och_reservation(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift står 375 i ej_i_drift, efter drift i i_drift (kvittot flyttar raden).
        self.assertIn("375", status["ej_i_drift"] + status["i_drift"])
        text = status["driftordning"]["375"]
        for ord_ in ("Kräver 081, 085, 185 och 343 (i drift)", "tests/db/rollogg_375.sh", "supabase/rollback/375_rollhandelse.sql",
                     "zeus_selftest_rollhandelse_375 7/7", "Kontroll-SELECT före drift-ja", "Advisors väntas bli 26/0/163/1 från 26/0/163/1",
                     "for key share nowait", "Rensning:", "låsprovet"):
            self.assertIn(ord_, text)
        for d in EFTER.values():
            self.assertIn(d, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        # Baslinjen före 375 är den som står för den senaste migrationen i drift, och 375 väntas inte ändra den.
        # Tillståndet före 375: i_drift utan 375 och senare nummer, så att senare baslinjer (401: 26/0/165/1) inte
        # tar över. Då pekar baslinjen på 373 och ska stämma med 375:s "från".
        fore_375 = dict(status, i_drift=[m for m in status["i_drift"] if m.isdigit() and int(m) < 375],
                        ej_i_drift=sorted(set(status["ej_i_drift"]) | {"375"}))
        fore, _ = z.baslinje(fore_375)
        self.assertEqual(z.forvantat_fore("375", fore_375), fore[:4])
        self.assertEqual(z.forvantat_efter("375", fore + (0,), fore_375), fore[:4] + (0,))
        krav = z.forutsattningar("375", MIG, status)
        self.assertEqual(krav, ["081", "085", "185", "343"])
        for nr in krav:
            self.assertIn(nr, status["i_drift"])
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if "375" in ja:
            self.assertEqual(ja["375"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
            self.assertEqual(ja["375"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        # Raden står som egen fil (docs/zeus/reservationer/migrationer/375.json); ladda() ger den sammanslagna vyn.
        rad = [m for m in reserv.ladda()["migrationer"] if m["nummer"] == 375]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/rollogg-375"))


if __name__ == "__main__":
    unittest.main()
