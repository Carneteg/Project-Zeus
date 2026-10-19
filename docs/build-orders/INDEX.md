# Byggordningar BO-ZEUS-00–08: index och status

Detta är **den enda** statusfilen för förbättringsprogrammet (Tobias direktiv 2026-10-19). `tests/test_styrdokument.py` kontrollerar tabellen.

**Målbild:** Zeus driver flera digitala affärer parallellt med minimal ägartid. Det som mäts är affärsnytta per ägartimme, inte automation för sin egen skull.

## Statusnivåer

Nivåerna i stigande ordning:
1. **EJ STARTAD**
2. **PÅGÅR**
3. **KOD KLAR**: koden finns i en PR.
4. **TESTAD LOKALT**: testerna är gröna i en container eller i CI.
5. **I DRIFT**: mergat till main, och migrationer och funktioner är körda i produktion.
6. **VERIFIERAD I DRIFT**: gatens exitkriterier är prövade i produktion och har ett leveranskvitto.

Ordet "klar" används aldrig utan nivå.

En gate får inte stå på I DRIFT eller högre förrän alla dess beroenden är VERIFIERAD I DRIFT. Designarbete för nästa gate får göras, men kod som bygger på en ej verifierad gate driftsätts inte.

## Status

| ID | Gate | Status | Beroenden | PR och underlag | Senast kontrollerad |
|---|---|---|---|---|---|
| BO-ZEUS-00 | Sann nulägesbild och styrdokument | I DRIFT | – | #40 (mergad 2026-10-19) | 2026-10-19 |
| BO-ZEUS-01 | Gemensam processmodell och manuellt arbete | TESTAD LOKALT | BO-ZEUS-00 | #39 och #42 (mergade); 123, 124 och 125 (#45) i drift 2026-10-19; inte verifierad med ett riktigt projekt | 2026-10-19 |
| BO-ZEUS-02 | Robust analys- och beslutskedja | PÅGÅR | BO-ZEUS-00 | #36 och #39 (mergade 2026-10-19); 122 i drift 2026-10-19 | 2026-10-19 |
| BO-ZEUS-03 | Begränsat molnprov | KOD KLAR | BO-ZEUS-00, BO-ZEUS-02 | #34 (testplan), #35 (spärren) | 2026-10-19 |
| BO-ZEUS-04 | Automatisk och återhämtningsbar molnexekvering | EJ STARTAD | BO-ZEUS-03 | – | 2026-10-19 |
| BO-ZEUS-05 | Första affärsmallen: digital produkt | EJ STARTAD | BO-ZEUS-04 | – | 2026-10-19 |
| BO-ZEUS-06 | Köp till korrekt produktleverans | EJ STARTAD | BO-ZEUS-05 | – | 2026-10-19 |
| BO-ZEUS-07 | Två verifierade distributionsmotorer | EJ STARTAD | BO-ZEUS-06 | – | 2026-10-19 |
| BO-ZEUS-08 | Förbättringsloop och portföljdrift | EJ STARTAD | BO-ZEUS-06, BO-ZEUS-07 | – | 2026-10-19 |

## Byggordningarna

- [BO-ZEUS-00](BO-ZEUS-00.md): sann nulägesbild och styrdokument
- [BO-ZEUS-01](BO-ZEUS-01.md): gemensam processmodell och manuellt arbete
- [BO-ZEUS-02](BO-ZEUS-02.md): robust analys- och beslutskedja
- [BO-ZEUS-03](BO-ZEUS-03.md): begränsat molnprov
- [BO-ZEUS-04](BO-ZEUS-04.md): automatisk och återhämtningsbar molnexekvering
- [BO-ZEUS-05](BO-ZEUS-05.md): första affärsmallen, digital produkt
- [BO-ZEUS-06](BO-ZEUS-06.md): köp till korrekt produktleverans
- [BO-ZEUS-07](BO-ZEUS-07.md): två verifierade distributionsmotorer
- [BO-ZEUS-08](BO-ZEUS-08.md): förbättringsloop och portföljdrift

Vad Zeus kan, nivå för nivå, står i [kapacitetsregistret](../KAPACITETSREGISTER.md).

## Rättelse 2026-10-19

PR #34 (testplanen för molnet) beskrevs i en tidigare rapport som mergad. Det stämmer inte. Den är öppen och mergebar, och `docs/cloud/TESTKORNING-2026-10-19.md` finns därför inte på main än.
