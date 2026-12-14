"""457: en återbetald eller bestridd första abonnemangsmånad dras av (rättning av 453:s kända gräns).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_stripe_forsta_manad_457, 4/4 i kontrollen
efteråt: Tobias tre testfall 2026-12-14 och rättigheterna) och av tests/db/stripe_forsta_manad_457.sh. Här prövas att
filerna gör det de säger: kontrollen överst med 453:s md5, att den nya källan är 453:s med exakt tre ändringar, att
återställningen är 453:s källa ordagrant, tabellens rättigheter och listorna.
"""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAMN = "457_stripe_forsta_manad.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
SQL453 = (ROOT / "supabase/migrations/453_stripe_abonnemang.sql").read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/457.json").read_text(encoding="utf-8"))
MD5 = "0a071af0cb7a6460b1edc2457067decd"


def handelse(sql):
    return re.search(r"create or replace function public\.zeus_stripe_handelse\(p_signatur text, p_payload text\)\n.*?\nend \$\$;",
                     sql, re.S).group(0)


class Migration457(unittest.TestCase):
    def test_kontroll_overst_med_453s_kalla(self):
        kontroll = SQL[SQL.index("do $kontroll457$"):SQL.index("end $kontroll457$;")]
        self.assertLess(SQL.index("do $kontroll457$"), SQL.index("create table"))
        self.assertIn(f"md5(pg_get_functiondef('public.zeus_stripe_handelse(text,text)'::regprocedure)) is distinct from '{MD5}'", kontroll)
        self.assertIn("457: redan installerad", kontroll)
        self.assertIn("457: kräver 453 i drift", kontroll)

    def test_nya_kallan_ar_453_med_tre_andringar(self):
        gammal, ny = handelse(SQL453), handelse(SQL)
        forvantad = gammal.replace("  n int;\nbegin", "  n int;\n  svar jsonb;\nbegin").replace(
            "    return zeus_stripe_boka_session(o);\n",
            "    svar := zeus_stripe_boka_session(o);\n"
            "    -- 457: en session i abonnemangsläge saknar payment_intent; första fakturan har den (före eller efter sessionen).\n"
            "    if (svar ->> 'hanterad')::boolean and o ->> 'mode' = 'subscription'\n"
            "       and coalesce(o ->> 'subscription', '') ~ '^sub_[A-Za-z0-9]+$' then\n"
            "      perform zeus_stripe_forsta_manad_457(o ->> 'subscription', 'stripe:' || (o ->> 'id'), null);\n"
            "    end if;\n    return svar;\n").replace(
            "  elsif typ = 'invoice.paid' then\n",
            "  elsif typ = 'invoice.paid' then\n"
            "    if coalesce(o ->> 'billing_reason', '') = 'subscription_create'\n"
            "       and coalesce(o ->> 'subscription', '') ~ '^sub_[A-Za-z0-9]+$'\n"
            "       and coalesce(o ->> 'payment_intent', '') ~ '^pi_[A-Za-z0-9]+$' then\n"
            "      perform zeus_stripe_forsta_manad_457(o ->> 'subscription', null, o ->> 'payment_intent');\n"
            "    end if;\n")
        self.assertNotEqual(forvantad, gammal)
        self.assertEqual(ny, forvantad)

    def test_aterstallningen_ar_453_ordagrant(self):
        self.assertEqual(handelse(ROLLBACK), handelse(SQL453))
        self.assertIn(f"is distinct from '{MD5}'", ROLLBACK)
        for d in ("drop function if exists public.zeus_selftest_stripe_forsta_manad_457();",
                  "drop function if exists public.zeus_stripe_forsta_manad_457(text,text,text);",
                  "drop table if exists public.zeus_stripe_forsta_manad_457;"):
            self.assertIn(d, ROLLBACK)
        self.assertNotRegex(ROLLBACK.lower(), r"\b(delete|truncate|update)\b")

    def test_sammanfogningen(self):
        f = SQL[SQL.index("create function public.zeus_stripe_forsta_manad_457"):SQL.index("revoke all on function public.zeus_stripe_forsta_manad_457")]
        self.assertIn("set kalla = coalesce(f.kalla, excluded.kalla), payment_intent = coalesce(f.payment_intent, excluded.payment_intent)", f)
        self.assertIn("if l.kalla is not null and l.payment_intent is not null then", f)
        self.assertIn("where source = l.kalla and stripe_object_id is distinct from l.payment_intent;", f)
        # Bara sessionens rad (stripe:cs_…) kan få ett nytt stripe_object_id: tabellens check håller källan.
        self.assertIn("kalla text check (kalla ~ '^stripe:cs_[A-Za-z0-9_]+$')", SQL)
        kod = "\n".join(r.split("--", 1)[0] for r in SQL.split("\n")).lower()
        self.assertEqual(len(re.findall(r"\bupdate board_revenue\b", kod)), 1)
        self.assertNotRegex(kod, r"\b(delete|truncate)\b|drop ")

    def test_tabell_och_rattigheter(self):
        kod = "\n".join(r.split("--", 1)[0] for r in SQL.split("\n")).lower()
        self.assertEqual(kod.count("create table"), 1)
        self.assertIn("alter table public.zeus_stripe_forsta_manad_457 enable row level security;", kod)
        self.assertNotIn("create policy", kod)
        self.assertNotIn("create trigger", kod)
        self.assertNotIn("cron.schedule", kod)
        self.assertIn("revoke all on table public.zeus_stripe_forsta_manad_457 from public, anon, authenticated, service_role;", kod)
        self.assertIn("revoke all on function public.zeus_stripe_forsta_manad_457(text,text,text) from public, anon, authenticated, service_role;", kod)
        self.assertEqual(re.findall(r"\bgrant\b[^;]*;", kod),
                         ["grant execute on function public.zeus_selftest_stripe_forsta_manad_457() to service_role;"])

    def test_sjalvtestet_har_tobias_testfall(self):
        self.assertIn("for r in select * from public.zeus_selftest_stripe_forsta_manad_457() loop", SQL)
        self.assertIn("raise exception 'zeus_selftest_rollback';", SQL)
        self.assertIn("steg := array[s_a, f_a, s_a, f_a, f_b, s_b, f_b, s_b];", SQL)
        self.assertIn("foreach kropp in array array[r_a, r_a] loop", SQL)
        self.assertIn("foreach kropp in array array[c_a, c_a, r_c, r_c] loop", SQL)

    def test_listorna(self):
        self.assertIn("457", STATUS["ej_i_drift"])
        self.assertNotIn("457", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["457"]
        self.assertIn("väntat 4/4", ordning)
        self.assertIn("C-listad", ordning)
        self.assertIn("Advisors väntas bli 27/0/173/1 från 26/0/173/1", ordning)
        self.assertEqual(RESERVATION["nummer"], 457)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/stripe-forsta-manad-457")

    def test_slutprovet(self):
        st = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
        self.assertIn(" 457:3 ", st)
        self.assertIn('if [ "$(basename "$f")" = "457_stripe_forsta_manad.sql" ]; then continue; fi', st)
        self.assertIn('sh "$DIR/stripe_forsta_manad_457.sh" "$DB"', st)
        self.assertIn("if number == 457:", (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
