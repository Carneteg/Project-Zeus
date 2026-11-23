# kommandobryggan-satt-malprofil-20261123

- Mål: Ägaren kan sätta målprofil via formulär i v3 som anropar `zeus_malprofil_satt` (format via `zeus_framtid_kontroll`). Sparningen bekräftas både när svaret är ett jsonb-objekt och när det är en lista med en rad.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/satt-malprofil-26e9, kod e73e0a11a31430f303178804108d511b5e326f42, PR #1036. Granska PR-tippen (överlämningen ovanpå den).
- Gjort: formulär + RPC; `blMalprofilRad` läser objekt eller första raden i en lista; prov för båda formerna; main mergad (8e778632); 91 uppdrags-id, inga dubbletter. #1034:s tip har inte den här raden.
- Nästa steg: fristående GODKÄNN på exakt tip; grön CI; Claude mergar (C-lista sites-admin).
- Hinder: inga. Live-HTTP mot Supabase gick inte från byggmiljön (egress). Returtypen i drift är `returns jsonb` i migration 237, installerad 2026-11-07 (driftkvitto). Ingen senare migration ersätter funktionen.
- Senast uppdaterad: 2026-11-23 av cursor
