"""376: leveranskvittot (BYGGPLAN C3). Statiska prov av migrationen, återställningen, molnets anrop, kedjan,
driftordningen och reservationen; databasprovet är tests/db/leveranskvitto_376.sh (slutprov i tests/db/selftest.sh)
och molnets prov är cloud/test_projektpr.py (Publiceringen, Webblasarprovet).

Läget i drift 2026-11-29 (läst med SELECT): Elpriskollen har adressen i zeus_projektbyggen men status vantar, och
ingenting binder adressen till en order, en merge-commit, ett prov av sidan eller ett besök."""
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
import reservationer as res  # noqa: E402

MIG_NAMN = "376_leveranskvitto.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/leveranskvitto_376.sh").read_text(encoding="utf-8")
DRIFTLIK = (ROOT / "tests/db/leveranskvitto_376_driftlik.sql").read_text(encoding="utf-8")
MOLN = (ROOT / "cloud/projektpr.py").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja (tests/db/selftest.sh). 376 ersätter ingen funktion.
NYA = {"zeus_projekt_leveranskvitto_guard()": "d332dcd4650a3ccda69c5dcf3fef54aa",
       "zeus_projekt_leveranskvitto_bedom(uuid)": "350b477923b97dd789dc1d9e5b7b7f9b",
       "zeus_projekt_publicerad_moln(uuid,text,text,text,text)": "7050fc87159bb029a7205b51c1b66696",
       "zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])": "71b8b270758d40e768aac9b5cefed94c",
       "zeus_projekt_leveranskvitto_prova(uuid)": "e156f0cf78c86470a76aabc2124f1826",
       "zeus_selftest_leveranskvitto_376()": "0656f57c2670ea38f56cde40e84b116c"}
MOLNET = ("zeus_projekt_publicerad_moln(uuid,text,text,text,text)",
          "zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])", "zeus_projekt_leveranskvitto_prova(uuid)")
TIO = ("last_commit", "pr_nummer", "head_sha", "granskad_sha", "mergad_sha", "vercel_status", "adress",
       "webblasarprov", "projekt_url", "besok_id")


def funktion(namn):
    i = MIG.index("create or replace function public." + namn + "(")
    return MIG[i:MIG.index("end $$;", i) + 7]


