# Återställning och driftstatus (107/108)

Det här är punkt 4 och 5 i `UTVECKLINGSORDNING.md`. Tobias beställde dem
2026-10-17 med två krav:

- **Återställning:** "Återställning av produktkod till senaste verifierat
  fungerande release vid fel, inom projektets mandat. Bevara incidentbevis.
  Databaser kräver separat plan och befintligt SQL-villkor; ingen automatisk
  destruktiv rollback."
- **Driftstatus:** "önskad/faktisk commit, worker-version/heartbeat,
  migrationsversion, senaste verifierade körning och deployment. Skilj
  'konfigurerad', 'senast kontrollerad OK', 'inaktuell', 'fel' och 'saknas'."

## Återställning

### När den körs

Efter push och publicering kör workern efterkontrollen från 103. Om den
misslyckas anropar `_leverera_projekt` funktionen `aterstall_steg` i
`worker_v1_2.py`.

### Steg

1. **Mål och spärrar.** Databasen väljer mål och prövar spärrar
   (`zeus_aterstallning_borja`).
   - Målet är den senaste raden i `zeus_utfall` med steget `efterkontroll`
     och utfallet `lyckad` i samma projekt, från ett annat uppdrag.
   - Spärrar:
     - inställningen `projekt.aterstallning` måste vara `pa`;
     - `publicera` måste finnas i mandatet;
     - projektet måste vara aktivt;
     - uppdraget måste pågå;
     - bara exekveraren får anropa.
   - Finns inget mål blir statusen `ingen_release`. Ingenting pushas, och
     ägaren avgör.
2. **Ny commit.** `ProjektLeverans.aterstall_till` i `projekt.py` ger mappen
   exakt innehållet från målcommiten, som en ny commit ovanpå main.
   - Historiken skrivs aldrig om. Den felande commiten finns kvar som belägg.
   - Bara filer i projektets mapp får ändras.
   - Det är inte `git revert`. Efter rebase och besöksräknarens commit skulle
     det bli skört. Att ta mappens innehåll från den verifierade commiten ger
     exakt den verifierade versionen.
3. **Push en gång.** Pushen går genom sidoeffektsliggaren med nyckeln
   `projekt-aterstallning:<uppdrag>`.
   - En omstart pushar inte igen.
   - Ett nödstopp före pushen stoppar.
   - Ett pushfel släpper nyckeln. Rå git-utdata lämnas aldrig vidare.
4. **Ny efterkontroll.** Den återställda versionen kontrolleras med den
   verifierade releasens uppdrag. Releasens `zeus-version.json` innehåller
   det uppdragets id.
5. **Avslut.** `zeus_aterstallning_klar` gör följande:
   - sätter `klar` eller `misslyckad`;
   - sparar efterkontrollen;
   - sätter projektets senaste commit.

   Utfallet registreras med steget `aterstallning`.

Det blir ett försök per uppdrag och ingen slinga. Uppdragets leverans räknas
fortfarande som misslyckad. Lärandet (105) ser felet.

### Incidentbelägg

Följande sparas:
- den felande commiten, som finns kvar i historiken;
- efterkontrollens fel, adress och antal försök;
- skärmbildsmappen `zeus-granskningar/<slug>/<commit12>/`, som
  återställningen aldrig tar bort.

Beläggen ligger maskerade i `zeus_aterstallningar.incident` och i
utfallsraderna.

### Det som inte omfattas

- **Databaser.** De återställs aldrig automatiskt. Det kräver en egen plan
  och det befintliga SQL-villkoret.
- **En efterkontroll som misslyckas för att Vercel var långsam.** Den ger
  också en återställning. Det är säkert, eftersom målet är verifierat, men
  den nya versionen går förlorad tills nästa uppdrag.

## Driftstatus

`zeus_driftstatus()` är bara för ägaren och svarar enligt
`contracts/drift/driftstatus.schema.json`.

### Lägen

