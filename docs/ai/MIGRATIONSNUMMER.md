# Reserverade migrationsnummer

Ett nummer reserveras här **innan** någon skriver SQL med det, och i en egen commit. Ett nummer har exakt en ägare och ett spår. Står numret redan i tabellen tar du nästa lediga, och nummer återanvänds inte.

I produktion avgör `supabase/migrations/STATUS.json` och `list_migrations` vad som gäller. Tabellen nedan säger bara vem som äger vilket nummer.

**Verifierad avvikelse 2026-10-26 15:40 UTC:** produktion har 159 och 162, men saknar 160, 161 och 163–167; senaste migrationspost är `repair_vaxel_cache_columns_129`. Kolumnen ”Bygger på” beskriver avsedd källkodsordning, inte bevisad installationsordning. Ingen får applicera kedjan automatiskt utifrån tabellen.

| Nr | Fil | Spår (PR) | Ägare | Bygger på | Läge 2026-10-26 15:30 UTC |
|---|---|---|---|---|---|
| 160 | `160_zeus_dialog_tva_forsok.sql` | main | Codex | 159 | På main, ej i drift |
| 161 | `161_kimi_swarm_v1.sql` | main (#224) | Codex | 160 | På main, ej i drift |
| 162 | `162_projektfiler_ai_kontext.sql` | main (#227) | Codex + Claude | 161 | I drift (20261025183410) |
| 163 | `163_zeus_styrkontrakt.sql` | #241 (ersätter #228) | Codex | main | Draft |
| 164 | `164_vaxel_osaker_alla_klasser.sql` | #242 (ersätter SQL-delen av #226) | Codex | #241 | Draft |
| 165 | `165_moln_exakt_filpolicy.sql` | main (#239) | Codex | 162 | På main, ej i drift |
| 166 | `166_kain_unknown_cost_null.sql` | #244 (staplad på #242). #233 har en dubblett. | Codex | #242 | Draft. Bara ett av spåren får mergas; se lägesfilen. |
| 167 | `167_v5_budget_idempotens.sql` | #245 (ersätter #240) | Codex | #244 | Draft |
| 168 | – | ledigt; preliminärt föreslaget för atomisk availability-snapshot, inte reserverat | – | Efter 167 om spåret godkänns | Ingen SQL finns |
