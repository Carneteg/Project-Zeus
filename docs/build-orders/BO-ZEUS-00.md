# BO-ZEUS-00: Sann nulägesbild och styrdokument

**Status:** I DRIFT. Se [INDEX](INDEX.md).

## Mål

En auktoritativ bild av vad Zeus är, vad Zeus kan och vad som faktiskt är verifierat. Claude ska kunna svara entydigt på vad som är kod, vad som är i drift och vad som är verifierad funktion.

## Omfattning

1. README pekar på migrationsstatus (`supabase/migrations/STATUS.json`), kapacitetsregistret och byggordningarna i stället för den saknade `docs/STATUS.md`.
2. `docs/TODO.md` och `cloud/README.md`: inaktuella delar märks som historik, och ett gällande nuläge står först.
3. [Kapacitetsregistret](../KAPACITETSREGISTER.md) med nivåerna BESKRIVET, KODAT, TESTAT LOKALT, I DRIFT och VERIFIERAT I DRIFT.
4. Registret innehåller de 17 bedömda kapaciteterna, var och en med bevis, senaste kontroll och blockerare.
5. Registret länkas från README, SAMARBETE och Kommandobryggans driftvy. Länken från driftvyn ligger i #39 och syns inte på översikten.

**Utanför:** funktionsändringar, migrationer och sidospår i Kommandobryggan.

## Beroenden

Inga.

## Data- och API-kontrakt

Inga nya kontrakt. Registret och indexet är Markdown-tabeller med fasta kolumner som testet läser.

## Säkerhetsgrindar

Bara dokumentation och ett test. Ingen produktionsdata, inga nycklar och inga externa anrop.

## Tester

`tests/test_styrdokument.py` kontrollerar:
- att relativa länkar i README, `docs/*.md`, `docs/build-orders/*.md` och `cloud/README.md` pekar på filer som finns;
- att varje kapacitet har giltig nivå, bevis, datum och blockerare, och att migrationer som anges för nivån I DRIFT verkligen står som `i_drift` i STATUS.json;
- att kapacitetsloggen bara innehåller rimliga övergångar: ett steg uppåt i taget, eller en nedgradering med motivering;
- att indexet har giltiga nivåer, aldrig ett ensamt "klar", och att ingen gate står högre än I DRIFT innan dess beroenden är verifierade;
- att varje byggordning har alla obligatoriska rubriker.

## Exitkriterier

- Ingen aktiv instruktion säger emot uppdrag v2.0 eller verifierad drift. TODO och moln-README är märkta som historik där de är inaktuella.
- Testet ovan är grönt och fångar trasiga länkar och orimliga övergångar. Det är provat med avsiktliga fel.
- Kapacitetsregistret svarar på "kod, drift eller verifierat" för alla 17 kapaciteter.

## Rollback

Återställ PR:en med git revert. Ingen data påverkas.

## Ägaråtgärder

- Granska och merga PR:en.
- Bekräfta eller justera nivåerna i kapacitetsregistret.

## Demonstrationsscenario

Fråga: "Kan Zeus ta betalt?" Registret svarar: betalning via betallänk är I DRIFT (083, 089, 091) men inte VERIFIERAT I DRIFT, eftersom inget riktigt köp är dokumenterat. Leverans efter köp är BESKRIVET.

## Leveranskvitto

När PR:en är mergad: commit på main plus grönt `tests/test_styrdokument.py` i CI. Status går då till I DRIFT. VERIFIERAD I DRIFT kräver att Tobias har bekräftat nivåerna.

## Nuläge (2026-10-19)

- **I drift:** #40 är mergad till main. Styrdokumenten, registret, indexet och testet gäller från main.
- **Kvar för VERIFIERAD I DRIFT:**
  - Tobias bekräftar nivåerna i kapacitetsregistret.
  - Testet är grönt i CI på main.
  - Länken från driftvyn kommer med #39.
- **Blockerare:** inga.
- **Nästa ägarbeslut:** bekräfta eller justera nivåerna i kapacitetsregistret.
