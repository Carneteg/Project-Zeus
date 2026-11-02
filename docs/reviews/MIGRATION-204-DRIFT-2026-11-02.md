# Migration 204 i drift (2026-11-02)

Tobias i chatten 2026-11-02: "ja merge 423 och kör 204". PR #423 mergades som `2bca9ae`.

## Vad 204 gör
- `zeus_forsok_logga` räknar bara försökets egna klara anrop. Försöket börjar vid det senaste av:
  - uppdragets start;
  - den senaste molnkörningens start;
  - föregående loggade försök.

  Funktionen `zeus_forsok_start` ger den tiden. Med 203 räknades alla körningar sedan uppdragets start, så Del 4:s försök 15:23 loggades som 57,68 kr fast det bara varade 0,73 minuter.
- `zeus_byggorder_kontext` ger `kvar_sek`, så molnbyggets standardtak blir aldrig högre än det som är kvar av orderns budget.
- Inga data ändras. Försök som redan är loggade räknas inte om.

## Driftflödet
| Steg | Resultat |
|---|---|
| 1. Filen på main | `supabase/migrations/204_forsokskostnad.sql`, md5 `b2903d2a…` (med sista radbrytningen) och `82a7638f…` (utan) |
| 2. Torrkörning | Hela texten i ett DO-block med md5-kontroll, sedan självtestet och `raise`. Självtestet gav 4/4, och inget sparades. |
| 3. `apply_migration` | Version `20261102160443`, namnet `forsokskostnad` |
| 4. Självtester i drift | `zeus_selftest_forsokskostnad` gav 4/4. 203:s `zeus_selftest_styrskydd` (9/9) och `zeus_selftest_forbedomning` (9/9) är oförändrade. |
| 5. md5 | Lagrad text `82a7638f70bb1de9cc1d5adf6188ea27` är identisk med filen utan sista radbrytningen |
| 6. Advisors (säkerhet) | 13 INFO / 0 ERROR / 123 WARN `authenticated_security_definer_function_executable` / 1 annan WARN. Oförändrat mot baslinjen 13/0/123/1. |

## Molnet
Rättningarna i `cloud/forbedomning.py`, `cloud/projektpr.py` och `cloud/projektbygge.py` gäller från merge (`2bca9ae`). Det betyder:
- förbedömningen begär högst 1000 tokens, inom taket för klassen klassa;
- standardtaket blir högst det som är kvar av budgeten;
- ett tak på 0 kr betyder stopp.

## Nästa steg
Polymorphic Del 4 kan köras igen med "Kör igen" i beslutskön. Förbedömningen väljer då modell och tak. Del 4 bör dock först ses över mot POLY 0.4-analysen, eftersom mätningen redan finns i `evidence/benchmark04.json`. Det gör Tobias.
