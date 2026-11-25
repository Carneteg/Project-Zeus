# Frysta evals för Växeln · klassen `klassa`

Uppdrag `vaxeln-eval-klassa-20261123` (M3). Mönster inspirerat av gastown
`gt-model-eval` (MIT): slutna etiketter, klass A (rätt svar syns inte i prompten),
jämförelse mellan modellfamiljer med kostnad per modell.

## Kör

```bash
node --test tests/vaxel-eval/klassa.test.mjs
```

CI och det lokala provet använder bara inspelade svar under `fixtures/`.
Inga levande anrop. För att spela in om (utanför CI, kräver nycklar utanför
repot) finns `record.mjs` som skrivskyddad mall — den gör inget utan
`VAXEL_EVAL_RECORD=1` och en lokal fixturväg.

## Filer

- `cases.json` — 10 klass A-fall för `klassa`
- `fixtures/<familj>.json` — inspelade svar + tokenanvändning
- `score.mjs` — rättning och kostnad
- `klassa.test.mjs` — node:test-yta
