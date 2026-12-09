# Väntande migrationer

En ny migration `NNN_namn.sql` registreras här, inte i `STATUS.json`: lägg filen `NNN.json` med driftordningen.

```json
{"driftordning": "Ej i drift. Kräver 424. Advisors väntas bli a/b/c/d från e/f/g/h. ..."}
```

Varför (2026-12-08): alla migrations-PR:er lade sitt nummer sist i `ej_i_drift` och sin text sist i `driftordning`
i `STATUS.json`, och varje driftkvitto ändrade samma rader. En PR krockade därför med main varje gång en annan
migration gick i drift, och varje sammanslagning gav en ny körning av databaskedjan. Med en fil per nummer rör två
PR:er aldrig samma rad.

- `scripts/migrationsstatus.py` (`las`) ger läget som förut: `STATUS.json` plus filerna här. Ett nummer får inte både
  stå under `ej_i_drift` i `STATUS.json` och ha en fil här.
- Driftkvittot (`zeus-drift-godkand`) flyttar numret till `i_drift` i `STATUS.json` med texten härifrån och driftens
  rad. Filen här ligger kvar; numret står då i `i_drift` och filen hoppas över.
- Behöver driftordningen ändras före driften (till exempel advisors-raden), ändras filen här.
- Nummer som redan står under `ej_i_drift` i `STATUS.json` står kvar där.
- Ett prov för en ny migration (`tests/test_migration_NNN.py`) läser läget via `migrationsstatus.las()`, inte
  `STATUS.json` direkt: numret står bara här tills driften har kvitterats.
- En PR som bara ändrar en fil här står i C-listan (`scripts/merge_vakt.py` undantar bara exakt `STATUS.json`), så
  den mergas av Tobias. En ny migration lägger filen i samma PR som SQL:en.
