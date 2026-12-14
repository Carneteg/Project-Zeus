# Claude-ingrepp i Zeus: veckosiffran

Tobias 2026-12-08 16:13 svensk tid: "Godkänner 1-4", punkt 4: varje gång Claude måste rätta Zeus för hand ska det räknas,
med en veckosiffra och målet noll. Måttet bygger på mätplanen för självständighet (M1–M5, baslinje 2026-12-05) och läggs
till som M6.

## Vad som räknas

Ett ingrepp är när Claude eller Codex måste göra något för hand för att ett projekt ska röra sig, som Zeus borde ha klarat
själv inom sitt mandat:

- en rättning av kod eller migration som behövdes för att en kedja som stod still skulle gå igen (`rattning_kod`),
- en rättning av data i G0 (`rattning_data`),
- en omstart eller ett omtag för hand (`omstart`),
- en utredning av ett stopp som Zeus inte kunde förklara själv (`utredning`),
- ett beslut som Zeus borde ha fattat själv och som en part fattade i stället (`beslut_at_zeus`).

Räknas inte: Tobias affärsbeslut, nya förmågor som Tobias har beställt (till exempel produktförslagsfasen eller 434),
granskningar och CI-rättningar som inte stoppade något projekt.

## Två källor, en siffra

1. **Automatiskt, i G0 (434):** när ett anslutet projekt har stått still i en timme avgör Zeus orsaken. Kan bara Claude
   eller Codex häva hindret blir episoden ett ingrepp (`zeus_stillestand.ingrepp`). Läs med SELECT:
   `select vecka, vem, sum(ingrepp) from zeus_stillestand_vecka group by 1, 2 order by 1;`
2. **Handloggen, i repot:** [claude-ingrepp.json](claude-ingrepp.json). Den part som gör ingreppet lägger en rad i samma
   PR som rättningen (eller i en egen dokument-PR när inget annat ändras): datum, part, projekt, orsak, typ, vad och bevis
   (PR, ärende eller körning). `python3 scripts/claude_ingrepp.py` prövar formen och skriver veckosiffran;
   `tests/test_claude_ingrepp.py` håller formen grön i CI.

Veckorapporten visar båda talen per ISO-vecka (svensk tid). Ett ingrepp som syns i båda källorna (episod och rättning)
räknas en gång, i handloggen; G0-talet visar då att Zeus såg hindret själv.

## Baslinje

| Vecka | Handloggen | Orsaker |
|---|---|---|
| 2026-W49 (1–7 dec) | 2 | körning hängde (411), modellkort i reconcile (412) |
| 2026-W50 (8 dec –) | 3 | kvot (428), kallhinder i Vatten (429), 403 i Växeln (utredning) |

Den automatiska delen börjar räknas när 434 är i drift.
