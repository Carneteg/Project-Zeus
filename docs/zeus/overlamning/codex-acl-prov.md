# codex-acl-prov

- Mål: isolerat ACL-prov med spårbart avslag, ingen databasändring.
- Ägare / reserv: codex / claude
- Gren och sha: codex/acl-prov från e4eed7d3 på ca52b4e0 (#1885).
- Gjort: Rättade lägesfältet och namnkonflikten. Kräver rätt körnings-id, catalog_changed, 0/1 och återställd katalog efter varje del. Misslyckad containerkontroll ger aldrig grönt. Form och DriftEvidence gröna lokalt.
- Nästa steg: fristående granskning av slutversion och grön CI före merge.
- Hinder: Docker krävs i CI. Återkontrollens integration väntar separat i #1243.
- Reservbyte: Claude synkar, låter granska och mergar från 2026-12-31 23:22 CET. Provkoden är Codex.
- Senast uppdaterad: 2026-12-31 23:25 CET av claude
- Andel byggorder godkända på första försöket: 83 av 129 med forsok=0 (2026-12-31).
