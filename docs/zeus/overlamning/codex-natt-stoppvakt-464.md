# codex-natt-stoppvakt-464

- Målet är tre gröna nattpass efter drift.
- Codex bygger på `codex/natt-stoppvakt`. Claude är reserv.
- Kodversion `907c71bbb2f59ea824cf4483bb2f9336785660c9` bygger på main 312461d4.
- Gemensam låsordning för stoppvakten och 261. Lokalt prov med `sh tests/db/nattprov_464_stoppvakt.sh` på driftlik PG16-bas inklusive mutation och återställning.
- Nästa steg är versionsbunden granskning och CI. Vänta med drift till godkänt drift-ja.
- G0 och X7 behöver ordningen 447, 456 och därefter nattprovet. Källkontroll och rollback även på 456:s källor.