class Migration376(unittest.TestCase):
    def test_kontroll_fore_allt_och_efterat(self):
        forsta = MIG.index("do $kalla376$")
        self.assertLess(forsta, MIG.index("create table"))
        self.assertLess(forsta, MIG.index("create or replace function"))
        kalla = MIG[forsta:MIG.index("end $kalla376$;")]
        for namn in NYA:
            self.assertIn("to_regprocedure('public.%s') is not null" % namn, kalla)
        self.assertIn("to_regclass('public.zeus_projekt_leveranskvitton') is not null", kalla)
        efter = MIG[MIG.index("do $efter376$"):MIG.index("end $efter376$;")]
        for namn, md5 in NYA.items():
            self.assertIn("('public.%s', '%s'" % (namn, md5), efter)
        self.assertIn("st.alla <> 10 or st.gron <> 10", efter)
        self.assertNotRegex(MIG + ATER, r"EFTER_[A-Z]")

    def test_tio_varden_och_tva_statusar(self):
        tabell = MIG[MIG.index("create table public.zeus_projekt_leveranskvitton"):MIG.index("create index")]
        for kolumn in TIO + ("korning", "status", "saknas", "nyckel"):
            self.assertRegex(tabell, r"(?m)^  %s " % kolumn, kolumn)
        self.assertIn("korning in ('pagar', 'gick', 'fel')", tabell)
        self.assertIn("status in ('ofullstandig', 'klar')", tabell)
        self.assertIn("besok_id is not null", tabell)  # klar kräver besöksraden också i tabellens check
        bedom = funktion("zeus_projekt_leveranskvitto_bedom")
        for saknas in ("last_commit", "pr_nummer", "head_sha", "granskad_sha", "vercel_status", "webblasarprov",
                       "projekt_url", "besoksrad"):
            self.assertIn("array_append(v_saknas, '%s')" % saknas, bedom)
        self.assertIn("x.utm ->> 'source' = 'zeus-leveranskvitto' and x.utm ->> 'content' = k.nyckel", bedom)
        self.assertIn("x.created_at >= k.prov_start_at and x.created_at <= k.webblasarprov_at + interval '2 minutes'", bedom)
        self.assertIn("if k.status <> 'klar' then", bedom)

    def test_ett_200_svar_racker_aldrig(self):
        publ = funktion("zeus_projekt_publicerad_moln")
        self.assertIn("if p_vercel = 'klar' and b.url is null then", publ)
        self.assertIn("zeus_projekt_mandat_tillater(o.project_id, 'publicera')", publ)
        self.assertIn("o.status <> 'godkand'", publ)
        self.assertIn("v_adress := 'https://zeus-' || b.slug || '.vercel.app';", publ)
        prov = funktion("zeus_projekt_webblasarprov_moln")
        self.assertIn("if k.vercel_status is distinct from 'klar' then", prov)
        # Molnet: ingen reserv med ett 200-svar och inget anrop till 081:s funktion.
        self.assertNotIn("adress_svarar", MOLN)
        self.assertNotIn("'zeus_projekt_publicerad'", MOLN)
        for namn in ("zeus_projekt_publicerad_moln", "zeus_projekt_webblasarprov_moln", "zeus_projekt_leveranskvitto_prova"):
            self.assertIn("'%s'" % namn, MOLN)
        self.assertIn("order['_last_commit'] = base", MOLN)

    def test_rattigheter_och_klass(self):
        for namn in NYA:
            sig = namn.replace(",", ", ")
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % sig, MIG)
        grants = re.findall(r"(?m)^grant .*$", MIG)
        self.assertEqual(sorted(grants), sorted(
            ["grant select on public.zeus_projekt_leveranskvitton to authenticated;"]
            + ["grant execute on function public.%s to service_role;" % n.replace(",", ", ") for n in MOLNET]))
        self.assertIn("alter table public.zeus_projekt_leveranskvitton enable row level security;", MIG)
        self.assertIn("for select to authenticated using (public.is_admin());", MIG)
        self.assertEqual(MIG.count("security definer set search_path = public, pg_temp as $$"), 5)
        self.assertEqual(klassa.klassa_text(MIG, MIG_NAMN).klass, "BK-C")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_leveranskvitto_376"])
        for s in ("drop ", "truncate", "alter table zeus_", "update zeus_projektbyggen set status"):
            self.assertNotIn(s, MIG.split("create or replace function public.zeus_selftest_leveranskvitto_376()")[0], s)
        self.assertNotIn("create or replace function public.zeus_projekt_publicerad(", MIG)
        self.assertNotIn("decrypted_secrets", MIG)

    def test_aterstallningen(self):
        for md5 in NYA.values():
            self.assertIn(md5, ATER)
        self.assertLess(ATER.index("do $kalla376r$"), ATER.index("drop "))
        for namn in NYA:
            self.assertIn("drop function if exists public.%s;" % namn.replace(",", ", "), ATER)
        self.assertIn("drop table if exists public.zeus_projekt_leveranskvitton;", ATER)
        for s in ("delete from", "update zeus_", "insert into", "truncate", "create "):
            self.assertNotIn(s, ATER, s)

    def test_kedjan_och_provet(self):
        # 376 går i nummerloopen (inte uppskjuten), med återställningsprovet direkt efter och slutprovet i del 3.
        self.assertNotIn('"376_leveranskvitto.sql" ]; then m376=', KEDJA)
        self.assertIn('if [ "$(basename "$f")" = "376_leveranskvitto.sql" ]; then prov376_ater; fi', KEDJA)
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]*\b376:3\b')
        self.assertIn('elif ! sh "$DIR/leveranskvitto_376.sh" "$DB"; then echo "prov 376 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertFalse(MIG.startswith("-- körs efter:"))
        self.assertIn('mutationsprov 376: $n/$v', PROV)
        self.assertEqual(len(re.findall(r"(?m)^mutera [a-z_]+ ", PROV)), 10)
        self.assertIn("utan besöksrad: status ofullstandig korning gick saknas", PROV)
        self.assertIn("rollback;", DRIFTLIK.splitlines()[-1])

    def test_status_och_reservation(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift står 376 i ej_i_drift, efter drift i i_drift (kvittot flyttar raden).
        self.assertIn("376", status["ej_i_drift"] + status["i_drift"])
        text = status["driftordning"]["376"]
        for ord_ in ("Kräver 081, 091, 209 och 365 (i drift)", "tests/db/leveranskvitto_376.sh",
                     "supabase/rollback/376_leveranskvitto.sql", "zeus_selftest_leveranskvitto_376 10/10",
                     "Kontroll-SELECT före drift-ja", "Advisors väntas bli 26/0/163/1 från 26/0/163/1"):
            self.assertIn(ord_, text)
        for md5 in NYA.values():
            self.assertIn(md5, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertEqual(z.forutsattningar("376", MIG, status), ["081", "091", "209", "365"])
        self.assertEqual(z.forvantat_fore("376", status), (26, 0, 163, 1))
        self.assertEqual(z.forvantat_efter("376", (26, 0, 163, 1, 0), status), (26, 0, 163, 1, 0))
        rad = [r for r in res.ladda()["migrationer"] if r["nummer"] == 376]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/leveranskvitto-376"))


if __name__ == "__main__":
    unittest.main()
