# codex-natt-fonster-461

- Målet är tre gröna nattpass efter drift.
- Codex bygger på `codex/natt-fonster`. Claude är reserv.
- Kodversion `b2ce26294080d25a93235ee9ba6a589a94d15199` bygger på main 312461d4.
- Fast nattfönster i omkörningsprovet. Lokalt prov med `sh tests/db/nattprov_461_fonster.sh` på driftlik PG16-bas inklusive mutation och återställning.
- Nästa steg är versionsbunden granskning och CI. Vänta med drift till godkänt drift-ja.
- G0 och X7 behöver ordningen 447, 456 och därefter nattprovet. Källkontroll och rollback även på 456:s källor.
