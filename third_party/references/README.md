# Utvalda kodreferenser

Källorna och licenserna lästes av ChatGPT på Tobias uppdrag 2026-10-17. Registret bevarar låsta källreferenser för senare granskning. Det innehåller bara metadata och länkar; ingen tredjepartskod, undermodul eller körbar integration införs.

| Projekt och källa | Låst commit | Licens enligt tidigare källgranskning | Användning att utvärdera |
| --- | --- | --- | --- |
| [ts-morph](https://github.com/dsherret/ts-morph/tree/f288183ddb496adc6f4c5b6929830b5b73437185) | `f288183ddb496adc6f4c5b6929830b5b73437185` | MIT, Copyright (c) 2017 David Sherret | Precisa ändringar i TypeScript via Compiler API |
| [ast-grep](https://github.com/ast-grep/ast-grep/tree/14934d690a547abce8576baff9a1856a10ae7da8) | `14934d690a547abce8576baff9a1856a10ae7da8` | MIT, Copyright (c) 2022 Herrington Darkholme | Strukturell sökning, regler och kodomskrivning |

## Varför inga Git-undermoduler

Molnbyggkedjans isolerade export (`cloud/sandlada.py`) nekar gitlinks (filläge `160000`) innan någon genererad kod körs. Trädkontrollen omfattar hela committen. Undermoduler i referensmappen skulle därför stoppa även Zeus-byggen som ändrar andra filer. Behåll exportens spärr och lagra källornas identitet här som dokumentation.

PR #7:s första version använde följande kopplingar. De bevaras här och i Git-historiken, men är inte aktiva undermoduler:

| Tidigare sökväg | Tidigare Git-URL | Låst commit |
| --- | --- | --- |
| `third_party/references/ts-morph` | `https://github.com/dsherret/ts-morph.git` | `f288183ddb496adc6f4c5b6929830b5b73437185` |
| `third_party/references/ast-grep` | `https://github.com/ast-grep/ast-grep.git` | `14934d690a547abce8576baff9a1856a10ae7da8` |

Den här rättelsen hämtar, installerar eller kör ingen tredjepartskod. Licensfiler och upphovsrätt ska granskas på den låsta committen och bevaras om kod senare återanvänds. Referenser uppdateras inte automatiskt.

Ett framtida avgränsat prov kan jämföra en import-/funktionsändring med ts-morph och en strukturell regel med ast-grep i en separat testmiljö. Integration, typkontroll, tester och eventuell effektivitetsvinst är ännu inte verifierade. Ingen ny driftplattform, budget eller leverantör införs.
