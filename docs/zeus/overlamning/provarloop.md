# provarloop

**Mål:** en del godkänns inte förrän någon har använt den färdiga produkten och försökt ha sönder den (Tobias 2026-12-24
"Ja, bara provarloopen", 2026-12-26 "ja" till att bygga nu på egen gren och lägga in den när Pant är klart).

**Gren:** `claude/project-thread-jlf78m`, migration 514.

**Gjort:** `cloud/provare.py` (provet), inkopplingen i `cloud/projektpr.py`, spärren `provarloop.aktiv` (på sedan 2026-12-29). Beskrivning,
mätvärden och begränsningar: [KRAVPROV.md](../KRAVPROV.md), avsnittet 514.

**Läge 2026-12-29:** punkterna nedan är klara. 514 och 523 är i drift och spärren är på sedan 07:50 UTC (Tobias ja).
Följs upp: den första riktiga delen som provas, särskilt en med formulär.

**Ordningen som följdes**

1. #1807 är inne i main (`9fd2fd53`, 2026-12-27). Ingen drift: utan 514 i databasen finns inte spärren, och inget prov körs.
2. Rättningen av de två fynden från runda 4 (falskt ja och falskt nej) läggs in, **före påslag**.
3. Tobias drift-ja för 514, bundet till sha256. Drift enligt zeus-drift-godkand, aldrig 03:00–03:45.
4. Ett prov genom Växeln på rökprovets projekt, sedan Tobias ja till att slå på `provarloop.aktiv`.

Stäng av: sätt `provarloop.aktiv` till av. Nästa körning läser den direkt.
