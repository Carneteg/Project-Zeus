# Migration 208 i drift (2026-11-03)

Tobias i chatten 2026-11-03: "3 Ja" (merga och kör 208). PR #436 mergades som `f4bcd63`.

## Vad 208 gör
- Kommentaren på `zeus_projektmandat` säger 2 500 kr i månaden (177, Tobias beslut 2026-11-02).
- Ett projekt med fasen Pausat eller Avvecklat visas som pausat i `zeus_projekt_puls()`, och stoppvakten frågar inte om det.
- Regeln "alltid nästa steg": `zeus_stoppvakt()` del c) frågar "Projektet har inget nästa steg: <namn>" när ett aktivt projekt saknar körande uppdrag, planerad del, molnkörning och väntande fråga längre än `zeus.stoppvakt_timmar`. Högst en fråga per projekt och dygn. Ja lägger ett planeringsuppdrag, nej gör ingenting.
- Inga tabeller, villkor eller data ändras.

## Driftflödet
| Steg | Resultat |
|---|---|
| 1. Filen på main | `supabase/migrations/208_projektregel.sql`, md5 `2da6286c…` (med sista radbrytningen) och `32e0f6c6…` (utan) |
| 2. Torrkörning | Hela texten som en dollarciterad sträng i ett DO-block med md5-kontroll, `execute`, självtesterna och `raise`. projektregel 4/4, projekt_puls 3/3, stoppvakt_kostnad 3/3. Inget sparades. |
| 3. `apply_migration` | Version `20261103045358`, namnet `208_projektregel` |
| 4. Självtester i drift | projektregel 4/4, projekt_puls 3/3, stoppvakt_kostnad 3/3 |
| 5. md5 | Den lagrade texten `32e0f6c6f6d263f560c79f2a239751d9` är identisk med filen utan sista radbrytningen |
| 6. Advisors (säkerhet) | 13/0/124/1, oförändrat mot baslinjen |