Varje del har ett av fem lägen:

| Läge | Betyder |
|---|---|
| konfigurerad | uppsatt men aldrig kontrollerad |
| ok | senast kontrollerad OK |
| inaktuell | kontrollen är för gammal, eller workern kör inte önskad commit |
| fel | senaste kontrollen misslyckades |
| saknas | det finns inget att visa |

Gränserna står i `zeus_drift_granser()` och i kontraktet. Ett test jämför dem:
- puls 120 s;
- kodkontroll 15 min;
- olika commit 15 min;
- migrationsrapport 24 h;
- körning 7 d;
- deployment 7 d;
- självtester 36 h.

### Delar

| Del | Källa |
|---|---|
| worker | `agent_workers`: puls, version, på eller av |
| commit | `zeus_drift_rapporter`: önskad (origin/main vid workerns senaste hämtning) mot faktisk (processens commit) |
| migrationer | STATUS.json från workerns utcheckning mot `supabase_migrations.schema_migrations` |
| verifierad_korning | senaste `leverans` eller `efterkontroll` i `zeus_utfall` |
| deployment | per projekt: senaste efterkontroll, och en återställning efter den |
| sjalvtester | nattens `zeus_selftest_logg` |

Workern rapporterar vid start och efter varje kodkontroll, var 5:e minut. Ett
fel skickas som en fast orsak och aldrig som rå git-utdata.

### Migrationer i drift utan rad i loggen

Migrationsloggen har inget enhetligt namnmönster. Därför jämförs varje
migration på fyra sätt:
- `nnn_namn`;
- `namn`;
- `namn_nnn`;
- en markör.

071 och 079 kördes utan rad i loggen. Läsfrågor i drift 2026-10-17 visade att
deras objekt finns. De har därför markörer i `zeus_drift_migrationsmarkorer`:
- 071: `zeus_selftest_elpris_bort()`;
- 079: `zeus_utskick_svar`.

En markör räknas bara när objektet finns vid läsningen.

### Kommandobryggan

ChatGPT äger gränssnittet. Kontraktet är `contracts/drift/driftstatus.schema.json`.

## Tester

- **`zeus_selftest_aterstallning` (108), fyra fall:**
  - rätt mål;
  - idempotens;
  - maskerad incident;
  - låst när klar;
  - `ingen_release`;
  - spärrarna (av, pausat, ogiltig commit, fel roll, avslutat uppdrag);
  - vakten och rättigheterna.
- **`zeus_selftest_driftstatus` (108), fyra fall:**
  - alla lägen för worker, commit, körning och deployment;
  - migrationsjämförelsen och markörerna;
  - formen enligt kontraktet.
- **`tests/test_aterstallning.py`** (riktigt git):
  - den återställda mappen är exakt den verifierade;
  - den felande commiten finns kvar;
  - andra mappar rörs inte;
  - utan release pushas inget;
  - en spärr stoppar;
  - utan 107 går allt som förut;
  - en omstart pushar inte två gånger;
  - ett pushfel läcker ingen git-utdata;
  - en lyckad efterkontroll återställer aldrig.
- **`tests/test_auto_update.py`:**
  - driftrapporten får önskad och faktisk commit;
  - en stoppad kodkontroll ger en fast orsak.
- **`tests/test_contracts.py`, klassen `Driftstatusen`:**
  - gränser, delar och lägen är samma i kontraktet och i 107;
  - återställningen tar inte bort data.

## Aktivering

1. Koden ligger på main, och workern hämtar den själv. Utan 107 är allt tyst
   och fungerar som förut.
2. 107 och 108 i drift kräver Tobias uttryckliga go. Vägen är densamma som för
   105:
   1. läskontroll;
   2. torrkörning som avslutas med ett undantag, så att allt rullas tillbaka;
   3. `apply_migration`;
   4. självtester och `get_advisors`.

   107 tar inte bort och skriver inte över några data.
