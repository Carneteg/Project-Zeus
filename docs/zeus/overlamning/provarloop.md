# provarloop

**Mål:** en del godkänns inte förrän någon har använt den färdiga produkten och försökt ha sönder den (Tobias 2026-12-24
"Ja, bara provarloopen", 2026-12-26 "ja" till att bygga nu på egen gren och lägga in den när Pant är klart).

**Gren:** `claude/project-thread-jlf78m`, migration 514.

**Gjort:** `cloud/provare.py` (provet), inkopplingen i `cloud/projektpr.py`, spärren `provarloop.aktiv` (av). Beskrivning,
mätvärden och begränsningar: [KRAVPROV.md](../KRAVPROV.md), avsnittet 514.

**Ordning framåt**

1. Fristående GODKÄNN på slutligt head. Tobias sa 2026-12-26 ja till en fjärde runda när Pant är klart.
2. Databaskedjan (`klar-for-merge`) grön på samma head, sedan merge. Merge innebär ingen drift och ändrar inget i bygget:
   utan 514 i databasen finns inte spärren, och då körs inget prov.
3. Tobias drift-ja för 514, bundet till sha256. Drift enligt zeus-drift-godkand, aldrig 03:00–03:45.
4. Ett prov genom Växeln på rökprovets projekt, sedan Tobias ja till att slå på `provarloop.aktiv`.

Stäng av: sätt `provarloop.aktiv` till av. Nästa körning läser den direkt.
