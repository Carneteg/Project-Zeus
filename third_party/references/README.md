# Utvalda kodreferenser

Hämtade och licenslästa av ChatGPT på Tobias uppdrag 2026-10-17. Endast två projekt väljs för källkodsinläsning nu. Övriga projekt i dokumentationslistan är fortsatt kandidater, inte införda beroenden.

| Projekt | Låst commit | Licens | Användning att utvärdera |
| --- | --- | --- | --- |
| ts-morph | f288183ddb496adc6f4c5b6929830b5b73437185 | MIT, Copyright (c) 2017 David Sherret | Precisa ändringar i TypeScript via Compiler API |
| ast-grep | 14934d690a547abce8576baff9a1856a10ae7da8 | MIT, Copyright (c) 2022 Herrington Darkholme | Strukturell sökning, regler och kodomskrivning |

Hela källträden är kopplade som versionslåsta Git-undermoduler. De kopieras inte till Zeus körkod. Hämta dem med:

```sh
git submodule update --init --depth 1 -- third_party/references/ts-morph third_party/references/ast-grep
```

Detta hämtar kod, installerar inga beroenden och kör inga installationsskript. Licensfilerna finns i respektive undermoduls rot och ska bevaras vid återanvändning. Undermoduler uppdateras inte automatiskt.

Första prov: använd ett isolerat TypeScript-fixture för en import-/funktionsändring med ts-morph samt en strukturell regel med ast-grep. Jämför diff, typkontroll, tester och modellkostnad med nuvarande metod. Integration och effektivitetsvinst är inte verifierade. Ingen ny driftplattform, budget eller leverantör är införd.
