# kommandobryggan-satt-malprofil-20261123

- Mål: Ägaren kan sätta målprofil via formulär i v3 som anropar `zeus_malprofil_satt` (format via `zeus_framtid_kontroll`). Sparningen bekräftas både när svaret är ett jsonb-objekt och när det är en lista med en rad.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/satt-malprofil-26e9, tip efter M1 (se senaste commit), PR #1036.
- Gjort: formulär + RPC; `blMalprofilRad` läser objekt/lista. Rematch `5e6bceb4` (main `5a5693b1`/#1087). M1: provet anropar `blMalprofilSpara` med stubbad `sb.rpc` och riktig `esc` (param `p_projekt`, escapad utskrift, ett rpc vid dubbelklick). L: `BL_MALPROFIL_OBEKRAFTAT`; ingen `uhRita` vid fel (formuläret behålls).
- Nästa steg: Exact GODKÄNN på M1-tippen; grön CI; Claude mergar (C-lista sites-admin; Tobias "1034, 1036 du mergar"). Cursor mergar inte.
- Hinder: inga i koden.
- Senast uppdaterad: 2026-11-26 av cursor
