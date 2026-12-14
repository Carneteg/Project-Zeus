"""453: månadsabonnemang i Stripe. Förnyelser (invoice.paid) blir verifierade intäkter; Edge Function stripe skapar
ett månadspris när uppdraget ber om det.

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_stripe_abonnemang_453, 4/4 i kontrollen
efteråt) och av tests/db/stripe_abonnemang_453.sh. Här prövas att filerna gör det de säger: kontrollen överst med
driftens md5, att den nya källan är 089:s med exakt tre ändringar, att återställningen är 089:s källa ordagrant,
rättigheterna, Edge Function och listorna.
"""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAMN = "453_stripe_abonnemang.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
SQL089 = (ROOT / "supabase/migrations/089_stripe_rattelser.sql").read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/453.json").read_text(encoding="utf-8"))
MD5 = "12166c53f5bf84da8d3620941394cb51"
SHARED = (ROOT / "supabase/functions/_shared/stripe.ts").read_text(encoding="utf-8")
EDGE = (ROOT / "supabase/functions/stripe/index.ts").read_text(encoding="utf-8")


def handelse(sql, namn="zeus_stripe_handelse"):
    m = re.search(r"create or replace function (?:public\.)?%s\(p_signatur text, p_payload text\)\n.*?\nend \$\$;" % namn, sql, re.S)
    return m.group(0)


class Migration453(unittest.TestCase):
    def test_kontroll_overst_med_driftens_kalla(self):
        kontroll = SQL[SQL.index("do $kontroll453$"):SQL.index("end $kontroll453$;")]
        self.assertLess(SQL.index("do $kontroll453$"), SQL.index("create function"))
        self.assertIn(f"md5(pg_get_functiondef('public.zeus_stripe_handelse(text,text)'::regprocedure)) is distinct from '{MD5}'", kontroll)
        self.assertIn("453: redan installerad", kontroll)
        self.assertIn("453: oväntad källa", kontroll)

    def test_nya_kallan_ar_089_med_tre_andringar(self):
        gammal = handelse(SQL089).replace("create or replace function zeus_stripe_handelse", "create or replace function public.zeus_stripe_handelse")
        ny = handelse(SQL)
        ref = "     where r.source like 'stripe:cs_%' and r.stripe_object_id = o ->> 'payment_intent' limit 1;"
        ref_ny = "     where (r.source like 'stripe:cs_%' or r.source like 'stripe:in_%') and r.stripe_object_id = o ->> 'payment_intent' limit 1;"
        self.assertEqual(gammal.count(ref), 2)
        forvantad = gammal.replace(ref, ref_ny).replace(
            "  elsif typ = 'checkout.session.async_payment_failed' then",
            "  elsif typ = 'invoice.paid' then\n    -- 453: förnyelsen av ett månadsabonnemang.\n"
            "    return zeus_stripe_boka_faktura_453(o);\n  elsif typ = 'checkout.session.async_payment_failed' then")
        self.assertEqual(ny, forvantad)

    def test_aterstallningen_ar_089_ordagrant(self):
        gammal = handelse(SQL089).replace("create or replace function zeus_stripe_handelse", "create or replace function public.zeus_stripe_handelse")
        self.assertEqual(handelse(ROLLBACK), gammal)
        self.assertIn(f"is distinct from '{MD5}'", ROLLBACK)
        self.assertIn("drop function if exists public.zeus_stripe_boka_faktura_453(jsonb);", ROLLBACK)
        self.assertIn("drop function if exists public.zeus_selftest_stripe_abonnemang_453();", ROLLBACK)
        self.assertNotRegex(ROLLBACK.lower(), r"\b(delete|truncate|drop table|update)\b")

    def test_fornyelsen(self):
        f = SQL[SQL.index("create function public.zeus_stripe_boka_faktura_453"):SQL.index("revoke all on function public.zeus_stripe_boka_faktura_453")]
        self.assertLess(f.index("= 'subscription_create'"), f.index("<> 'subscription_cycle'"))
        self.assertIn("coalesce(l.rad #>> '{price,id}', l.rad #>> '{pricing,price_details,price}')", f)
        self.assertIn("order by l.nr limit 1", f)
        self.assertNotIn("payments", f)
        self.assertIn("<> 'sek'", f)
        self.assertIn("'stripe:' || (o ->> 'id')", f)
        self.assertIn("on conflict do nothing", f)
        self.assertIn("'^in_[A-Za-z0-9]+$'", f)

    def test_inget_nytt_schema_eller_api_ratt(self):
        kod = "\n".join(r.split("--", 1)[0] for r in SQL.split("\n")).lower()
        for ord_ in ("create table", "alter table", "create trigger", "create policy", "cron.schedule", "zeus_installningar (", "drop "):
            self.assertNotIn(ord_, kod)
        self.assertEqual(kod.count("create function"), 2)
        self.assertEqual(re.findall(r"\bgrant\b[^;]*;", kod),
                         ["grant execute on function public.zeus_selftest_stripe_abonnemang_453() to service_role;"])
        self.assertIn("revoke all on function public.zeus_stripe_boka_faktura_453(jsonb) from public, anon, authenticated, service_role;", SQL)

    def test_sjalvtestet_och_kontrollen_efterat(self):
        self.assertIn("for r in select * from public.zeus_selftest_stripe_abonnemang_453() loop", SQL)
        self.assertIn("raise exception 'zeus_selftest_rollback';", SQL)

    def test_edge_function(self):
        self.assertIn('"invoice.paid",', SHARED)
        self.assertIn('if (intervall === "manad") par.push(["recurring[interval]", "month"]);', SHARED)
        self.assertIn('export const WEBHOOK_API_VERSION = "2025-02-24.acacia";', SHARED)
        self.assertIn('["api_version", WEBHOOK_API_VERSION]', SHARED)
        self.assertIn('const intervall = b.intervall ?? "engang";', EDGE)
        self.assertIn("if (!intervallOk(intervall)) return json(400", EDGE)
        self.assertIn("prisForm(String(produkt.id), pris, intervall)", EDGE)

    def test_listorna(self):
        self.assertIn("453", STATUS["i_drift"])
        self.assertNotIn("453", STATUS["ej_i_drift"])
        ordning = STATUS["driftordning"]["453"]
        self.assertIn("väntat 4/4", ordning)
        self.assertIn("C-listad", ordning)
        self.assertEqual(RESERVATION["nummer"], 453)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/stripe-abonnemang-453")

    def test_slutprovet(self):
        st = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
        self.assertIn(" 453:3 ", st)
        self.assertIn('if [ "$(basename "$f")" = "453_stripe_abonnemang.sql" ]; then continue; fi', st)
        self.assertIn('sh "$DIR/stripe_abonnemang_453.sh" "$DB"', st)
        self.assertIn("if number == 453:", (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
