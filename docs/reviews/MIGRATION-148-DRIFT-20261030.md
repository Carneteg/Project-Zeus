# Migration 148 i drift (2026-10-30)

**Migration:** `148_ide_dubblettgrind.sql`. Dubblettgrind och användningsklass före varje ny idé:
- `zeus_text_tokens`, `zeus_kandidat_klass` (interna, stängda för alla roller)
- `zeus_ide_dubbletter(titel, kort, arbetsyta)`: jämför titel, problem och målgrupp mot öppna och godkända idéer samt aktiva och pausade projekt; ägaren och exekveraren kan förhandsgranska
- `zeus_ide_skapa`: samma som 110 i drift, plus klassgrind (`zeus_formaga` går till lärande, `oklar` stoppas, bevakning/GitHub måste ange `anvandning`) och dubblettgrind under ett transaktionslås per arbetsyta
- bevaknings- och GitHub-schemat får instruktionen om `kort.anvandning`
- självtest `zeus_selftest_ide_dubbletter()`

**Källa:** main, filen mergad sedan #169. Ingen senare migration ändrar de fem funktionerna.

**Fil:** sha256 `321b196b9eb74eff074d4ab70c6d2efcc6c6f36d5fc96ef44734e285d9664912`, md5 `2606fa724caf810af8e4981ea56b19cf`.

**Ja:** Tobias sa 2026-10-30 "ja, kör 148 i drift".

## Förkontroll

- `zeus_ide_skapa` i drift var exakt 110:s version (md5 på funktionskroppen `958d6975…` = filen 110). 148:s version är 110 plus grindarna, inget annat.
- Workerns `idea_submit` i main kräver `anvandning` (`affarside` eller `zeus_formaga`), och molnet kör main, så bevakningsfynd stoppas inte i onödan.

## Torrkörning

Inom transaktioner som avbröts:
- Ingen öppen idé (analys eller väntar på beslut) träffade en annan i dubblettgrinden.
- Med 148:s `zeus_ide_skapa` gav självtestet för idé från fil (113) 6/6.

## Drift

- version: `20261030192232`
- namn: `ide_dubblettgrind_148`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_ide_dubbletter()` 5/5, `zeus_selftest_ide_fran_fil()` 6/6, `zeus_selftest_underlag_utkast()` 3/3.
- **Lagrad SQL-text:** 1 sats med md5 `2606fa724caf810af8e4981ea56b19cf`, samma värde som filen.
- **Scheman:** GitHub-bevakning (daglig) och Idébevakning (måndag) har klassinstruktionen.
- **Säkerhetsrapport (advisors):** "security definer-funktion som `authenticated` kan köra" gick från 93 till 94. Den nya är `zeus_ide_dubbletter`, avsiktligt: den kontrollerar `is_admin()` eller exekveraren och returnerar bara id, namn, status och likhet. Övriga kategorier oförändrade: 12, 2 och 1.
