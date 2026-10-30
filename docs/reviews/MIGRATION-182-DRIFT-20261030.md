# Migration 182 i drift (2026-10-30)

**Migration:** `182_underlag_utkast.sql`. Analysagenten kan lämna ett utkast per saknat fält när den markerar ett underlag ofullständigt; Tobias ser utkasten i Komplettera-rutan och rättar dem.
- `zeus_ide_underlag.utkast` (jsonb `{fält: text}`)
- ny form `zeus_ide_underlag_ofullstandigt(p_task, p_saknas, p_utkast)`: utkast bara för saknade fält, text på 1–2 000 tecken; den gamla formen med två argument finns kvar
- `zeus_ide_underlag_status` får `utkast` sist (security_invoker, bara ägaren)
- självtest `zeus_selftest_underlag_utkast()`

**Källa:** main `0db4d2c` (#348). CI var grön på alla obligatoriska kontroller, och migrationsjobbet körde alla självtester.

**Fil:** sha256 `f24bbdcadb41d3479af0d5c97c85fcf2ce306aa70734098be0707dd6b5c02c32`, md5 `ad0b3fe01925318d7252d73713617923`.

**Ja:** Tobias sa 2026-10-30 "ja, merga #348 och kör 182 i drift".

## Torrkörning

Claude körde migrationens ändringar inom en transaktion som avbröts. Med de nya definitionerna gav det befintliga självtestet för idé från fil (`zeus_selftest_ide_fran_fil`, 113) 6/6. Efter avbrottet fanns inte kolumnen `utkast`.

## Drift

- version: `20261030191446`
- namn: `underlag_utkast_182`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_underlag_utkast()` 3/3 och `zeus_selftest_ide_fran_fil()` 6/6. Provens ändringar rullades tillbaka.
- **Lagrad SQL-text:** 1 sats med md5 `ad0b3fe01925318d7252d73713617923`, samma värde som filen.
- **Rättigheter:** `authenticated` kan inte köra `zeus_ide_underlag_ofullstandigt` i någon form. Inga riktiga underlag har utkast ännu.
- **Säkerhetsrapport (advisors):** oförändrad mot baslinjen: 12, 2, 93 och 1.

## Inte ändrat

Uppladdningen (`zeus_ide_underlag_skicka`), idékortskravet (`zeus_ide_kort_fel`) och rättigheterna på bucketen. Ett utkast är aldrig belägg; idékortet skapas först när kompletteringen har analyserats.
