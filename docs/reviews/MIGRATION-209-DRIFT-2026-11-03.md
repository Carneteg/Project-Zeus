# Migration 209 i drift (2026-11-03)

Tobias i chatten 2026-11-03: "ja merga 440 och kör 209". PR #440 mergades som `8620e1e`.

## Vad 209 gör
- Styrningsgrinden B: projekttidslinjen. `zeus_projekt_tidslinje(p_projekt)` (bara ägaren) ger en rad per planversion, byggorder, försök och ägarbeslut i tidsordning med observation, bedömning, alternativ, beslut, åtgärd, resultat, nästa steg och mandat. Ingen rå modelltext.
- `zeus_byggorder` får `pr_nummer`, `head_sha` och `verifierad_sha`; `zeus_forsok` får `tester`, `pr_nummer` och `head_sha`. Alla tomma för befintliga rader.
- `verifierad_sha` sätts bara av triggern `zeus_byggorder_verifierad` när delen är godkänd och head är känd, och låses sedan. Det är återställningsmålet för styrningsgrinden C.
- `zeus_forsok_logga` (204:s funktion, samma signatur) tar emot fälten och kontrollerar formatet. Inga data ändras.

## Driftflödet
| Steg | Resultat |
|---|---|
| 1. Filen på main | `supabase/migrations/209_tidslinje.sql`, md5 `58b8bcef…` (med sista radbrytningen) och `1b2de883…` (utan) |
| 2. Torrkörning | Hela texten som en dollarciterad sträng i ett DO-block med md5-kontroll, `execute`, självtesterna och `raise`. tidslinje 6/6, forbedomning 9/9, tidsestimat 3/3, styrskydd 9/9. Inget sparades. |
| 3. `apply_migration` | Version `20261103063922`, namnet `209_tidslinje` |
| 4. Självtester i drift | tidslinje 6/6, forbedomning 9/9, tidsestimat 3/3, styrskydd 9/9 |
| 5. md5 | Den lagrade texten `1b2de883bcca08b0a46d2686c47a0a13` är identisk med filen utan sista radbrytningen |
| 6. Advisors (säkerhet) | 13/0/125/1. +1 `authenticated_security_definer_function_executable` för `zeus_projekt_tidslinje(uuid)`, väntat: funktionen är security definer som `zeus_projekt_puls` och nekar alla utom ägaren (självtestets fall 5). Ny baslinje 13/0/125/1. |
