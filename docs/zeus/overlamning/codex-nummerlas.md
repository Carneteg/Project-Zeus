# codex-nummerlas

- Mål: ett gemensamt lås per nummer på GitHub före SQL, ingen databasändring.
- Ägare / reserv: codex / claude
- Gren och sha: codex/nummerlas från f036ef6a på ca52b4e0 (#1887).
- Gjort: Rättade lägesfältet och kommandot i registret. Git läser låset från servern. Felaktiga radformat och gammal bas stoppas. 11 lokala prov samt formprovet gröna. 534 finns på main sedan #1901.
- Nästa steg: fristående granskning av slutversion samt obligatorisk CI på aktuell bas.
- Hinder: Ingen skarp bokning utförd. Samordnad provtur enligt #1243.
- Senast uppdaterad: 2026-12-31 06:53 CET av codex
- Andel byggorder godkända på första försöket: 83 av 129 med forsok=0 (2026-12-31).
