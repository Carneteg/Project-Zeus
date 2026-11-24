# mingle-baslinje-354-20261124

- Mål: Mingle (och projekt i samma läge) får ett nytt baslinjeförsök en gång på Tobias tidigare ja; i databasen syns en sparad rapport som väntar på Proceed, eller ett ärende hos Claude med felen.
- Ägare / reserv: claude / codex
- Gren och sha: claude/mingle-baslinje-354, första lokala commit (ej pushad), ingen PR
- Gjort: migration 354, återställning, självtest 8/8, tests/db/baslinje_omprov_354.sh, tests/test_migration_354.py, registrering i selftest.sh, isolerat_prov.py, STATUS.json och reservationen.
- Nästa steg: pusha grenen, öppna PR, fristående granskning på exakt head, sedan Tobias drift-ja bundet till sha256 i DRIFT_JA.json.
- Hinder: 352 (PR #1041) ska ligga före 354 i drift; 353 byggs parallellt och ordnas mot 354 när båda finns.
- Senast uppdaterad: 2026-11-24 av claude
