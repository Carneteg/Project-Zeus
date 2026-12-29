# codex-acl-prov

- Mål: isolerat ACL-prov med spårbart avslag, ingen databasändring.
- Ägare / reserv: codex / claude
- Gren och sha: codex/acl-prov från c851ab84, ingen PR.
- Gjort: kontrollerat låssläpp, skilt tidsprovet från driftproven och provat avslagets id lokalt.
- Nästa steg: fristående granskning av slutversion och grön CI före merge.
- Hinder: Docker krävs i CI. Återkontrollens integration väntar separat i #1243.
- Senast uppdaterad: 2026-12-29 18:38 CET av codex
- Andel byggorder godkända på första försöket: 82 av 127 med forsok=0 (2026-12-29).
