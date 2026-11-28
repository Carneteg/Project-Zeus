# cursor-k9-bestall-funktion-20261128

- Mål: Knapp "Beställ funktion" i Beslutskön (#1153 K9); rad med vad/varför/prioritet och läge till levererad.
- Ägare / reserv: cursor / claude
- Gren och sha: `cursor/k9-bestall-funktion-366e` · tip efter rematch main (se Exact på PR).
- Gjort: Kontrakt + klient; Claude UNDERKÄNN rättat; rematch `origin/main` (dirty → konflikter LESSONS/RESERVATIONER/index.html lösta; UNDERKÄNN-fix kvar).
- Nästa steg: Exact GODKÄNN + grön CI på tip → Claude merge. Migration Claude. Cursor mergar inte.
- Hinder: Ingen tabell/RPC i drift — ägaren kan inte spara förrän Claude landat migrationen. Behövs: tabell `zeus_funktion_bestallning` (fält enligt `contracts/views/zeus_funktion_bestallning.row.schema.json`), RPC `zeus_funktion_bestall(p_vad, p_varfor, p_prioritet)` → `{id, lage:'inkommen'}`, grant execute till authenticated/is_admin, RLS. Valfritt: visa inkommen i `zeus_beslutsko` med ny `kalla`.
- Senast uppdaterad: 2026-11-28 16:45 CET av cursor
