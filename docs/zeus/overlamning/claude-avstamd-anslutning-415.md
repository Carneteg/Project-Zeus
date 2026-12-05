# Överlämning: 415 avstämd anslutning går till kontrollprov

- **Mål:** MiMo (och varje annan modell med samma läge) ska tas med i Växelns val igen när pulsen har stämt av en
  liten osäker kostnad. I dag står anslutningskortet kvar i `reconcile`, eftersom 401:s `probe_now` kräver ägarsession
  och pulsen saknar en; kritiska skrivanrop går därför till dyrare modeller och tömmer dygnstaket.
- **Gren:** `claude/avstamd-anslutning-provas-412`
- **Gjort:** migration 415, återställning, slutprov `tests/db/avstamd_anslutning_415.sh` (grönt lokalt på PG16, och
  basen utan 415 fälls av beteendet). 415 har ett eget pg_cron-jobb och ändrar ingen befintlig funktion, `tests/test_migration_415.py`, listorna och DRIFT_JA-posten enligt kanon
  2026-12-01 punkt 4.
- **Nästa steg:** fristående GODKÄNN på exakt head, grön CI, merge, `zeus-drift-godkand` med 415, kvitto-PR, och
  kontroll i G0 att kortet 3f0a6ccf går till `unavailable` med nästa prov om 5 minuter vid jobbets första körning (minut 17) och
  till `available` efter 273:s kontrollprov.
- **Hinder:** inga kända.
