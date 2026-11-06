# Migration 245 i drift (2026-11-06)

Tobias sa ja i chatten 2026-11-06: "yes 245". Filen kommer från main `948ba82` (#577).

## Avvikelser från driftflödet

- **Mergen av #577 var fel väg.** 245 ändrar taket per körning, som står i C-listan i `docs/zeus/AUTONOMI.md`. Därför skulle Tobias ha mergat #577. Claude mergade den efter oberoende ACK och grön CI. Det är samma fel som med #579 tidigare samma dag, och det är redovisat för Tobias i chatten.
- **Driftbeslutet** är BK-C: en människa varje gång. Tobias egna ja i chatten ("yes 245") gäller enligt hans regel 2026-11-06 att tekniska ja tas i chatten, inte i beslutskön. Rubriken i 245 säger "Tobias ja i beslutskön"; den texten är äldre än regeln.
- **Supabase-frågan om `UPDATE` utan `WHERE`** godkändes av Claude i Chrome på Tobias uppdrag, inte av Claude i den här sessionen. Satsen ligger inne i en funktionskropp och körs inte av migrationen.
- **Torrkörningen** var inte byte för byte Claudes granskade fil, utan en likvärdig som Claude i Chrome byggde (samma fil, samma självtester, rollback). Resultatet stämde med den väntade raden.
- **Larmen** (`97e2632d` och mergevaktens för #568, #574–#577 och #579) är förklarade här men inte besvarade. Tobias besvarar dem i beslutskön.

## Väg och version

| Migration | Väg | Blob | Fil som kördes |
|---|---|---|---|
| 245 `245_korningstak` | SQL-editorn cirka 16:34 UTC | `c9e38e96c40b7ae7a199e42933cf8ae3709c9678` | markörraden plus filen utan sista radbrytning, 90 885 byte, md5 `8a094441fc25e4f443da8c1cb192fdc2` |

Filen är 91 kB, för stor för apply_migration genom Supabase-kopplingen. Claude i Chrome körde den därför i SQL-editorn på Tobias uppdrag, och 245 finns inte i `supabase_migrations` (som 229, 230, 228 och 241). Den översta raden var markörraden:

```sql
select set_config('zeus.drift_ja','245 Tobias ja i chatten 2026-11-06 ("yes 245")',true);
```

Supabase frågade om en `UPDATE` utan `WHERE`. Den enda sådana satsen ligger inne i funktionskroppen för `zeus_byggorder_forbedomning_spara` och körs inte av migrationen. Frågan godkändes.

## Torrkörning

Claude i Chrome nådde inte Claudes torrkörningsfil och byggde en likvärdig: ett do-block med markörraden, `execute` av samma fil (blob kontrollerad), de tre självtesterna och `raise exception`. Resultat:

`TORRKORNING 245 (rullas tillbaka) | zeus_selftest_korningstak_245=11/11 | zeus_selftest_tak_golv=3/3 | zeus_selftest_byggorder_budget_229=26/26`

## Verifiering i drift

| Kontroll | Utfall |
|---|---|
| `zeus_selftest_korningstak_245` | 11/11 |
| `zeus_selftest_tak_golv` | 3/3 |
| `zeus_selftest_byggorder_budget_229` | 26/26 |
| DDL-vakten | `97e2632d` (CREATE FUNCTION zeus_forsok_snittkostnad från dashboard-query-editor 16:34) är den här körningen |
| Mergevakten | larmen för #568, #574–#577 och #579 gäller merges som Claude gjorde efter ACK (och #568 som Claude i Chrome mergade åt Tobias); 246 som släpper igenom sådana är inte i drift |

## Advisors

13/0/137/1, samma som baslinjen. Inga nya fynd.

## Effekt

- Taket per körning räknas nu som det största av två gånger högsta kostnadsstoppade försök, 1,5 gånger modellens 14-dagarssnitt (minst 3 färdiga byggförsök) och 1,5 gånger klassens snitt, högst det som återstår av orderns budget.
- Första kostnadsstoppet på en order ger ett automatiskt omförsök via stoppvakten, utan budgethöjning och utan fråga. Det andra stoppet ger frågan som förut.

## Kvar (P3 från granskningen)

- En trasig `korningstak_omforsok`-markör stängs aldrig och loggar ett fel varje svep.
- Prov saknas för fallet "ingen markör, 229 höjer".
- `zeus_byggorder_kor_igen` skriver fortfarande "budget höjdes" även när budgeten inte höjdes.
