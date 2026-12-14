# Överlämning: 411 granskarvalet utan granskare

- **Mål:** Elpriskollens och Vattnets byggordrar (f3e1ab93, 027f73d9) ska kunna starta igen. Molnets anrop
  `zeus_moln_bygge_start` och `zeus_moln_klar` föll på PostgREST:s tidsgräns 8 s eftersom `zeus_granskare_valbar`
  räknade fram alla granskarkandidater också för en order utan granskare.
- **Gren:** `claude/granskarval-utan-granskare-411`
- **Gjort:** migration 411, återställning, slutprov `tests/db/granskarval_411.sh` (grönt lokalt på PG16),
  `tests/test_migration_411.py`, listorna och DRIFT_JA-posten enligt kanon 2026-12-01 punkt 4.
- **Nästa steg:** fristående GODKÄNN på exakt head, grön CI, merge, `zeus-drift-godkand` med 411, kvitto-PR, och
  kontroll i G0 att `zeus_moln_nasta_bygge` tar under en sekund och att ordrarna startar.
- **Hinder:** inga kända.
