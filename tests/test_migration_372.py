from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/372_tva_statusar_per_steg.sql").read_text(encoding="utf-8")


class Migration372(unittest.TestCase):
    def test_tva_statusar_i_fyra_stegtabeller(self):
        for table in ("agent_tasks", "zeus_byggplaner", "zeus_byggorder", "zeus_moln_korningar"):
            block = SQL[SQL.index("alter table public." + table):]
            self.assertIn("teknisk_status", block[:700])
            self.assertIn("acceptans_status", block[:700])

    def test_fyra_belagda_falskt_grona_fall(self):
        for marker in ("projektanalys_nekad", "then 'noop'", "zeus_repo_lasningar", "zeus_projektbyggen"):
            self.assertIn(marker, SQL)

    def test_statusfakta_hojer_inte_mandat(self):
        low = SQL.lower()
        self.assertNotIn("grant execute", low)
        self.assertNotIn("service_role;\n+grant", low)
        self.assertIn("security_invoker=true", low)
        self.assertIn("revoke all on public.zeus_stegstatus_372", low)


if __name__ == "__main__":
    unittest.main()
