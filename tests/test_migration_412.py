"""412: en avstämd modellanslutning går vidare till kontrollprov från pulsen (rött i drift 2026-12-05, MiMo).

Beteendet prövas i databasen (tests/db/avstamd_anslutning_412.sh, slutprov 412 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger: inget befintligt ändras (403:s svep rörs inte), cron-jobbet, att credits och quota inte rörs,
att nyckeln inte binds om, att övergången följer 273:s automatiska takt, att återställningen tar bort det 412 lade till, listorna (STATUS, SLUTPROV,
CI.md, reservationen) och sha256 i DRIFT_JA.json.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "412_avstamd_anslutning_provas.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
DRIFT_JA = json.loads((MIGRATIONER / "DRIFT_JA.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/avstamd_anslutning_412.sh").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/412.json").read_text(encoding="utf-8"))


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Kallor(unittest.TestCase):
    def test_bara_412s_funktioner_och_inget_befintligt(self):
        ren = utan_kommentarer(SQL)
        skapade = re.findall(r"(?im)^create (?:or replace )?function public\.(\w+)\(", ren)
        self.assertEqual(sorted(skapade), ["zeus_avstamda_anslutningar_412", "zeus_selftest_avstamd_anslutning_412"])
        self.assertNotRegex(ren, r"(?i)create or replace")
        self.assertNotRegex(ren, r"(?i)\b(drop|alter|truncate|delete)\b")
        self.assertNotRegex(ren, r"(?i)\bgrant\b")
        # Granskningen #1365 (N1): 403:s svep, som 407:s självtest låser med md5, rörs inte.
        self.assertNotIn("zeus_tekniska_kort_403", ren)
        self.assertEqual(len(re.findall(r"(?i)\bupdate\s+(?!skip)\w", ren)), 1)
        self.assertIn("where id = c.id and status = 'reconcile';", SQL)

    def test_kontrollen_overst(self):
        fore = SQL[SQL.index("do $fore412$"):SQL.index("end $fore412$;")]
        self.assertIn("412: redan installerad; ingenting ändrat.", fore)
        self.assertIn("zeus-avstamda-anslutningar-412", fore)
        for f in ("zeus_modellanslutning_avstamd(uuid)", "zeus_modellanslutning_nyckel_gallande(uuid)",
                  "zeus_modellanslutning_nasta(", "zeus_installning(text)"):
            self.assertIn(f, fore)

    def test_cron_jobbet(self):
        self.assertIn("perform cron.schedule('zeus-avstamda-anslutningar-412', '17 0,3-23 * * *',", SQL)
        self.assertIn("$c$select set_config('request.jwt.claims', '', false); select public.zeus_avstamda_anslutningar_412()$c$",
                      SQL)
        self.assertIn("if exists (select 1 from pg_namespace where nspname = 'cron') then", SQL)

    def test_credits_quota_nyckel_takt_och_nodstopp(self):
        start = SQL.index("create function public.zeus_avstamda_anslutningar_412()")
        kropp = SQL[start:SQL.index("end $$;", start)]
        self.assertIn("coalesce(m.reason, 'unknown') not in ('credits', 'quota')", kropp)
        self.assertIn("coalesce(m.owner_reason, 'unknown') not in ('credits', 'quota')", kropp)
        self.assertIn("m.status = 'reconcile' and m.access_path = 'vaxel'", kropp)
        self.assertIn("if not zeus_modellanslutning_avstamd(c.id) then", kropp)
        self.assertIn("p.status in ('claimed', 'transport', 'reconcile')", kropp)
        self.assertIn("if zeus_request_role() <> '' then", kropp)
        self.assertIn("if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then\n    return 0;", kropp)
        # Granskningen #1365 (HÖG 1): nyckeln är ägarens; 412 kräver gällande nyckel och binder aldrig om.
        self.assertIn("and zeus_modellanslutning_nyckel_gallande(m.id)", kropp)
        self.assertNotIn("secret_", utan_kommentarer(kropp))
        self.assertNotIn("zeus_secrets", utan_kommentarer(kropp))
        # Granskningen #1365 (MEDEL 2): 273:s automatiska takt, inget manuellt prov.
        self.assertIn("v_nasta := zeus_modellanslutning_nasta(c.reason, c.provider_reset_at, c.owner_reset_at, "
                      "c.temporary_attempts, now(),", kropp)
        self.assertIn("if v_nasta is null then\n      continue;", kropp)
        self.assertIn("set status = 'unavailable', next_probe_at = v_nasta, manual_probe = false, version = version + 1, "
                      "updated_at = now()", kropp)
        self.assertNotIn("manual_probe = true", kropp)
        self.assertIn("limit 20 for update skip locked", kropp)

    def test_rattigheter_och_sjalvtestet(self):
        for f in ("zeus_avstamda_anslutningar_412()", "zeus_selftest_avstamd_anslutning_412()"):
            self.assertIn(f"revoke all on function public.{f} from public, anon, authenticated, service_role;", SQL)
        self.assertIn("returns table(test text, ok boolean, detalj text)", SQL)
        start = SQL.index("create function public.zeus_selftest_avstamd_anslutning_412()")
        self.assertEqual(SQL[start:SQL.index("end $$;", start)].count("return next;"), 5)
        self.assertIn("if v_ok <> 5 or v_n <> 5 then", SQL)

    def test_aterstallningen(self):
        self.assertIn("perform cron.unschedule('zeus-avstamda-anslutningar-412');", ROLLBACK)
        self.assertIn("drop function if exists public.zeus_avstamda_anslutningar_412();", ROLLBACK)
        self.assertIn("drop function if exists public.zeus_selftest_avstamd_anslutning_412();", ROLLBACK)
        self.assertNotIn("create", utan_kommentarer(ROLLBACK).lower())


class Listor(unittest.TestCase):
    def test_status_slutprov_ci_och_reservationen(self):
        self.assertIn("412", set(STATUS["i_drift"]) | set(STATUS["ej_i_drift"]))
        self.assertIn("412", STATUS["driftordning"])
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 377:1 412:4 907:2 ')
        self.assertIn('if hoppa 412; then :; elif ! sh "$DIR/avstamd_anslutning_412.sh" "$DB"; then', KEDJA)
        self.assertIn('= "412_avstamd_anslutning_provas.sql" ]; then continue; fi', KEDJA)
        self.assertIn("Basen, sedan 412, 332, 336, 337, 340, 342, 347, 349, 354, 355, 364, 386, 388, 404 |", CI)
        self.assertEqual(RESERVATION["nummer"], 412)
        self.assertEqual(RESERVATION["agare"], "claude")

    def test_provet_kraver_kastbar_databas_och_proven_rader(self):
        self.assertIn("zeus_selftest|zeus_selftest_*) ;;", PROV_SH)
        for rad in ("självtestet 5/5", "beteendet 3/3", "återställningen ger före-lägets schema",
                    "utan 412 fälls beteendet", "412 prov 1: driftens kort står som reconcile",
                    "bytt nyckel", "ett andra varv och nödstopp rör inget", "m412-agarkredit"):
            self.assertIn(rad, PROV_SH)

    def test_drift_ja_bunden_till_filen(self):
        ja = DRIFT_JA["migrationer"].get("412")
        self.assertIsNotNone(ja, "412 saknar post i DRIFT_JA.json")
        self.assertEqual(ja["sql_sha256"], hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest())
        self.assertEqual(ja["rollback_sha256"],
                         hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest())
        self.assertIn("Ja, med grindar (Recommended)", ja["citat"])


if __name__ == "__main__":
    unittest.main()
