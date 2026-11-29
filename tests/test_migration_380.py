"""380: leveranskvittots besöksfönster (uppföljning av 376, BYGGPLAN C3). Statiska prov av migrationen,
återställningen, kedjan, driftordningen och reservationen; databasprovet är tests/db/leveranskvitto_380.sh (slutprov
i tests/db/selftest.sh).

Fynden i granskningen av #1167: ett nytt webbläsarprov flyttade fönstrets övre gräns utan gräns, och nollställningen
vid ett nytt klar saknade prov (W2-W4 överlevde 376:s självtest)."""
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

MIG_NAMN = "380_leveranskvitto_provfonster.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M376 = (ROOT / "supabase/migrations/376_leveranskvitto.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/leveranskvitto_380.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja (tests/db/selftest.sh).
FORE_BEDOM = "350b477923b97dd789dc1d9e5b7b7f9b"
EFTER = {"zeus_projekt_leveranskvitto_bedom(uuid)": "33978c5d522c741bf1e1047f8a2b0a79",
         "zeus_selftest_leveranskvitto_380()": "d765ef29a9662b3ea1ea1aa207711db6"}
GRANS = "and x.created_at <= least(k.webblasarprov_at, k.prov_start_at + interval '3 minutes') + interval '2 minutes'"


def funktion(text, namn):
    i = text.index("create or replace function public." + namn + "(")
    return text[i:text.index("end $$;", i) + 7]


class Migration380(unittest.TestCase):
    def test_bedomningen_ar_376_utom_fonstret(self):
        ny = funktion(MIG, "zeus_projekt_leveranskvitto_bedom")
        gammal = funktion(M376, "zeus_projekt_leveranskvitto_bedom")
        self.assertIn(GRANS, ny)
        self.assertIn("and x.created_at >= k.prov_start_at\n", ny)
        self.assertNotIn("x.created_at <= k.webblasarprov_at + interval '2 minutes'", ny)
        self.assertEqual(
            ny.replace("and x.created_at >= k.prov_start_at\n       " + GRANS,
                       "and x.created_at >= k.prov_start_at and x.created_at <= k.webblasarprov_at + interval '2 minutes'"),
            gammal)
        # Återställningen har 376:s bedömning ordagrant.
        self.assertEqual(funktion(ATER, "zeus_projekt_leveranskvitto_bedom"), gammal)

    def test_376_andras_inte_och_ingen_annan_funktion(self):
        self.assertEqual(re.findall(r"create or replace function public\.([a-z0-9_]+)\(", MIG),
                         ["zeus_projekt_leveranskvitto_bedom", "zeus_selftest_leveranskvitto_380"])
        for s in ("create table", "alter table", "create trigger", "create policy", "cron.schedule"):
            self.assertNotIn(s, MIG, s)
        self.assertEqual(re.findall(r"(?m)^\s*grant ", MIG), [])
        self.assertEqual(klassa.klassa_text(MIG, MIG_NAMN).klass, "BK-C")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_leveranskvitto_380"])

    def test_kontroll_fore_och_efter(self):
        forsta = MIG.index("do $kalla380$")
        self.assertLess(forsta, MIG.index("create or replace function"))
        kalla = MIG[forsta:MIG.index("end $kalla380$;")]
        self.assertIn(FORE_BEDOM, kalla)
        self.assertIn(EFTER["zeus_projekt_leveranskvitto_bedom(uuid)"], kalla)
        efter = MIG[MIG.index("do $efter380$"):MIG.index("end $efter380$;")]
        for namn, md5 in EFTER.items():
            self.assertIn("('public.%s', '%s')" % (namn, md5), efter)
        self.assertIn("st.alla <> 4 or st.gron <> 4", efter)
        self.assertNotRegex(MIG + ATER, r"EFTER_[A-Z]")
        for namn in EFTER:
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;"
                          % namn.replace(",", ", "), MIG)

    def test_sjalvtestet_provar_klar_tva_ganger(self):
        st = funktion(MIG, "zeus_selftest_leveranskvitto_380")
        self.assertIn("'4. 376:s självtest är 10/10 med 380:s bedömning'", st)
        self.assertIn("from public.zeus_selftest_leveranskvitto_376() s", st)
        del3 = st[st.index("-- 3: kvittot skapades"):st.index("-- 4")]
        self.assertEqual(del3.count("zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress)"), 1)
        self.assertIn("now() - interval '20 minutes'", del3)  # created_at före det första provet (W2)
        self.assertIn("k.prov_start_at is distinct from now()", del3)  # W4
        self.assertIn("k.webblasarprov is not null or k.webblasarprov_at is not null", del3)  # W3
        self.assertIn("ett besök från det första provet räknades efter det nya klar", del3)

    def test_aterstallningen(self):
        self.assertLess(ATER.index("do $kalla380r$"), ATER.index("create or replace function"))
        self.assertIn("drop function if exists public.zeus_selftest_leveranskvitto_380();", ATER)
        self.assertIn(FORE_BEDOM, ATER)
        for md5 in EFTER.values():
            self.assertIn(md5, ATER)
        for s in ("delete from", "insert into", "truncate", "drop table"):
            self.assertNotIn(s, ATER, s)
        self.assertEqual(ATER.count("update zeus_"), 1)  # bara i 376:s bedömning

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "380_leveranskvitto_provfonster.sql" ]; then m380="$f"; continue; fi', KEDJA)
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]*\b380:1\b')
        self.assertIn('elif ! sh "$DIR/leveranskvitto_380.sh" "$DB"; then echo "prov 380 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertFalse(MIG.startswith("-- körs efter:"))
        self.assertIn("mutationsprov 380: $n/$v", PROV)
        namn = re.findall(r"(?m)^prova ([A-Za-z0-9_]+) ", PROV)
        for w in ("W1_", "W2_", "W3_", "W4_"):
            self.assertTrue(any(n.startswith(w) for n in namn), w)
        # W2-W4 prövas också mot 376 utan 380 (överlever där).
        self.assertEqual(len(re.findall(r'(?m)^prova W[234]_.*(?:\n  .*)*? 1$', PROV)), 3)

    def test_status_och_reservation(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("380", status["ej_i_drift"])
        self.assertNotIn("380", status["i_drift"])
        text = status["driftordning"]["380"]
        for ord_ in ("Kräver 376", "tests/db/leveranskvitto_380.sh", "supabase/rollback/380_leveranskvitto_provfonster.sql",
                     "zeus_selftest_leveranskvitto_380 4/4", "Advisors väntas bli 26/0/163/1 från 26/0/163/1."):
            self.assertIn(ord_, text)
        for md5 in list(EFTER.values()) + [FORE_BEDOM]:
            self.assertIn(md5, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn("376", z.forutsattningar("380", MIG, status))
        self.assertEqual(z.forvantat_fore("380", status), (26, 0, 163, 1))
        rad = [r for r in res.ladda()["migrationer"] if r["nummer"] == 380]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/leveranskvitto-380"))


if __name__ == "__main__":
    unittest.main()
