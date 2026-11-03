# Migration 206 i drift (2026-11-02)

Tobias i chatten 2026-11-02: "431 godkänt". PR #431 mergades som `9f11fb7`.

## Vad 206 gör
- `zeus_stopp_orsak(order)` ger stoppvaktens orsak som en egen funktion. Stoppvakten och pulsen säger därför samma sak.
- `zeus_stoppvakt()` bygger på 203:s svep.
  - Ett uppdrag i felkön vars byggorder hör till en ersatt plan avfärdas direkt.
  - Frågan börjar med "Rekommendation: …" och "Varför: …", och kolumnen `rekommendation` fylls.
- `zeus_projekt_puls()` ger en rad per projekt om vad Zeus gör just nu: arbetar, står på tur, väntar på dig, står still, klar eller pausad. Raden visar också delar klara, pågående kostnad och de tre senaste händelserna. Bara ägaren kan läsa den.
- Inga tabeller eller data ändras.

## Driftflödet
| Steg | Resultat |
|---|---|
| 1. Filen på main | `supabase/migrations/206_projektpuls_stoppvakt.sql`, md5 `6f1ecbc0…` (med sista radbrytningen) och `810e9ba4…` (utan) |
| 2. Torrkörning | Hela texten i ett anrop följt av självtestet och `raise`. Resultatet var 3/3 och inget sparades. |
| 3. `apply_migration` | Version `20261102182104`, namnet `206_projektpuls_stoppvakt` |
| 4. Självtest i drift | `zeus_selftest_projekt_puls` 3/3 (pulsen läser 1 projekt) |
| 5. md5 | Den lagrade texten `810e9ba4f9f1f7a6ecfdb2c5e5411679` är identisk med filen utan sista radbrytningen |
| 6. Advisors (säkerhet) | 13 INFO / 0 ERROR / 124 WARN `authenticated_security_definer_function_executable` / 1 annan WARN. Ökningen +1 är väntad: `zeus_projekt_puls` anropas av inloggad användare och spärrar till ägaren med `is_admin()`. Ny baslinje 13/0/124/1. |

## Nästa steg
#433 (207, tidsestimat) ny-baseras på main, mergas och körs i drift efter 206, enligt Tobias ja 18:08.
