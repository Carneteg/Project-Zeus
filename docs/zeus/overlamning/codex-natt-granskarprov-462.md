# codex-natt-granskarprov-462

- Målet är tre gröna nattpass efter drift.
- Codex bygger på `codex/natt-granskarprov`. Claude är reserv.
- Kodversion `760ee63bd072a8f8d82b072909665771df899465` bygger på main 312461d4.
- Historiska granskarprov på samma anslutning. Lokalt prov med `sh tests/db/nattprov_462_granskarprov.sh` på driftlik PG16-bas inklusive mutation och återställning.
- Nästa steg är versionsbunden granskning och CI. Vänta med drift till godkänt drift-ja.
