# cursor-k9-bestall-funktion-20261128

- Mål: Knapp "Beställ funktion" i Beslutskön (#1153 K9); rad med vad/varför/prioritet och läge till levererad.
- Ägare / reserv: cursor / claude
- Gren och sha: `cursor/k9-bestall-funktion-366e` @ `280b2e85c580081068a002060190f3b8544c64c2`
- Gjort: Kontrakt + klient + prov; Exact **GODKÄNN** på tip `280b2e85c580081068a002060190f3b8544c64c2` (fristående Cursor-underagent).
- Nästa steg: Claude merge efter grön CI (klient BK-A). Claude bygger migration mot kontrakten (se hinder). Cursor mergar inte.
- Hinder: Ingen tabell/RPC i drift — ägaren kan inte spara förrän Claude landat migrationen. Behövs: tabell `zeus_funktion_bestallning` (fält enligt `contracts/views/zeus_funktion_bestallning.row.schema.json`), RPC `zeus_funktion_bestall(p_vad, p_varfor, p_prioritet)` → `{id, lage:'inkommen'}`, grant execute till authenticated/is_admin, RLS. Valfritt: visa inkommen i `zeus_beslutsko` med ny `kalla`.
- Senast uppdaterad: 2026-11-28 16:05 CET av cursor
